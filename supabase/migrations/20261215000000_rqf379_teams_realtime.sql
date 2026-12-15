-- RQF-379: send live changes of `teams` (status, zone) to the Teams screen.
-- `requests` and `cases` are already in the realtime publication; `teams`
-- was not, so a team status change did not reach the app until a mission
-- changed. Run once in the Supabase SQL editor. Safe to run again.

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'teams'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.teams;
  END IF;
END
$$;
 