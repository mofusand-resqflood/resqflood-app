-- RQF-384: Track request origin ('app', 'sms', 'offline_sync') on public.requests
ALTER TABLE public.requests
  ADD COLUMN IF NOT EXISTS source text NOT NULL DEFAULT 'app';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'requests_source_check'
  ) THEN
    ALTER TABLE public.requests
      ADD CONSTRAINT requests_source_check
      CHECK (source IN ('app', 'sms', 'offline_sync'));
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_requests_source ON public.requests (source);

-- Reload PostgREST schema cache so Edge Functions immediately see `source`
NOTIFY pgrst, 'reload schema';

GRANT USAGE ON SCHEMA public TO service_role;
GRANT ALL PRIVILEGES ON TABLE
  public.requests,
  public.case_updates,
  public.profiles,
  public.stations
TO service_role;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'requests'
      AND policyname = 'service_role_all_requests'
  ) THEN
    CREATE POLICY service_role_all_requests
      ON public.requests
      FOR ALL
      TO service_role
      USING (true)
      WITH CHECK (true);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'case_updates'
      AND policyname = 'service_role_all_case_updates'
  ) THEN
    CREATE POLICY service_role_all_case_updates
      ON public.case_updates
      FOR ALL
      TO service_role
      USING (true)
      WITH CHECK (true);
  END IF;
END $$;
