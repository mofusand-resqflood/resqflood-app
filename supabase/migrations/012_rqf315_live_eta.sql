-- RQF-315. Forward migration: never rewrite 007, 010, or 011.
BEGIN;

-- An ETA from the previous assignment must not become the new team's ETA.
-- This trigger sorts after guard_request_write, preserving its authorization.
CREATE FUNCTION private.rqf315_reset_assignment_eta()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF ROW(NEW.assigned_team, NEW.assigned_responder_id)
     IS DISTINCT FROM
     ROW(OLD.assigned_team, OLD.assigned_responder_id) THEN
    NEW.last_known_eta_minutes := NULL;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL
ON FUNCTION private.rqf315_reset_assignment_eta()
FROM PUBLIC, anon, authenticated;

CREATE TRIGGER rqf315_reset_assignment_eta
BEFORE UPDATE OF assigned_team, assigned_responder_id
ON public.requests
FOR EACH ROW
EXECUTE FUNCTION private.rqf315_reset_assignment_eta();

CREATE FUNCTION private.resident_can_track_team(
  p_team text,
  p_responder uuid,
  p_request uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT private.is_resident()
    AND EXISTS (
      SELECT 1
      FROM public.requests q
      JOIN public.members m
        ON m.id = p_responder
       AND m.team_id = p_team
      JOIN public.responder_members r
        ON r.id = m.id
       AND r.is_active
      JOIN public.profiles p
        ON p.id = m.id
       AND p.role = 'first_responder'
      JOIN public.teams t
        ON t.id = m.team_id
       AND t.is_active
      JOIN public.stations s
        ON s.id = m.station_id
       AND s.is_active
      WHERE q.id = p_request
        AND q.resident_id = auth.uid()
        AND q.status IN (
          'pending',
          'acknowledged',
          'assigned',
          'on_the_way',
          'on_scene',
          'transporting'
        )
        AND (
          q.assigned_team = p_team
          OR (
            q.assigned_team IS NULL
            AND q.assigned_responder_id = m.id
          )
        )
    );
$$;

REVOKE ALL
ON FUNCTION private.resident_can_track_team(text, uuid, uuid)
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE
ON FUNCTION private.resident_can_track_team(text, uuid, uuid)
TO authenticated;

DROP POLICY IF EXISTS team_locations_select_authenticated
ON public.team_locations;

CREATE POLICY rqf315_resident_assigned_team_location_read
ON public.team_locations
FOR SELECT
TO authenticated
USING (
  is_on_duty
  AND is_broadcasting
  AND mission_status IN (
    'en_route',
    'on_scene',
    'transporting'
  )
  AND private.resident_can_track_team(
    team_id,
    responder_id,
    request_id
  )
);

-- Normally already published by the foundations;
-- safe after publication repair.
DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['requests', 'team_locations'] LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime'
        AND schemaname = 'public'
        AND tablename = t
    ) THEN
      EXECUTE format(
        'ALTER PUBLICATION supabase_realtime ADD TABLE public.%I',
        t
      );
    END IF;
  END LOOP;
END
$$;

COMMIT;
