-- ResQFlood critical fixes (improvement list items 1 to 7).
-- Safe to run more than once.

begin;

-- ---------------------------------------------------------------------------
-- Items 1: every resident SOS also appears in the responder Requests tab.
-- The Requests tab reads public.cases, so each request gets a case row with
-- the SAME id, and the two rows are kept in step.
-- ---------------------------------------------------------------------------
alter table public.cases add column if not exists description text;
alter table public.cases add column if not exists people_count integer;
alter table public.cases add column if not exists victim_categories text[];
alter table public.cases add column if not exists water_depth_category text;
alter table public.cases add column if not exists water_depth_min_m numeric;
alter table public.cases add column if not exists water_depth_max_m numeric;
alter table public.cases add column if not exists photo_path text;

create or replace function private.case_status_for(p_request_status text)
returns text language sql immutable set search_path = ''
as $$
  select case p_request_status
    when 'acknowledged' then 'pending'
    when 'on_the_way' then 'in_progress'
    when 'rescued' then 'resolved'
    when 'closed' then 'resolved'
    when 'cancelled' then 'resolved'
    else p_request_status
  end;
$$;

create or replace function private.insert_case_for_request(r public.requests)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  compact text := upper(replace(r.id::text, '-', ''));
begin
  insert into public.cases (
    id, case_ref, title, priority, status, latitude, longitude,
    assigned_team_id, is_duplicate, is_offline_sync, source, created_at,
    description, people_count, victim_categories, water_depth_category,
    water_depth_min_m, water_depth_max_m, photo_path
  ) values (
    r.id,
    case when r.source = 'sms'
      then 'SMS-' || substr(compact, 1, 8)
      else 'SOS-' || substr(compact, 1, 12) end,
    case when r.source = 'sms' then 'SMS SOS: ' else '' end
      || coalesce(nullif(btrim(r.help_type), ''), 'Rescue Request'),
    case r.priority when 'critical' then 'P1' when 'high' then 'P2' else 'P3' end,
    private.case_status_for(r.status),
    r.latitude, r.longitude,
    coalesce(r.assigned_team_id, r.assigned_responder_id),
    false, r.source <> 'app', r.source, r.created_at,
    r.description, r.people_count, r.victim_categories, r.water_depth_category,
    r.water_depth_min_m, r.water_depth_max_m, r.photo_path
  )
  on conflict do nothing;
end;
$$;

create or replace function private.sync_request_to_case()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    perform private.insert_case_for_request(new);
  elsif pg_trigger_depth() = 1 then
    update public.cases c set
      status = private.case_status_for(new.status),
      assigned_team_id = case
        when new.assigned_team_id is distinct from old.assigned_team_id
          or new.assigned_responder_id is distinct from old.assigned_responder_id
        then coalesce(new.assigned_team_id, new.assigned_responder_id)
        else c.assigned_team_id end,
      latitude = new.latitude,
      longitude = new.longitude,
      description = new.description,
      people_count = new.people_count,
      photo_path = new.photo_path
    where c.id = new.id;
  end if;
  return new;
exception when others then
  -- Copying to the queue must never stop an SOS from being saved.
  raise warning 'sync_request_to_case failed for %: %', new.id, sqlerrm;
  return new;
end;
$$;

drop trigger if exists requests_sync_to_case on public.requests;
create trigger requests_sync_to_case
  after insert or update on public.requests
  for each row execute function private.sync_request_to_case();

-- A responder accepts, assigns or progresses the case: the resident's request
-- must change too.
create or replace function private.sync_case_to_request()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  r public.requests%rowtype;
  v_uid uuid := auth.uid();
  v_role text;
  v_team uuid;
  v_responder uuid;
  v_status text;
