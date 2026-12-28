-- RQF-381: station activity and operational quality figures. Safe to run twice.
-- Responders get counts only, never the request rows.

-- The app's offline sync saves source = 'offline_sync', so it must be allowed
-- to write that column. Without this, queued SOS requests cannot be sent.
grant insert (source) on public.requests to authenticated;

-- A request belongs to the station of its team, or else its own station.
create or replace view private.rqf381_station_requests_v as
select
  coalesce(t.station_id, r.station_id) as station_id,
  r.status,
  r.source,
  r.assigned_team_id
from public.requests r
left join public.teams t on t.id = r.assigned_team_id;

create or replace view private.rqf381_station_received_v as
select station_id, count(*)::bigint as received_count
from private.rqf381_station_requests_v
where station_id is not null
group by station_id;

create or replace view private.rqf381_station_completed_v as
select station_id, count(*)::bigint as completed_count
from private.rqf381_station_requests_v
where station_id is not null and status = 'rescued'
group by station_id;

create or replace view private.rqf381_station_unassigned_v as
select station_id, count(*)::bigint as unassigned_count
from private.rqf381_station_requests_v
where station_id is not null
  and assigned_team_id is null
  and status in ('pending', 'acknowledged')
group by station_id;

create or replace view private.rqf381_station_pending_v as
select station_id, count(*)::bigint as pending_count
from private.rqf381_station_requests_v
where station_id is not null and status = 'pending'
group by station_id;

create or replace view private.rqf381_station_offline_origin_v as
select
  station_id,
  count(*) filter (where source in ('sms', 'offline_sync'))::bigint
    as offline_origin_count,
  count(*) filter (where source = 'sms')::bigint as sms_count,
  count(*) filter (where source = 'offline_sync')::bigint
    as offline_sync_count
from private.rqf381_station_requests_v
where station_id is not null
group by station_id;

revoke all on
  private.rqf381_station_requests_v,
  private.rqf381_station_received_v,
  private.rqf381_station_completed_v,
  private.rqf381_station_unassigned_v,
  private.rqf381_station_pending_v,
  private.rqf381_station_offline_origin_v
from public, anon, authenticated;

drop function if exists public.get_my_station_activity_summary();

create function public.get_my_station_activity_summary()
returns table (
  station_id uuid,
  received_count bigint,
  completed_count bigint,
  unassigned_count bigint,
  pending_count bigint,
  offline_origin_count bigint,
  sms_count bigint,
  offline_sync_count bigint,
  unlinked_count bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_station_id uuid;
begin
  if not private.active_responder() then
    raise exception 'An active approved responder account is required.'
      using errcode = '42501';
  end if;

  select s.station_id into v_station_id
  from public.get_my_station_area() as s
  limit 1;

  if v_station_id is null then
    return;
  end if;

  return query
  select
    v_station_id,
    coalesce(r.received_count, 0),
    coalesce(c.completed_count, 0),
    coalesce(u.unassigned_count, 0),
    coalesce(p.pending_count, 0),
    coalesce(o.offline_origin_count, 0),
    coalesce(o.sms_count, 0),
    coalesce(o.offline_sync_count, 0),
    (select count(*) from private.rqf381_station_requests_v q
      where q.station_id is null)
  from (select 1) as seed
  left join private.rqf381_station_received_v r
    on r.station_id = v_station_id
  left join private.rqf381_station_completed_v c
    on c.station_id = v_station_id
  left join private.rqf381_station_unassigned_v u
    on u.station_id = v_station_id
  left join private.rqf381_station_pending_v p
    on p.station_id = v_station_id
  left join private.rqf381_station_offline_origin_v o
    on o.station_id = v_station_id;
end;
$$;

revoke all on function public.get_my_station_activity_summary()
  from public, anon;
grant execute on function public.get_my_station_activity_summary()
  to authenticated;
