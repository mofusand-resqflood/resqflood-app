-- RQF-384: remember where a queue case came from ('app', 'sms', 'offline_sync').
-- public.requests.source already exists in the hosted baseline, so only public.cases needs it.
ALTER TABLE public.cases
  ADD COLUMN IF NOT EXISTS source text NOT NULL DEFAULT 'app';
 
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'cases_source_check'
      AND conrelid = 'public.cases'::regclass
  ) THEN
    ALTER TABLE public.cases
      ADD CONSTRAINT cases_source_check
      CHECK (source IN ('app', 'sms', 'offline_sync'));
  END IF;
END $$;
 
-- Existing demo rows that were flagged offline keep their meaning.
UPDATE public.cases SET source = 'offline_sync'
WHERE is_offline_sync = true AND source = 'app';
 
NOTIFY pgrst, 'reload schema';
 