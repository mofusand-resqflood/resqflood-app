-- ResQFlood High items 9, 11, 12, 17, 18, 20, 21 and 24.
-- Run after 20270105000000_critical_rescue_fixes.sql. Safe to run again.

begin;

-- ---------------------------------------------------------------------------
-- Item 11: priority, water depth and station are saved as real fields.
-- ---------------------------------------------------------------------------
create or replace function private.fill_request_triage()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_depth text;
begin
  v_depth := substring(lower(new.description)
    from 'estimated water depth: (ankle|knee|waist|chest|roof)');

  if v_depth is not null and new.water_depth_category is null then
    new.water_depth_category := v_depth;
    new.water_depth_min_m := case v_depth
      when 'ankle' then 0 when 'knee' then 0.3 when 'waist' then 0.7
      when 'chest' then 1.1 else 1.5 end;
    new.water_depth_max_m := case v_depth
      when 'ankle' then 0.15 when 'knee' then 0.5 when 'waist' then 1.0
      when 'chest' then 1.3 else 2.5 end;
  end if;

  if new.priority is null then
    new.priority := case
      when new.description like '%Medical emergency: Yes%'
        or new.help_type in ('Trapped', 'Medical emergency')
        or v_depth in ('chest', 'roof') then 'critical'
      when v_depth = 'waist'
        or new.people_count >= 5
        or cardinality(new.victim_categories) > 0 then 'high'
      else 'normal' end;
  end if;

  if new.station_id is null and new.latitude is not null
     and new.longitude is not null then
    select s.id into new.station_id
    from public.stations s
    where s.status = 'active' and s.latitude is not null
      and s.longitude is not null
    order by power(s.latitude - new.latitude, 2)
           + power((s.longitude - new.longitude)
                   * cos(radians(new.latitude)), 2)
    limit 1;
  end if;

  return new;
end;
$$;

drop trigger if exists requests_fill_triage on public.requests;
create trigger requests_fill_triage
  before insert on public.requests
  for each row execute function private.fill_request_triage();

-- ---------------------------------------------------------------------------
-- Item 12: the team is free again when the rescue ends.
-- ---------------------------------------------------------------------------
create or replace function private.release_team()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if old.assigned_team_id is not null
     and new.status in ('rescued', 'closed', 'cancelled')
     and old.status not in ('rescued', 'closed', 'cancelled') then
    update public.teams t set status = 'available'
    where t.id = old.assigned_team_id
      and t.status = 'deployed'
      and not exists (
        select 1 from public.requests r
        where r.assigned_team_id = t.id
          and r.id <> new.id
          and r.status in ('assigned', 'on_the_way', 'on_scene', 'transporting'));
  end if;
  return new;
end;
$$;

drop trigger if exists requests_release_team on public.requests;
create trigger requests_release_team
  after update of status on public.requests
  for each row execute function private.release_team();

-- ---------------------------------------------------------------------------
-- Item 20: field responders count as active responders.
-- ---------------------------------------------------------------------------
create or replace function public.my_account_status()
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object(
    'id', p.id,
    'role', p.role,
    'phone', p.phone,
    'is_active', case
      when p.role in ('first_responder', 'field_responder', 'dispatcher', 'team_lead')
        then private.active_responder()
      when p.role = 'shelter_manager'
        then p.is_active is true and coalesce(m.is_active, true)
      else p.is_active is true end,
    'approval_status', case
      when p.role = 'shelter_manager' then case
        when private.is_approved_shelter_manager() then 'approved'
        when m.approval_status = 'rejected' then 'rejected'
        else 'pending' end
      else coalesce(p.approval_status, 'pending') end,
    'organisation', m.organisation,
    'organisation_id', m.organisation_id,
    'shelter_id', m.shelter_id,
    'authorised_zones', coalesce(m.authorised_zones, '{}'::text[]),
    'rejection_reason', m.rejection_reason,
    'personal_sos_allowed', private.can_use_personal_sos()
  )
  from public.profiles as p
  left join public.shelter_managers as m on m.id = p.id
  where p.id = auth.uid();
$$;

-- ---------------------------------------------------------------------------
-- Item 9: a person who applied as Shelter Manager can go back to Resident.
-- ---------------------------------------------------------------------------
create or replace function public.cancel_manager_application()
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Sign in first' using errcode = '42501';
  end if;
  if private.is_approved_shelter_manager()
     or not exists (select 1 from public.profiles
                    where id = v_uid and role = 'shelter_manager') then
    raise exception 'There is no waiting application to cancel'
      using errcode = '42501';
  end if;

  delete from public.shelter_managers where id = v_uid;
  update public.profiles set role = 'resident' where id = v_uid;
end;
$$;

revoke all on function public.cancel_manager_application() from public, anon;
grant execute on function public.cancel_manager_application() to authenticated;

-- ---------------------------------------------------------------------------
-- Item 17: long household IDs, and a record of who looked one up.
-- ---------------------------------------------------------------------------
create table if not exists public.household_lookup_log (
  id bigint generated always as identity primary key,
  manager_id uuid not null,
  household_code text not null,
  looked_up_at timestamptz not null default now()
);
alter table public.household_lookup_log enable row level security;
revoke all on public.household_lookup_log from anon, authenticated;

