-- RQF-352: remove the open (USING true) policies on cases and equipment and
-- replace them with policies for approved, active responders only.
-- Residents, shelter managers and signed-out users can no longer read or
-- change cases or equipment.

DROP POLICY IF EXISTS "Allow read cases" ON public.cases;
DROP POLICY IF EXISTS "Allow update cases" ON public.cases;
DROP POLICY IF EXISTS "Allow read equipment" ON public.equipment;

-- Field responders, team leads and dispatchers read cases (Requests screen).
CREATE POLICY "cases_select_approved_responders" ON public.cases
  FOR SELECT TO authenticated
  USING (private.can_read_team_directory());

-- The same group updates cases (status changes, team assignment).
CREATE POLICY "cases_update_approved_responders" ON public.cases
  FOR UPDATE TO authenticated
  USING (private.can_read_team_directory())
  WITH CHECK (private.can_read_team_directory());

-- The app never uses cases or equipment while signed out.
REVOKE ALL ON TABLE public.cases FROM anon;
REVOKE ALL ON TABLE public.equipment FROM anon;
