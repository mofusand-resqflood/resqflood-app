
-- ============================================================
-- ResQFlood | RQF-316
-- Migration 015: Responder request assignment and mission updates
--
-- Dispatcher:
--   Can assign any available team.
--
-- Team Lead:
--   Can assign available teams at their own station.
--   Can update missions assigned to a team they lead.
--
-- First / Field Responder:
--   Can access and update missions assigned directly to them.
--
-- Resident:
--   Existing SOS and cancellation permissions are preserved.
--   Can read updates belonging to their own requests.
--
-- All privileged updates use SECURITY DEFINER RPC functions.
-- ============================================================

BEGIN;

-- ------------------------------------------------------------
-- 1. Add assigned team relationship
-- ------------------------------------------------------------

ALTER TABLE public.requests
ADD COLUMN IF NOT EXISTS assigned_team_id uuid;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conrelid = 'public.requests'::regclass
          AND conname = 'requests_assigned_team_id_fkey'
    ) THEN
        ALTER TABLE public.requests
        ADD CONSTRAINT requests_assigned_team_id_fkey
        FOREIGN KEY (assigned_team_id)
        REFERENCES public.teams(id)
        ON DELETE SET NULL;
    END IF;
END;
$$;

CREATE INDEX IF NOT EXISTS requests_assigned_team_id_idx
ON public.requests (assigned_team_id);

CREATE INDEX IF NOT EXISTS requests_station_status_created_idx
ON public.requests (station_id, status, created_at DESC);

CREATE INDEX IF NOT EXISTS teams_team_lead_id_idx
ON public.teams (team_lead_id);


