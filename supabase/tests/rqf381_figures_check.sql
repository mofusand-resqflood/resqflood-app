-- RQF-381: read-only. The figures the Reports screen should show for each
-- station, counted straight from the requests table.
with r as (
  select coalesce(t.station_id, q.station_id) as station_id,
         q.status, q.source, q.assigned_team_id
  from public.requests q
  left join public.teams t on t.id = q.assigned_team_id
)
select
  coalesce(s.code, '(no station)') as station,
  count(*) as received,
  count(*) filter (where r.status = 'rescued') as completed,
  count(*) filter (where r.assigned_team_id is null
                     and r.status in ('pending', 'acknowledged')) as unassigned,
  count(*) filter (where r.status = 'pending') as pending,
  count(*) filter (where r.source = 'sms') as sms,
  count(*) filter (where r.source = 'offline_sync') as offline_sync
from r
left join public.stations s on s.id = r.station_id
group by s.code
order by s.code;
