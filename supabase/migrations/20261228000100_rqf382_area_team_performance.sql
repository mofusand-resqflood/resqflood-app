-- RQF-382: station-scoped area and team performance reporting.
-- Reporting timezone: Asia/Kuala_Lumpur.
-- Today: local midnight to now.
-- This Shift: 06:00-14:00, 14:00-22:00, or 22:00-06:00.
-- Medians use the first recorded acknowledgement/on-scene event. The app has
-- no separate "acknowledge" button, so assigning a team or any later mission
-- step also counts as the acknowledgement.
-- Zone: the request's zone, else the zone of its assigned team.
-- Requests without a matching event are excluded from the relevant median.

CREATE OR REPLACE VIEW private.request_response_events AS
SELECT
    r.id AS request_id,
    (
        SELECT MIN(cu.created_at)
        FROM public.case_updates AS cu
        WHERE cu.request_id = r.id
          AND cu.status IN (
              'acknowledged', 'assigned', 'on_the_way',
              'on_scene', 'transporting', 'rescued'
          )
          AND cu.created_at >= r.created_at
    ) AS first_acknowledged_at,
    (
        SELECT MIN(cu.created_at)
        FROM public.case_updates AS cu
        WHERE cu.request_id = r.id
          AND cu.status = 'on_scene'
          AND cu.created_at >= r.created_at
    ) AS first_on_scene_at
FROM public.requests AS r;

ALTER VIEW private.request_response_events OWNER TO postgres;

REVOKE ALL ON TABLE private.request_response_events FROM PUBLIC;
REVOKE ALL ON TABLE private.request_response_events FROM anon;
REVOKE ALL ON TABLE private.request_response_events FROM authenticated;


