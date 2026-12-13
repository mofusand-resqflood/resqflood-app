
-- RQF-316: Restrict team GPS visibility.
-- Active responders can read broadcasting team locations.
-- Residents can only read locations linked to their own active request.

GRANT SELECT ON public.team_locations TO authenticated;

-- The old policy used USING (true), exposing every row
-- to every authenticated user. Replace it with scoped access.
DROP POLICY IF EXISTS team_locations_select_authenticated
ON public.team_locations;

DROP POLICY IF EXISTS team_locations_responder_read
ON public.team_locations;

DROP POLICY IF EXISTS team_locations_resident_active_request_read
ON public.team_locations;

GRANT EXECUTE ON FUNCTION private.active_responder()
TO authenticated;

CREATE POLICY team_locations_responder_read
ON public.team_locations
FOR SELECT
TO authenticated
USING (
    private.active_responder()
    AND is_broadcasting = true
);

CREATE POLICY team_locations_resident_active_request_read
ON public.team_locations
FOR SELECT
TO authenticated
USING (
    is_broadcasting = true
    AND request_id IS NOT NULL
    AND EXISTS (
        SELECT 1
        FROM public.requests q
        WHERE q.id = team_locations.request_id
          AND q.resident_id = (SELECT auth.uid())
          AND q.status IN (
              'pending',
              'acknowledged',
              'assigned',
              'on_the_way',
              'on_scene',
              'transporting'
          )
    )
);