begin
  if pg_trigger_depth() > 1 then
    return new;
  end if;

  select * into r from public.requests where id = new.id for update;
  if not found then
    return new;
  end if;

  -- New assignment.
  if new.assigned_team_id is not null
     and new.assigned_team_id is distinct from old.assigned_team_id
     and r.status in ('pending', 'acknowledged') then
    select id into v_team from public.teams where id = new.assigned_team_id;
    if v_team is null then
      -- "Accept Mission" by a responder who leads no team stores their own id.
      select id into v_responder from public.profiles
        where id = new.assigned_team_id;
      if v_responder is null then
        return new;
      end if;
      select team_id into v_team from public.team_memberships
        where profile_id = v_responder limit 1;
    end if;

    if v_uid is not null then
      select role into v_role from public.profiles where id = v_uid;
      if v_role not in ('dispatcher', 'team_lead')
         and v_responder is distinct from v_uid
         and not exists (select 1 from public.teams t
                         where t.id = v_team and t.team_lead_id = v_uid) then
        raise exception 'You are not authorised to assign this rescue';
      end if;
    end if;

    update public.requests set
      assigned_team_id = v_team,
      assigned_responder_id = v_responder,
      status = 'assigned'
    where id = new.id;

    if v_team is not null then
      update public.teams set status = 'deployed' where id = v_team;
    end if;

    insert into public.case_updates (request_id, case_id, author_id, status, note)
    values (new.id, new.id, v_uid, 'assigned', 'Rescue team assigned.');

    return new;
  end if;

  -- Mission progress from Case Details.
  if new.status is distinct from old.status then
    v_status := case new.status
      when 'in_progress' then 'on_the_way'
      when 'on_scene' then 'on_scene'
      when 'transporting' then 'transporting'
      when 'resolved' then 'rescued'
      else null end;
    if v_status is not null
       and r.status not in ('rescued', 'closed', 'cancelled') then
      update public.requests set status = v_status where id = new.id;
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists cases_sync_to_request on public.cases;
create trigger cases_sync_to_request
  after update on public.cases
  for each row execute function private.sync_case_to_request();

-- One history: a row written for the request also shows on the case, and the
-- responder's status or ETA rows show to the resident.
create or replace function private.link_case_update()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if new.case_id is null and new.request_id is not null
     and exists (select 1 from public.cases where id = new.request_id) then
    update public.case_updates set case_id = new.request_id where id = new.id;
  elsif new.request_id is null and new.case_id is not null
     and new.update_type in ('status', 'eta_delay')
     and exists (select 1 from public.requests where id = new.case_id) then
    update public.case_updates set request_id = new.case_id where id = new.id;
  end if;
  return new;
end;
$$;

drop trigger if exists case_updates_link_case on public.case_updates;
create trigger case_updates_link_case
  after insert on public.case_updates
  for each row execute function private.link_case_update();

-- Put the requests that are still open into the Requests tab now.
-- Old SMS reports already have their own case row, so they are skipped.
select private.insert_case_for_request(r)
from public.requests r
where r.status not in ('rescued', 'closed', 'cancelled')
  and not exists (
    select 1 from public.cases c
    where c.id = r.id
       or c.case_ref = 'SMS-' || substr(upper(replace(r.id::text, '-', '')), 1, 8)
  );

-- ---------------------------------------------------------------------------
-- Item 2: every member of the assigned team gets the mission.
-- ---------------------------------------------------------------------------
create or replace function private.is_request_crew(
  p_team_id uuid,
  p_responder_id uuid
)
returns boolean language sql stable security definer set search_path = ''
as $$
  select private.active_responder() and (
    p_responder_id = auth.uid()
    or exists (select 1 from public.team_memberships m
               where m.team_id = p_team_id and m.profile_id = auth.uid())
    or exists (select 1 from public.teams t
               where t.id = p_team_id and t.team_lead_id = auth.uid())
  );
$$;

grant execute on function private.is_request_crew(uuid, uuid) to authenticated;

create or replace function private.responder_can_access_request(p_request_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.requests r
    join public.profiles p on p.id = auth.uid()
    where r.id = p_request_id
      and p.is_active is true
      and p.approval_status = 'approved'
      and (
        p.role = 'dispatcher'
        or (p.role = 'team_lead' and p.station_id = r.station_id)
        or private.is_request_crew(r.assigned_team_id, r.assigned_responder_id)
      )
  );
$$;

create or replace function private.responder_can_update_request(p_request_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.requests r
    where r.id = p_request_id
      and r.status in ('assigned', 'on_the_way', 'on_scene', 'transporting')
      and private.is_request_crew(r.assigned_team_id, r.assigned_responder_id)
  );
$$;

drop policy if exists requests_responder_update_assigned on public.requests;
create policy requests_responder_update_assigned on public.requests
  for update to authenticated
  using (private.is_request_crew(assigned_team_id, assigned_responder_id))
  with check (
    private.is_request_crew(assigned_team_id, assigned_responder_id)
    and status in ('on_the_way', 'on_scene', 'transporting', 'rescued')
  );

drop policy if exists case_updates_responder_insert on public.case_updates;
create policy case_updates_responder_insert on public.case_updates
  for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and private.responder_can_access_request(request_id)
  );