-- ------------------------------------------------------------
-- 2. Responder request visibility
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION private.responder_can_access_request(
    p_request_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
    SELECT EXISTS (
        SELECT 1
        FROM public.requests r
        JOIN public.profiles p
          ON p.id = auth.uid()
        WHERE r.id = p_request_id
          AND p.is_active IS TRUE
          AND p.approval_status = 'approved'
          AND (
              -- Dispatchers can view all requests.
              p.role = 'dispatcher'

              -- Team leads can view requests at their station
              -- or requests assigned to a team they lead.
              OR (
                  p.role = 'team_lead'
                  AND (
                      p.station_id = r.station_id
                      OR EXISTS (
                          SELECT 1
                          FROM public.teams t
                          WHERE t.id = r.assigned_team_id
                            AND t.team_lead_id = p.id
                      )
                  )
              )

              -- Individual responders only see requests
              -- assigned directly to their profile.
              OR (
                  p.role IN ('first_responder', 'field_responder')
                  AND r.assigned_responder_id = p.id
              )
          )
    );
$function$;

GRANT USAGE ON SCHEMA private TO authenticated;

REVOKE ALL ON FUNCTION
    private.responder_can_access_request(uuid)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION
    private.responder_can_access_request(uuid)
TO authenticated;


-- ------------------------------------------------------------
-- 3. Restrict responder mission updates
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION private.responder_can_update_request(
    p_request_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
    SELECT EXISTS (
        SELECT 1
        FROM public.requests r
        JOIN public.profiles p
          ON p.id = auth.uid()
        WHERE r.id = p_request_id
          AND r.assigned_team_id IS NOT NULL
          AND r.status IN (
              'assigned',
              'on_the_way',
              'on_scene',
              'transporting'
          )
          AND p.is_active IS TRUE
          AND p.approval_status = 'approved'
          AND (
              -- Only the lead of the assigned team.
              (
                  p.role = 'team_lead'
                  AND EXISTS (
                      SELECT 1
                      FROM public.teams t
                      WHERE t.id = r.assigned_team_id
                        AND t.team_lead_id = p.id
                  )
              )

              -- Or the responder assigned directly to the request.
              OR (
                  p.role IN ('first_responder', 'field_responder')
                  AND r.assigned_responder_id = p.id
              )
          )
    );
$function$;

REVOKE ALL ON FUNCTION
    private.responder_can_update_request(uuid)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION
    private.responder_can_update_request(uuid)
TO authenticated;


-- ------------------------------------------------------------
-- 4. Allow authorised responders to read requests
-- ------------------------------------------------------------

DROP POLICY IF EXISTS requests_select_authorized_responders
ON public.requests;

CREATE POLICY requests_select_authorized_responders
ON public.requests
FOR SELECT
TO authenticated
USING (
    private.responder_can_access_request(id)
);


-- ------------------------------------------------------------
-- 5. Remove unrestricted team updates
-- ------------------------------------------------------------

DROP POLICY IF EXISTS "Allow update access to teams"
ON public.teams;

-- Defense in depth: authenticated clients cannot directly
-- update teams. The assignment RPC performs privileged updates.
REVOKE UPDATE ON public.teams FROM authenticated;


-- ------------------------------------------------------------
-- 6. Secure atomic team assignment
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.assign_request_team(
    p_request_id uuid,
    p_team_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_user_id uuid;
    v_profile public.profiles%ROWTYPE;
    v_request public.requests%ROWTYPE;
    v_team public.teams%ROWTYPE;
BEGIN
    v_user_id := auth.uid();

    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required';
    END IF;

    SELECT *
    INTO v_profile
    FROM public.profiles
    WHERE id = v_user_id;

    IF NOT FOUND
       OR v_profile.is_active IS NOT TRUE
       OR v_profile.approval_status IS DISTINCT FROM 'approved'
       OR v_profile.role NOT IN ('dispatcher', 'team_lead')
    THEN
        RAISE EXCEPTION 'You are not authorised to assign rescue teams';
    END IF;

    -- Lock request to prevent concurrent assignment.
    SELECT *
    INTO v_request
    FROM public.requests
    WHERE id = p_request_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Rescue request not found';
    END IF;

    IF v_request.assigned_team_id IS NOT NULL THEN
        RAISE EXCEPTION 'This request already has an assigned team';
    END IF;

    IF v_request.status NOT IN ('pending', 'acknowledged') THEN
        RAISE EXCEPTION 'This request cannot be assigned in its current status';
    END IF;

    -- Lock team to prevent concurrent deployment.
    SELECT *
    INTO v_team
    FROM public.teams
    WHERE id = p_team_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Rescue team not found';
    END IF;

    IF v_team.status IS DISTINCT FROM 'available' THEN
        RAISE EXCEPTION 'This team is not available';
    END IF;

    IF v_team.station_id IS NULL THEN
        RAISE EXCEPTION 'The selected team has no assigned station';
    END IF;

    -- Team leads may only use their own station.
    IF v_profile.role = 'team_lead' THEN

        IF v_profile.station_id IS NULL
           OR v_team.station_id <> v_profile.station_id
        THEN
            RAISE EXCEPTION 'You can only assign teams from your own station';
        END IF;

        IF v_request.station_id IS NOT NULL
           AND v_request.station_id <> v_profile.station_id
        THEN
            RAISE EXCEPTION 'This request belongs to another station';
        END IF;

    END IF;

    -- Both updates are part of the same transaction.
    UPDATE public.teams
    SET status = 'deployed'
    WHERE id = p_team_id;

        UPDATE public.requests
        SET
            assigned_team_id = p_team_id,
            station_id = COALESCE(station_id, v_team.station_id),
            status = 'assigned',
            updated_at = now()
        WHERE id = p_request_id;

        -- Record the assignment milestone for the resident timeline.
        INSERT INTO public.case_updates (
            request_id,
            author_id,
            status,
            note
        )
        VALUES (
            p_request_id,
            v_user_id,
            'assigned',
            'Rescue team assigned.'
        );

        RETURN p_request_id;
END;
$function$;

REVOKE ALL ON FUNCTION
    public.assign_request_team(uuid, uuid)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION
    public.assign_request_team(uuid, uuid)
TO authenticated;


-- ------------------------------------------------------------
-- 7. Responder and resident update reading permissions
-- ------------------------------------------------------------

DROP POLICY IF EXISTS updates_read_responder
ON public.case_updates;

CREATE POLICY updates_read_responder
ON public.case_updates
FOR SELECT
TO authenticated
USING (
    private.responder_can_access_request(request_id)
);

DROP POLICY IF EXISTS updates_read_resident
ON public.case_updates;

CREATE POLICY updates_read_resident
ON public.case_updates
FOR SELECT
TO authenticated
USING (
    EXISTS (
        SELECT 1
        FROM public.requests r
        WHERE r.id = request_id
          AND r.resident_id = auth.uid()
    )
);

-- The existing updates_resident_insert policy remains intact.
-- Responders write mission updates only through the secure RPC.


-- ------------------------------------------------------------
-- 8. Secure responder mission status updates
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.update_responder_request_status(
    p_request_id uuid,
    p_status text,
    p_note text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_request public.requests%ROWTYPE;
    v_note text;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required';
    END IF;

    IF p_status IS NULL OR p_status NOT IN (
        'on_the_way',
        'on_scene',
        'transporting',
        'rescued'
    ) THEN
        RAISE EXCEPTION 'Invalid mission status';
    END IF;

    IF NOT private.responder_can_update_request(p_request_id) THEN
        RAISE EXCEPTION 'You are not authorised to update this mission';
    END IF;

    SELECT *
    INTO v_request
    FROM public.requests
    WHERE id = p_request_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Rescue request not found';
    END IF;

    -- Enforce mission progress in sequence.
    IF NOT (
        (v_request.status = 'assigned' AND p_status = 'on_the_way')
        OR
        (v_request.status = 'on_the_way' AND p_status = 'on_scene')
        OR
        (v_request.status = 'on_scene' AND p_status = 'transporting')
        OR
        (v_request.status = 'transporting' AND p_status = 'rescued')
    ) THEN
        RAISE EXCEPTION 'Invalid mission progress transition: % to %',
            v_request.status, p_status;
    END IF;

    v_note := COALESCE(
        NULLIF(btrim(p_note), ''),
        CASE p_status
            WHEN 'on_the_way'
                THEN 'Rescue team is on the way.'
            WHEN 'on_scene'
                THEN 'Rescue team has arrived at the location.'
            WHEN 'transporting'
                THEN 'Resident is being transported.'
            WHEN 'rescued'
                THEN 'Rescue operation completed.'
        END
    );

    IF length(v_note) > 4000 THEN
        RAISE EXCEPTION 'Mission update note cannot exceed 4000 characters';
    END IF;

    UPDATE public.requests
    SET
        status = p_status,
        updated_at = now()
    WHERE id = p_request_id;

    INSERT INTO public.case_updates (
        request_id,
        author_id,
        status,
        note
    )
    VALUES (
        p_request_id,
        auth.uid(),
        p_status,
        v_note
    );
END;
$function$;

REVOKE ALL ON FUNCTION
    public.update_responder_request_status(uuid, text, text)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION
    public.update_responder_request_status(uuid, text, text)
TO authenticated;


COMMIT;

-- ============================================================
-- End migration 015
-- ============================================================
