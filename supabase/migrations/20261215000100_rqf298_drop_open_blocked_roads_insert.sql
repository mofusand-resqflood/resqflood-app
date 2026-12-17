-- RQF-298: a resident may only create a blocked road report with status
-- 'pending'. The baseline still contains an old policy with WITH CHECK (true)
-- that lets any signed-in user insert a road as 'verified'. Policies are
-- combined with OR, so that old policy defeats blocked_roads_insert_own_pending.
-- This removes only the old policy. The safe policy stays.
drop policy if exists "Allow authenticated insert blocked_roads"
  on public.blocked_roads;