create or replace function private.random_household_code()
returns text language sql volatile set search_path = ''
as $$
  select 'HH-' || (10000000 + floor(random() * 90000000))::bigint::text;
$$;

create or replace function public.get_my_household_pass()
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_profile record;
  v_code text;
  v_people_count integer;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;

  select p.full_name, p.role, p.adults, p.elderly, p.children, p.disabled
    into v_profile
  from public.profiles p where p.id = v_user_id;

  if not found or v_profile.role <> 'resident' then
    raise exception 'Only resident accounts have a household pass';
  end if;

  select hc.code into v_code
  from public.household_codes hc where hc.resident_id = v_user_id;

  for v_attempt in 1..20 loop
    exit when v_code is not null;
    insert into public.household_codes (resident_id, code)
    values (v_user_id, private.random_household_code())
    on conflict do nothing;
    select hc.code into v_code
    from public.household_codes hc where hc.resident_id = v_user_id;
  end loop;

  if v_code is null then
    raise exception 'A household ID could not be created. Please try again';
  end if;

  v_people_count := v_profile.adults + v_profile.elderly + v_profile.children;
  if v_people_count = 0 then
    v_people_count := v_profile.disabled;
  end if;

  return jsonb_build_object(
    'household_code', v_code,
    'full_name', v_profile.full_name,
    'people_count', v_people_count
  );
end;
$$;

create or replace function public.lookup_household_by_code(p_code text)
returns jsonb language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_code text := upper(btrim(p_code));
  v_household record;
  v_infants integer;
  v_people_count integer;
begin
  if not private.is_approved_shelter_manager() then
    raise exception 'You are not authorised to manage this shelter';
  end if;

  if v_code is null or v_code !~ '^HH-[0-9]{4,8}$' then
    raise exception 'This is not a valid household ID';
  end if;

  select hc.resident_id, p.full_name, p.adults, p.elderly, p.children,
         p.infants, p.disabled, p.medical_notes, p.mobility_notes
    into v_household
  from public.household_codes hc
  join public.profiles p on p.id = hc.resident_id
  where hc.code = v_code and p.role = 'resident';

  if not found then
    raise exception 'No household was found for %', v_code;
  end if;

  insert into public.household_lookup_log (manager_id, household_code)
  values (auth.uid(), v_code);

  v_infants := least(v_household.infants, v_household.children);
  v_people_count :=
    v_household.adults + v_household.elderly + v_household.children;
  if v_people_count = 0 then
    v_people_count := v_household.disabled;
  end if;

  return jsonb_build_object(
    'household_code', v_code,
    'full_name', v_household.full_name,
    'people_count', v_people_count,
    'elderly', v_household.elderly,
    'adults', v_household.adults,
    'children', v_household.children - v_infants,
    'infants', v_infants,
    'disabled', v_household.disabled,
    'medical_notes', v_household.medical_notes,
    'mobility_notes', v_household.mobility_notes,
    'already_checked_in', exists (
      select 1 from public.checkins c
      where c.resident_id = v_household.resident_id
        and c.checked_out_at is null)
  );
end;
$$;

-- Replace the short, guessable IDs. Households that are checked in now keep
-- theirs until they leave.
update public.household_codes hc
set code = private.random_household_code()
where length(hc.code) < 11
  and not exists (select 1 from public.checkins c
                  where c.resident_id = hc.resident_id
                    and c.checked_out_at is null);

-- ---------------------------------------------------------------------------
-- Item 18: the old plain-text PIN column is not used by any login.
-- ---------------------------------------------------------------------------
alter table public.profiles drop column if exists pin;

-- ---------------------------------------------------------------------------
-- Item 21: only published, current announcements can be read.
-- ---------------------------------------------------------------------------
drop policy if exists "Allow read announcements" on public.announcements;

-- ---------------------------------------------------------------------------
-- Item 24: privacy consent and account deletion requests.
-- ---------------------------------------------------------------------------
alter table public.profiles
  add column if not exists privacy_accepted_at timestamptz;

create table if not exists public.account_deletion_requests (
  user_id uuid primary key,
  requested_at timestamptz not null default now()
);
alter table public.account_deletion_requests enable row level security;
revoke all on public.account_deletion_requests from anon, authenticated;

create or replace function public.accept_privacy_notice()
returns void language sql security definer set search_path = ''
as $$
  update public.profiles set privacy_accepted_at = now()
  where id = auth.uid();
$$;

create or replace function public.request_account_deletion()
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in first' using errcode = '42501';
  end if;
  insert into public.account_deletion_requests (user_id)
  values (auth.uid()) on conflict (user_id) do nothing;
end;
$$;

revoke all on function public.accept_privacy_notice() from public, anon;
revoke all on function public.request_account_deletion() from public, anon;
grant execute on function public.accept_privacy_notice() to authenticated;
grant execute on function public.request_account_deletion() to authenticated;

commit;
