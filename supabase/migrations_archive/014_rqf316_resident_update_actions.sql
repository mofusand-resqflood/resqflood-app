
-- RQF-316: Allow residents to send updates on their own active requests.
-- Restore the original responder visibility function and read access.

CREATE OR REPLACE FUNCTION private.case_visible(p_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.requests q
    WHERE q.id = p_id
      AND private.responder_scope(q.station_id, q.zone)
  );
$$;

GRANT SELECT, INSERT ON public.case_updates TO authenticated;

DROP POLICY IF EXISTS updates_read_responder
ON public.case_updates;

CREATE POLICY updates_read_responder
ON public.case_updates
FOR SELECT
TO authenticated
USING (
    private.case_visible(request_id)
);

DROP POLICY IF EXISTS updates_resident_insert
ON public.case_updates;

CREATE POLICY updates_resident_insert
ON public.case_updates
FOR INSERT
TO authenticated
WITH CHECK (
    author_id = (SELECT auth.uid())
    AND status IS NULL
    AND EXISTS (
        SELECT 1
        FROM public.requests q
        WHERE q.id = case_updates.request_id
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