-- ---------------------------------------------------------------------------
-- Item 3: save the team's GPS under the user's real team.
-- ---------------------------------------------------------------------------
create or replace function public.upsert_team_location(p_row jsonb)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_request uuid;
  v_team uuid;
  v_station uuid;
begin
  if not private.active_responder() then
    raise exception 'Only approved responders can share a location'
      using errcode = '42501';
  end if;

  select id into v_request from public.requests
  where id::text = p_row->>'request_id'
    and private.responder_can_access_request(id);

  select t.id, t.station_id into v_team, v_station
  from public.teams t
  where t.team_lead_id = v_uid
     or exists (select 1 from public.team_memberships m
                where m.team_id = t.id and m.profile_id = v_uid)
  order by exists (select 1 from public.requests r
                   where r.id = v_request and r.assigned_team_id = t.id) desc,
           t.name
  limit 1;

  if v_team is null then
    raise exception 'You are not in a rescue team' using errcode = '42501';
  end if;

  insert into public.team_locations (
    team_id, station_id, responder_id, request_id, mission_status,
    is_on_duty, is_broadcasting, latitude, longitude, accuracy_m, heading,
    speed_mps, recorded_at
  ) values (
    v_team::text,
    coalesce(v_station::text, ''),
    v_uid,
    v_request,
    coalesce(p_row->>'mission_status', 'idle'),
    coalesce((p_row->>'is_on_duty')::boolean, true),
    coalesce((p_row->>'is_broadcasting')::boolean, false),
    (p_row->>'latitude')::double precision,
    (p_row->>'longitude')::double precision,
    (p_row->>'accuracy_m')::double precision,
    (p_row->>'heading')::double precision,
    (p_row->>'speed_mps')::double precision,
    coalesce((p_row->>'recorded_at')::timestamptz, now())
  )
  on conflict (team_id) do update set
    station_id = excluded.station_id,
    responder_id = excluded.responder_id,
    request_id = excluded.request_id,
    mission_status = excluded.mission_status,
    is_on_duty = excluded.is_on_duty,
    is_broadcasting = excluded.is_broadcasting,
    latitude = excluded.latitude,
    longitude = excluded.longitude,
    accuracy_m = excluded.accuracy_m,
    heading = excluded.heading,
    speed_mps = excluded.speed_mps,
    recorded_at = excluded.recorded_at,
    updated_at = now();
end;
$$;

revoke all on function public.upsert_team_location(jsonb) from public, anon;
grant execute on function public.upsert_team_location(jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- Item 4: remove the rules that let any signed-in account read or change data.
-- The narrower rules for each role stay.
-- ---------------------------------------------------------------------------
drop policy if exists "Allow authenticated read case_updates" on public.case_updates;
drop policy if exists "Allow authenticated insert case_updates" on public.case_updates;
drop policy if exists "Allow authenticated update cases" on public.cases;
drop policy if exists "Allow manager update stock_items" on public.stock_items;
drop policy if exists "Allow manager insert stock_movements" on public.stock_movements;

-- ---------------------------------------------------------------------------
-- Item 5: an SMS from an unknown number belongs to no resident account.
-- ---------------------------------------------------------------------------
alter table public.requests alter column resident_id drop not null;
alter table public.requests drop constraint if exists requests_resident_or_sms;
alter table public.requests add constraint requests_resident_or_sms
  check (resident_id is not null or source = 'sms');

-- ---------------------------------------------------------------------------
-- Item 7: the SOS is sent first, the photo is attached afterwards.
-- ---------------------------------------------------------------------------
create or replace function public.attach_sos_photo(p_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_path text := auth.uid()::text || '/' || p_id::text || '/photo.jpg';
begin
  if v_uid is null then
    raise exception 'Sign in first' using errcode = '42501';
  end if;

  if not exists (
    select 1 from storage.objects o
    where o.bucket_id = 'incident-photos'
      and o.name = v_path
      and o.metadata->>'mimetype' = 'image/jpeg'
      and (o.metadata->>'size')::bigint between 1 and 5242880
  ) then
    raise exception 'Photo upload is missing or invalid' using errcode = '22023';
  end if;

  update public.requests set photo_path = v_path
  where id = p_id and resident_id = v_uid;

  if not found then
    raise exception 'Request not found' using errcode = '42501';
  end if;
end;
$$;

revoke all on function public.attach_sos_photo(uuid) from public, anon;
grant execute on function public.attach_sos_photo(uuid) to authenticated;

commit;
