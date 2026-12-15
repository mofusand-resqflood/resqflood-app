# Archived migrations

These numbered files (001-018) are the old migrations. They do NOT match the hosted
database and are no longer run. On 13 Dec 2026 the hosted schema was dumped into
supabase/migrations/20261213000000_baseline_hosted.sql (plus
20261213000100_baseline_storage_realtime.sql). Keep these only for history.

New schema changes: run `supabase migration new <short_name>` and put the SQL in the
new timestamped file in supabase/migrations. Do not use numbers like 019.