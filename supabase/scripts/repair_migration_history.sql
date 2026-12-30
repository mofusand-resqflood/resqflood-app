-- High item 19: record migrations that are already in the live database but
-- are missing from its history. It changes only the history table.
-- Run once, AFTER 20270105000000 and 20270106000000 have been run.

begin;

do $$
begin
  if to_regclass('public.tactical_alerts') is null
     or to_regclass('public.shift_logs') is null
     or to_regclass('public.convoy_cargo') is null
     or to_regclass('public.household_lookup_log') is null
     or to_regprocedure('public.upsert_team_location(jsonb)') is null then
    raise exception 'Some migrations are not in this database yet. Nothing was recorded.';
  end if;
end $$;

insert into supabase_migrations.schema_migrations (version, name) values
  ('20261225020000', 'rqf431_occupancy'),
  ('20261225030000', 'rqf431_urgent_needs'),
  ('20261227010000', 'rqf438_unloading_checklist'),
  ('20261228000000', 'rqf383_shift_briefing'),
  ('20261229000000', 'rqf390_readiness_checklist'),
  ('20261230000000', 'rqf381_activity_analytics'),
  ('20261231000000', 'rqf439_vulnerability_summary'),
  ('20261231010000', 'rqf423_proof_of_delivery'),
  ('20261231020000', 'rqf437_offline_checkin'),
  ('20270101000000', 'rqf446_tactical_alerts'),
  ('20270105000000', 'critical_rescue_fixes'),
  ('20270106000000', 'high_priority_fixes')
on conflict (version) do nothing;

-- This number was first used on the live database for the RQF-390 checklist.
-- In GitHub it belongs to RQF-435, which is also in the database.
update supabase_migrations.schema_migrations
set name = 'rqf435_org_profile'
where version = '20261227000000' and name = 'rqf390_readiness_checklist';

commit;

select version, name from supabase_migrations.schema_migrations order by version;
