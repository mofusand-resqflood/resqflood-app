-- RQF-382: 30 sample cases for STN-ALPHA, for testing in the app only.
-- Run it on the day you test (the figures count today's cases).
insert into public.requests
  (id, station_id, assigned_team_id, zone, status, source, description,
   created_at)
select
  ('38200000-0000-4000-9000-' || lpad(g::text, 12, '0'))::uuid,
  s.id,
  case when g between 1 and 3 or g between 9 and 18 then t.id end,
  case when g <= 20 then 'TEST North' else 'TEST South' end,
  case
    when g between 1 and 8 or g between 21 and 24
      then (array['assigned','on_the_way','on_scene','transporting'])[((g - 1) % 4) + 1]
    when g between 9 and 18 or g between 25 and 29
      then case when g % 2 = 0 then 'rescued' else 'closed' end
    else 'cancelled'
  end,
  'sms',
  'TEST-382 sample case',
  now() - interval '40 minutes'
from public.stations s
join public.teams t on t.station_id = s.id and t.name = 'Alpha Boat Team'
cross join generate_series(1, 30) as g
where s.code = 'STN-ALPHA';

insert into public.case_updates (request_id, status, note, created_at)
select r.id, e.status, 'TEST-382',
       r.created_at + make_interval(
         mins => right(r.id::text, 12)::int + e.extra)
from public.requests r
cross join (values ('acknowledged', 0), ('on_scene', 1)) as e(status, extra)
where r.description = 'TEST-382 sample case';

-- After testing, remove the "--" below and run only these lines.
-- delete from public.case_updates where request_id in (select id from public.requests where description = 'TEST-382 sample case') or case_id in (select id from public.requests where description = 'TEST-382 sample case');
-- delete from public.cases where id in (select id from public.requests where description = 'TEST-382 sample case');
-- delete from public.requests where description = 'TEST-382 sample case';
