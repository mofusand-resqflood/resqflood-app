-- Run once in the SQL editor, AFTER 20270107000000_medium_priority_fixes.sql.
-- It only records in the history what is already in the database.
insert into supabase_migrations.schema_migrations (version, name) values
  ('20270102000000', 'rqf447_pps_dropoff'),
  ('20270107000000', 'medium_priority_fixes')
on conflict (version) do nothing;
