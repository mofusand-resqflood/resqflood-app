-- RQF-383: one day of sample data for testing. Everything is named TEST.
-- Run the CLEAN UP part at the bottom when you finish.

insert into public.cases (id, case_ref, title, priority, status, created_at)
values
  (gen_random_uuid(), 'TEST-SHIFT-1', 'TEST family on roof', 'P1', 'pending', now() - interval '22 hours'),
  (gen_random_uuid(), 'TEST-SHIFT-2', 'TEST elderly needs medicine', 'P2', 'assigned', now() - interval '15 hours'),
  (gen_random_uuid(), 'TEST-SHIFT-3', 'TEST car stuck in water', 'P3', 'resolved', now() - interval '9 hours'),
  (gen_random_uuid(), 'TEST-SHIFT-4', 'TEST food request', 'P4', 'pending', now() - interval '2 hours')
on conflict (case_ref) do nothing;

insert into public.case_updates (case_id, note, created_at)
select id, 'TEST boat could not reach the house', now() - interval '3 hours'
from public.cases where case_ref = 'TEST-SHIFT-1';

insert into public.blocked_roads
  (reporter_id, road_name, note, latitude, longitude, status, created_at)
select id, 'TEST Jalan Sample', 'Obstacle: Fallen Tree', 1.5590, 103.6380,
       'verified', now() - interval '6 hours'
from public.profiles
where role in ('first_responder', 'field_responder', 'team_lead', 'dispatcher')
  and approval_status = 'approved'
limit 1;

insert into public.equipment (id, name, status)
values (gen_random_uuid(), 'TEST Boat engine', 'maintenance');

-- CLEAN UP (select these lines and run them after testing):
-- delete from public.case_updates where note like 'TEST %';
-- delete from public.cases where case_ref like 'TEST-SHIFT-%';
-- delete from public.blocked_roads where road_name = 'TEST Jalan Sample';
-- delete from public.equipment where name = 'TEST Boat engine';
-- delete from public.shift_logs where summary_text like '%TEST-SHIFT-%';
