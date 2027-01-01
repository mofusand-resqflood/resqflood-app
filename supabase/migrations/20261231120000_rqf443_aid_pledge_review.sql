-- =============================================================================
-- RQF-443: First responder review (approve / reject) for incoming aid pledges
-- =============================================================================

ALTER TABLE public.aid_pledges
  ADD COLUMN IF NOT EXISTS rejection_reason TEXT,
  ADD COLUMN IF NOT EXISTS reviewed_by UUID REFERENCES auth.users(id),
  ADD COLUMN IF NOT EXISTS reviewed_at TIMESTAMPTZ;

-- Allow 'rejected' alongside existing statuses.
-- If your table used a custom constraint name, drop that name instead.
ALTER TABLE public.aid_pledges
  DROP CONSTRAINT IF EXISTS aid_pledges_status_check;

ALTER TABLE public.aid_pledges
  ADD CONSTRAINT aid_pledges_status_check
  CHECK (status IN ('pledged', 'in_transit', 'delivered', 'cancelled', 'rejected'));

-- Ensure RLS is enabled
ALTER TABLE public.aid_pledges ENABLE ROW LEVEL SECURITY;

-- Enable Realtime on aid_pledges (idempotent)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'aid_pledges'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.aid_pledges;
  END IF;
END $$;

-- RLS: Dispatchers and team leads can view aid pledges
-- (Also required for UPDATE ... RETURNING / .select('id') after status changes)
DROP POLICY IF EXISTS "Dispatchers and team leads can view aid pledges" ON public.aid_pledges;
DROP POLICY IF EXISTS "Dispatchers and team leads can view offered pledges" ON public.aid_pledges;
CREATE POLICY "Dispatchers and team leads can view aid pledges"
ON public.aid_pledges
FOR SELECT
TO authenticated
USING (
  EXISTS (
    SELECT 1
    FROM public.profiles p
    WHERE p.id = auth.uid()
      AND p.role IN ('dispatcher', 'team_lead')
  )
);

-- RLS: Dispatchers and team leads can approve or reject Offered ('pledged') pledges
DROP POLICY IF EXISTS "Dispatchers and team leads can review offered pledges" ON public.aid_pledges;
CREATE POLICY "Dispatchers and team leads can review offered pledges"
ON public.aid_pledges
FOR UPDATE
TO authenticated
USING (
  status = 'pledged'
  AND EXISTS (
    SELECT 1
    FROM public.profiles p
    WHERE p.id = auth.uid()
      AND p.role IN ('dispatcher', 'team_lead')
  )
)
WITH CHECK (
  status IN ('in_transit', 'rejected')
  AND (
    status = 'in_transit'
    OR (rejection_reason IS NOT NULL AND length(trim(rejection_reason)) > 0)
  )
  AND (reviewed_by IS NULL OR reviewed_by = auth.uid())
);