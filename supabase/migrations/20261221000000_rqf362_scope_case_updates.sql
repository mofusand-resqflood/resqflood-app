-- RQF-362: close the open case_updates policies.
-- The hosted project had two policies (not in this repo) that let anyone with the
-- public app key, signed in or not, read every case update and add new ones:
--   "Allow read case_updates"   (SELECT, anon and authenticated, using true)
--   "Allow insert case_updates" (INSERT, anon and authenticated, check true)
-- The responder case timeline writes rows with case_id (not request_id), and the
-- scoped policies only cover request_id rows. So the scoped policies for case_id
-- rows are added first, then the open ones are dropped.

-- 0. The hosted table already has these columns (added by hand). A fresh database
--    built from the repo does not, so they are added here. Nothing changes on hosted.
ALTER TABLE public.case_updates
  ADD COLUMN IF NOT EXISTS case_id uuid REFERENCES public.cases(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS message text,
  ADD COLUMN IF NOT EXISTS update_type text DEFAULT 'status',
  ADD COLUMN IF NOT EXISTS actor_name text DEFAULT 'System',
  ADD COLUMN IF NOT EXISTS actor_role text DEFAULT 'system';
ALTER TABLE public.case_updates ALTER COLUMN request_id DROP NOT NULL;
ALTER TABLE public.case_updates ALTER COLUMN author_id DROP NOT NULL;
ALTER TABLE public.case_updates ALTER COLUMN note SET DEFAULT '';

-- 1. Approved, active responders (same rule as the cases table) read case timelines.
DROP POLICY IF EXISTS case_updates_case_select_responders ON public.case_updates;
CREATE POLICY case_updates_case_select_responders ON public.case_updates
  FOR SELECT TO authenticated
  USING (case_id IS NOT NULL AND private.can_read_team_directory());

-- 2. They may add a timeline entry only as themselves (author_id defaults to auth.uid()).
DROP POLICY IF EXISTS case_updates_case_insert_responders ON public.case_updates;
CREATE POLICY case_updates_case_insert_responders ON public.case_updates
  FOR INSERT TO authenticated
  WITH CHECK (
    case_id IS NOT NULL
    AND request_id IS NULL
    AND author_id = (SELECT auth.uid())
    AND private.can_read_team_directory()
  );

-- 3. Drop the two open policies.
DROP POLICY IF EXISTS "Allow read case_updates" ON public.case_updates;
DROP POLICY IF EXISTS "Allow insert case_updates" ON public.case_updates;

-- 4. Signed-out users get no access to this table at all.
REVOKE ALL ON TABLE public.case_updates FROM anon;