CREATE OR REPLACE FUNCTION public.get_my_station_area_performance(
    p_range text DEFAULT 'today'
)
RETURNS TABLE (
    zone text,
    received bigint,
    active bigint,
    resolved bigint,
    median_ack_minutes numeric
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_station_id uuid;
    v_local_now timestamp without time zone;
    v_local_midnight timestamp without time zone;
    v_shift_start timestamp without time zone;
    v_range_start timestamptz;
BEGIN
    IF p_range IS NULL OR p_range NOT IN ('today', 'this_shift') THEN
        RAISE EXCEPTION 'Invalid reporting range.'
            USING ERRCODE = '22023';
    END IF;

    IF NOT private.active_responder() THEN
        RAISE EXCEPTION 'Active responder access required.'
            USING ERRCODE = '42501';
    END IF;

    SELECT station_id
      INTO v_station_id
      FROM public.get_my_station_area();

    IF v_station_id IS NULL THEN
        RAISE EXCEPTION 'No station is assigned to this responder.'
            USING ERRCODE = '42501';
    END IF;

    v_local_now := timezone('Asia/Kuala_Lumpur', now());
    v_local_midnight := date_trunc('day', v_local_now);

    IF p_range = 'today' THEN
        v_range_start :=
            v_local_midnight AT TIME ZONE 'Asia/Kuala_Lumpur';
    ELSE
        v_shift_start := CASE
            WHEN EXTRACT(HOUR FROM v_local_now) >= 22
                THEN v_local_midnight + interval '22 hours'
            WHEN EXTRACT(HOUR FROM v_local_now) >= 14
                THEN v_local_midnight + interval '14 hours'
            WHEN EXTRACT(HOUR FROM v_local_now) >= 6
                THEN v_local_midnight + interval '6 hours'
            ELSE v_local_midnight - interval '2 hours'
        END;

        v_range_start :=
            v_shift_start AT TIME ZONE 'Asia/Kuala_Lumpur';
    END IF;

    RETURN QUERY
    WITH range_requests AS (
        SELECT
            r.id,
            COALESCE(
                NULLIF(btrim(r.zone), ''),
                NULLIF(btrim(t.zone_name), '')
            ) AS zone,
            r.status,
            r.created_at
        FROM public.requests AS r
        LEFT JOIN public.teams AS t
            ON t.id = r.assigned_team_id
        WHERE r.station_id = v_station_id
          AND r.created_at >= v_range_start
          AND r.created_at <= now()
    ),
    request_events AS (
        SELECT
            rr.id,
            rr.zone,
            rr.status,
            rr.created_at,
            ev.first_acknowledged_at
        FROM range_requests AS rr
        LEFT JOIN private.request_response_events AS ev
            ON ev.request_id = rr.id
    )
    SELECT
        COALESCE(
            NULLIF(btrim(re.zone), ''),
            'Unspecified zone'
        ) AS zone,
        COUNT(*)::bigint AS received,
        COUNT(*) FILTER (
            WHERE re.status IN (
                'pending',
                'acknowledged',
                'assigned',
                'on_the_way',
                'on_scene',
                'transporting'
            )
        )::bigint AS active,
        COUNT(*) FILTER (
            WHERE re.status IN ('rescued', 'closed')
        )::bigint AS resolved,
        ROUND(
            (
                percentile_cont(0.5) WITHIN GROUP (
                    ORDER BY EXTRACT(
                        EPOCH FROM (
                            re.first_acknowledged_at - re.created_at
                        )
                    ) / 60.0
                ) FILTER (
                    WHERE re.first_acknowledged_at >= re.created_at
                )
            )::numeric,
            1
        ) AS median_ack_minutes
    FROM request_events AS re
    GROUP BY COALESCE(
        NULLIF(btrim(re.zone), ''),
        'Unspecified zone'
    )
    ORDER BY 1;
END;
$$;


CREATE OR REPLACE FUNCTION public.get_my_station_team_performance(
    p_range text DEFAULT 'today'
)
RETURNS TABLE (
    team_id uuid,
    team_name text,
    resolved_cases bigint,
    median_arrival_minutes numeric,
    current_load bigint
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_station_id uuid;
    v_local_now timestamp without time zone;
    v_local_midnight timestamp without time zone;
    v_shift_start timestamp without time zone;
    v_range_start timestamptz;
BEGIN
    IF p_range IS NULL OR p_range NOT IN ('today', 'this_shift') THEN
        RAISE EXCEPTION 'Invalid reporting range.'
            USING ERRCODE = '22023';
    END IF;

    IF NOT private.active_responder() THEN
        RAISE EXCEPTION 'Active responder access required.'
            USING ERRCODE = '42501';
    END IF;

    SELECT station_id
      INTO v_station_id
      FROM public.get_my_station_area();

    IF v_station_id IS NULL THEN
        RAISE EXCEPTION 'No station is assigned to this responder.'
            USING ERRCODE = '42501';
    END IF;

    v_local_now := timezone('Asia/Kuala_Lumpur', now());
    v_local_midnight := date_trunc('day', v_local_now);

    IF p_range = 'today' THEN
        v_range_start :=
            v_local_midnight AT TIME ZONE 'Asia/Kuala_Lumpur';
    ELSE
        v_shift_start := CASE
            WHEN EXTRACT(HOUR FROM v_local_now) >= 22
                THEN v_local_midnight + interval '22 hours'
            WHEN EXTRACT(HOUR FROM v_local_now) >= 14
                THEN v_local_midnight + interval '14 hours'
            WHEN EXTRACT(HOUR FROM v_local_now) >= 6
                THEN v_local_midnight + interval '6 hours'
            ELSE v_local_midnight - interval '2 hours'
        END;

        v_range_start :=
            v_shift_start AT TIME ZONE 'Asia/Kuala_Lumpur';
    END IF;

    RETURN QUERY
    SELECT
        t.id AS team_id,
        t.name AS team_name,
        COUNT(r.id) FILTER (
            WHERE r.created_at >= v_range_start
              AND r.created_at <= now()
              AND r.status IN ('rescued', 'closed')
        )::bigint AS resolved_cases,
        ROUND(
            (
                percentile_cont(0.5) WITHIN GROUP (
                    ORDER BY EXTRACT(
                        EPOCH FROM (
                            ev.first_on_scene_at - r.created_at
                        )
                    ) / 60.0
                ) FILTER (
                    WHERE r.created_at >= v_range_start
                      AND r.created_at <= now()
                      AND ev.first_on_scene_at >= r.created_at
                )
            )::numeric,
            1
        ) AS median_arrival_minutes,
        COUNT(r.id) FILTER (
            WHERE r.status IN (
                'assigned',
                'on_the_way',
                'on_scene',
                'transporting'
            )
        )::bigint AS current_load
    FROM public.teams AS t
    LEFT JOIN public.requests AS r
        ON r.assigned_team_id = t.id
       AND r.station_id = v_station_id
    LEFT JOIN private.request_response_events AS ev
        ON ev.request_id = r.id
    WHERE t.station_id = v_station_id
    GROUP BY t.id, t.name
    ORDER BY t.name;
END;
$$;


ALTER FUNCTION public.get_my_station_area_performance(text)
    OWNER TO postgres;
ALTER FUNCTION public.get_my_station_team_performance(text)
    OWNER TO postgres;

REVOKE ALL ON FUNCTION public.get_my_station_area_performance(text)
    FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_my_station_area_performance(text)
    FROM anon;
GRANT EXECUTE ON FUNCTION public.get_my_station_area_performance(text)
    TO authenticated;

REVOKE ALL ON FUNCTION public.get_my_station_team_performance(text)
    FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_my_station_team_performance(text)
    FROM anon;
GRANT EXECUTE ON FUNCTION public.get_my_station_team_performance(text)
    TO authenticated;
