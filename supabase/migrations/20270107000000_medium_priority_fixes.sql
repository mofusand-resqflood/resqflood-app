-- ResQFlood Medium items 32, 33 and 34. Safe to run again.

begin;

-- ---------------------------------------------------------------------------
-- Item 32: the case and the team change together, or not at all.
-- The existing case triggers copy the assignment to the resident's request.
-- ---------------------------------------------------------------------------
create or replace function public.assign_case_team(p_case_id uuid, p_team_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_role text;
  v_case public.cases%rowtype;
  v_team public.teams%rowtype;
begin
  if v_uid is null or not private.active_responder() then
    raise exception 'You are not authorised to assign rescue teams'
      using errcode = '42501';
  end if;
  select role into v_role from public.profiles where id = v_uid;

  select * into v_case from public.cases where id = p_case_id for update;
  if not found then
    raise exception 'Case not found.';
  end if;
  if v_case.assigned_team_id is not null then
    raise exception 'This case has already been assigned to a team.';
  end if;
  if v_case.status <> 'pending' then
    raise exception 'This case cannot be assigned in its current status.';
  end if;

  -- "Accept Mission" by a responder who leads no team stores their own id.
  if p_team_id <> v_uid then
    select * into v_team from public.teams where id = p_team_id for update;
    if not found then
      raise exception 'Rescue team not found.';
    end if;
    if v_role not in ('dispatcher', 'team_lead')
       and v_team.team_lead_id is distinct from v_uid then
      raise exception 'Only dispatchers and team leads can assign teams.'
        using errcode = '42501';
    end if;
    if v_team.status is distinct from 'available' then
      raise exception 'This team is not available.';
    end if;
  end if;

  update public.cases
  set assigned_team_id = p_team_id, status = 'assigned'
  where id = p_case_id;

  if p_team_id <> v_uid then
    update public.teams set status = 'deployed' where id = p_team_id;
  end if;
end;
$$;

revoke all on function public.assign_case_team(uuid, uuid) from public, anon;
grant execute on function public.assign_case_team(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Item 33: an hourly limit per person on the AI functions.
-- ---------------------------------------------------------------------------
create table if not exists public.ai_usage (
  user_id uuid not null,
  function_name text not null,
  window_start timestamptz not null,
  calls integer not null default 0,
  primary key (user_id, function_name, window_start)
);
alter table public.ai_usage enable row level security;
revoke all on public.ai_usage from anon, authenticated;

create or replace function public.consume_ai_quota(p_function text)
returns boolean language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_limit integer := case p_function
    when 'extract-sos-info' then 30
    when 'estimate_flood_depth' then 30
    when 'ask_procedures' then 60
    when 'dispatch_match' then 120
    else null end;
  v_calls integer;
begin
  if v_uid is null or v_limit is null then
    return false;
  end if;

  insert into public.ai_usage as u (user_id, function_name, window_start, calls)
  values (v_uid, p_function, date_trunc('hour', now()), 1)
  on conflict (user_id, function_name, window_start)
  do update set calls = u.calls + 1
  returning u.calls into v_calls;

  return v_calls <= v_limit;
end;
$$;

revoke all on function public.consume_ai_quota(text) from public, anon;
grant execute on function public.consume_ai_quota(text) to authenticated;

-- ---------------------------------------------------------------------------
-- Item 34: proof of delivery accepts small photos and signatures only.
-- ---------------------------------------------------------------------------
update storage.buckets
set file_size_limit = 5242880,
    allowed_mime_types = array['image/jpeg', 'image/png']
where id = 'proof-of-delivery';

commit;
