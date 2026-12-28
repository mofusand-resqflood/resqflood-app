-- RQF-381: Station-level responder activity and operational quality analytics.
-- Raw request rows remain private; responders receive aggregate figures only.

CREATE OR REPLACE VIEW private.rqf381_station_received_v AS
SELECT station_id, COUNT(*)::bigint AS received_count
FROM public.requests
WHERE station_id IS NOT NULL
GROUP BY station_id;

CREATE OR REPLACE VIEW private.rqf381_station_completed_v AS
SELECT station_id, COUNT(*)::bigint AS completed_count
FROM public.requests
WHERE station_id IS NOT NULL
  AND status = 'rescued'
GROUP BY station_id;

CREATE OR REPLACE VIEW private.rqf381_station_unassigned_v AS
SELECT station_id, COUNT(*)::bigint AS unassigned_count
FROM public.requests
WHERE station_id IS NOT NULL
  AND assigned_team_id IS NULL
  AND status IN ('pending', 'acknowledged')
GROUP BY station_id;

CREATE OR REPLACE VIEW private.rqf381_station_pending_v AS
SELECT station_id, COUNT(*)::bigint AS pending_count
FROM public.requests
WHERE station_id IS NOT NULL
  AND status = 'pending'
GROUP BY station_id;

CREATE OR REPLACE VIEW private.rqf381_station_offline_origin_v AS
SELECT
  station_id,
  COUNT(*) FILTER (WHERE source IN ('sms', 'offline_sync'))::bigint
    AS offline_origin_count,
  COUNT(*) FILTER (WHERE source = 'sms')::bigint AS sms_count,
  COUNT(*) FILTER (WHERE source = 'offline_sync')::bigint
    AS offline_sync_count
FROM public.requests
WHERE station_id IS NOT NULL
GROUP BY station_id;

REVOKE ALL ON TABLE
  private.rqf381_station_received_v,
  private.rqf381_station_completed_v,
  private.rqf381_station_unassigned_v,
  private.rqf381_station_pending_v,
  private.rqf381_station_offline_origin_v
FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_my_station_activity_summary()
RETURNS TABLE (
  station_id uuid,
  received_count bigint,
  completed_count bigint,
  unassigned_count bigint,
  pending_count bigint,
  offline_origin_count bigint,
  sms_count bigint,
  offline_sync_count bigint
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_station_id uuid;
BEGIN
  IF NOT private.active_responder() THEN
    RAISE EXCEPTION 'An active approved responder account is required.'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.station_id
    INTO v_station_id
  FROM public.get_my_station_area() AS s
  LIMIT 1;

  IF v_station_id IS NULL THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    v_station_id,
    COALESCE(r.received_count, 0)::bigint,
    COALESCE(c.completed_count, 0)::bigint,
    COALESCE(u.unassigned_count, 0)::bigint,
    COALESCE(p.pending_count, 0)::bigint,
    COALESCE(o.offline_origin_count, 0)::bigint,
    COALESCE(o.sms_count, 0)::bigint,
    COALESCE(o.offline_sync_count, 0)::bigint
  FROM (SELECT 1) AS seed
  LEFT JOIN private.rqf381_station_received_v AS r
    ON r.station_id = v_station_id
  LEFT JOIN private.rqf381_station_completed_v AS c
    ON c.station_id = v_station_id
  LEFT JOIN private.rqf381_station_unassigned_v AS u
    ON u.station_id = v_station_id
  LEFT JOIN private.rqf381_station_pending_v AS p
    ON p.station_id = v_station_id
  LEFT JOIN private.rqf381_station_offline_origin_v AS o
    ON o.station_id = v_station_id;
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_station_activity_summary() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_my_station_activity_summary() FROM anon;
GRANT EXECUTE ON FUNCTION public.get_my_station_activity_summary() TO authenticated;
