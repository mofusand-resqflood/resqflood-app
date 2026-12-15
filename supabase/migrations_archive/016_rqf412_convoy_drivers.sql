-- RQF-412: volunteer driver names for the Home active delivery card.
-- Additive only. Existing RLS, grants and realtime on public.convoys
-- (from 011_rqf403_shelter_foundation.sql) already cover this column.
BEGIN;

ALTER TABLE public.convoys
  ADD COLUMN IF NOT EXISTS driver_names text[] NOT NULL DEFAULT '{}';

COMMENT ON COLUMN public.convoys.driver_names IS
  'Display names of volunteer drivers on this convoy (no phone numbers).';

COMMIT;