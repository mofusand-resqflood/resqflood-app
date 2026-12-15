-- Baseline part 2: things `supabase db dump` does not include.
-- Copied from the hosted ResQFlood database on 15 Dec 2026 (read-only check).
--   1. Storage bucket `incident-photos` and its 6 policies (storage schema).
--   2. Realtime publication tables.
-- Safe to run again: every step checks first.
-- Needs the private.* helper functions from the baseline dump (part 1).

BEGIN;

-- 1. Storage bucket ---------------------------------------------------------
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('incident-photos', 'incident-photos', false, 5242880, ARRAY['image/jpeg'])
ON CONFLICT (id) DO UPDATE
SET public = EXCLUDED.public,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

-- 2. Storage policies (names kept exactly as on hosted) ---------------------
DROP POLICY IF EXISTS "personal_sos_read 1cuy8kc_0" ON storage.objects;
CREATE POLICY "personal_sos_read 1cuy8kc_0"
ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'incident-photos'
  AND private.can_use_personal_sos()
  AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
);

DROP POLICY IF EXISTS "personal_sos_upload 1cuy8kc_0" ON storage.objects;
CREATE POLICY "personal_sos_upload 1cuy8kc_0"
ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'incident-photos'
  AND private.can_use_personal_sos()
  AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
);

DROP POLICY IF EXISTS "resident reads own incident photo" ON storage.objects;
CREATE POLICY "resident reads own incident photo"
ON storage.objects
FOR SELECT TO authenticated
USING (
  private.is_resident()
  AND bucket_id = 'incident-photos'
  AND (storage.foldername(name))[1] = auth.uid()::text
);

DROP POLICY IF EXISTS "resident uploads own incident photo" ON storage.objects;
CREATE POLICY "resident uploads own incident photo"
ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  private.is_resident()
  AND bucket_id = 'incident-photos'
  AND (storage.foldername(name))[1] = auth.uid()::text
);

DROP POLICY IF EXISTS "responders read scoped case photos" ON storage.objects;
CREATE POLICY "responders read scoped case photos"
ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'incident-photos'
  AND private.responder_photo_visible(name)
);

DROP POLICY IF EXISTS "responders upload own road photo" ON storage.objects;
CREATE POLICY "responders upload own road photo"
ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'incident-photos'
  AND (SELECT private.active_responder())
  AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
);

-- 3. Realtime tables ----------------------------------------------------------
DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'aid_pledges',
    'announcements',
    'blocked_roads',
    'case_updates',
    'cases',
    'chat_messages',
    'convoys',
    'equipment',
    'panic_alerts',
    'requests',
    'shelters',
    'stock_items',
    'team_locations'
  ]
  LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime'
        AND schemaname = 'public'
        AND tablename = t
    ) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
    END IF;
  END LOOP;
END
$$;

COMMIT;