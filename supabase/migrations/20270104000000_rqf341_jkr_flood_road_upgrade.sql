-- RQF-341: JKR-style flooded road management (story file 004_jkr_flood_road_upgrade.sql).
-- Run once in the Supabase SQL Editor. Safe to run again.
-- It only adds columns, one table and functions. No row or column is deleted.

-- 1. Flood columns -------------------------------------------------------

alter table public.blocked_roads
  add column if not exists flood_type text,
  add column if not exists passability text,
  add column if not exists water_trend text,
  add column if not exists depth_tier text,
  add column if not exists water_depth_cm integer,
  add column if not exists road_category text,
  add column if not exists route_number text,
  add column if not exists section_km text,
  add column if not exists district text,
  add column if not exists flooded_length_m integer,
  add column if not exists detour_note text,
  add column if not exists lifecycle_stage text,
  add column if not exists source_type text,
  add column if not exists external_ref text,
  add column if not exists still_flooded_votes integer not null default 0,
  add column if not exists water_receded_votes integer not null default 0,
  add column if not exists needs_recheck boolean not null default false,
  add column if not exists flood_updated_at timestamptz,
  add column if not exists flooded_at timestamptz,
  add column if not exists receded_at timestamptz,
  add column if not exists reopened_at timestamptz;

-- Roads that already exist. updated_at must not change, or the shift
-- briefing would list every old road as new.
alter table public.blocked_roads disable trigger blocked_roads_set_updated_at;
update public.blocked_roads
   set lifecycle_stage = coalesce(lifecycle_stage, 'active_flood'),
       source_type = coalesce(source_type, case when status = 'verified'
         then 'responder_verified' else 'resident_pending' end),
       flood_updated_at = coalesce(flood_updated_at, verified_at, created_at),
       flooded_at = coalesce(flooded_at, created_at)
 where lifecycle_stage is null or source_type is null
    or flood_updated_at is null or flooded_at is null;
alter table public.blocked_roads enable trigger blocked_roads_set_updated_at;

alter table public.blocked_roads
  alter column lifecycle_stage set default 'active_flood',
  alter column lifecycle_stage set not null,
  alter column source_type set default 'resident_pending',
  alter column source_type set not null,
  alter column flood_updated_at set default now(),
  alter column flood_updated_at set not null,
  alter column flooded_at set default now(),
  alter column flooded_at set not null,
  -- An official JKR closure has no reporter, so no person is linked to it.
  alter column reporter_id drop not null;

alter table public.blocked_roads
  drop constraint if exists blocked_roads_flood_type_check,
  drop constraint if exists blocked_roads_passability_check,
  drop constraint if exists blocked_roads_water_trend_check,
  drop constraint if exists blocked_roads_depth_tier_check,
  drop constraint if exists blocked_roads_road_category_check,
  drop constraint if exists blocked_roads_lifecycle_stage_check,
  drop constraint if exists blocked_roads_source_type_check,
  drop constraint if exists blocked_roads_flood_numbers_check,
  drop constraint if exists blocked_roads_flood_text_check,
  drop constraint if exists blocked_roads_reporter_check;

alter table public.blocked_roads
  add constraint blocked_roads_flood_type_check check (flood_type in (
    'flash_flood', 'river_overflow', 'tidal_flood', 'standing_receding_water')),
  add constraint blocked_roads_passability_check check (passability in (
    'closed_all', 'closed_light', 'one_lane', 'passable')),
  add constraint blocked_roads_water_trend_check check (water_trend in (
    'rising', 'stable', 'receding')),
  add constraint blocked_roads_depth_tier_check check (depth_tier in (
    'ankle', 'knee', 'waist', 'above_waist')),
  add constraint blocked_roads_road_category_check check (road_category in ('FT', 'J')),
  add constraint blocked_roads_lifecycle_stage_check check (lifecycle_stage in (
    'active_flood', 'monitoring', 'receding', 'reopened')),
  add constraint blocked_roads_source_type_check check (source_type in (
    'official_jkr', 'responder_verified', 'resident_pending')),
  add constraint blocked_roads_flood_numbers_check check (
    coalesce(water_depth_cm, 0) between 0 and 1000
    and coalesce(flooded_length_m, 0) between 0 and 100000),
  add constraint blocked_roads_flood_text_check check (
    length(coalesce(route_number, '')) <= 20
    and length(coalesce(section_km, '')) <= 80
    and length(coalesce(district, '')) <= 80
    and length(coalesce(detour_note, '')) <= 500
    and length(coalesce(external_ref, '')) <= 100),
  add constraint blocked_roads_reporter_check check (
    reporter_id is not null or external_ref is not null);

-- One row per official closure, so importing twice never makes a duplicate.
create unique index if not exists blocked_roads_external_ref_key
  on public.blocked_roads (external_ref);

-- 2. Rules the app cannot skip -------------------------------------------

-- Trust badge, votes and times are set here, never by the phone.
create or replace function private.blocked_road_flood_rules()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  -- True for a direct write by the app, false inside the functions below.
  from_app boolean := current_user in ('authenticated', 'anon');
  changed boolean;
begin
  new.district := nullif(initcap(btrim(new.district)), '');
  new.route_number := nullif(upper(btrim(new.route_number)), '');
  new.section_km := nullif(btrim(new.section_km), '');
  new.detour_note := nullif(btrim(new.detour_note), '');

  if tg_op = 'INSERT' then
    if from_app then
      new.external_ref := null;
      new.still_flooded_votes := 0;
      new.water_receded_votes := 0;
      new.needs_recheck := false;
      new.flooded_at := clock_timestamp();
      new.source_type := case when new.status = 'verified'
        then 'responder_verified' else 'resident_pending' end;
      if not private.active_responder() then
        new.lifecycle_stage := 'active_flood';
        new.detour_note := null;
      end if;
    end if;
    if new.passability = 'passable' and new.lifecycle_stage = 'active_flood' then
      new.lifecycle_stage := 'receding';
    end if;
    new.flood_updated_at := clock_timestamp();
    new.receded_at := case when new.lifecycle_stage in ('receding', 'reopened')
      then clock_timestamp() end;
    new.reopened_at := case when new.lifecycle_stage = 'reopened'
      then clock_timestamp() end;
    return new;
  end if;

  if from_app then
    new.external_ref := old.external_ref;
    new.still_flooded_votes := old.still_flooded_votes;
    new.water_receded_votes := old.water_receded_votes;
    new.needs_recheck := old.needs_recheck;
    new.flooded_at := old.flooded_at;
    new.source_type := old.source_type;
  end if;
  new.receded_at := old.receded_at;
  new.reopened_at := old.reopened_at;

  if new.passability = 'passable' and new.lifecycle_stage = 'active_flood' then
    new.lifecycle_stage := 'receding';
  end if;

  changed :=
    (new.flood_type, new.passability, new.water_trend, new.depth_tier,
     new.water_depth_cm, new.road_category, new.route_number, new.section_km,
     new.district, new.flooded_length_m, new.detour_note, new.lifecycle_stage,
     new.status, new.source_type, new.flood_updated_at)
    is distinct from
    (old.flood_type, old.passability, old.water_trend, old.depth_tier,
     old.water_depth_cm, old.road_category, old.route_number, old.section_km,
     old.district, old.flooded_length_m, old.detour_note, old.lifecycle_stage,
     old.status, old.source_type, old.flood_updated_at);
  if not changed then
    return new;
  end if;

  -- A new road update: residents can vote again and the re-check is done.
  new.flood_updated_at := clock_timestamp();
  new.still_flooded_votes := 0;
  new.water_receded_votes := 0;
  new.needs_recheck := false;

  -- A responder who changes an official closure makes it responder data
  -- until the next import.
  if from_app or new.source_type <> 'official_jkr' then
    new.source_type := case when new.status = 'verified'
      then 'responder_verified' else 'resident_pending' end;
  end if;

  if new.lifecycle_stage is distinct from old.lifecycle_stage then
    if new.lifecycle_stage in ('active_flood', 'monitoring') then
      new.receded_at := null;
      new.reopened_at := null;
    elsif new.lifecycle_stage = 'receding' then
      new.receded_at := case when old.lifecycle_stage = 'reopened'
        then clock_timestamp() else coalesce(old.receded_at, clock_timestamp()) end;
      new.reopened_at := null;
    else
      new.receded_at := coalesce(old.receded_at, clock_timestamp());
      new.reopened_at := clock_timestamp();
    end if;
    -- The road flooded again: start a new flood for the average duration.
    if old.lifecycle_stage = 'reopened'
       and new.flooded_at is not distinct from old.flooded_at then
      new.flooded_at := clock_timestamp();
    end if;
  end if;
  return new;
end;
$$;

revoke all on function private.blocked_road_flood_rules() from public;

drop trigger if exists blocked_roads_flood_rules on public.blocked_roads;
create trigger blocked_roads_flood_rules
  before insert or update on public.blocked_roads
  for each row execute function private.blocked_road_flood_rules();

-- 3. Resident votes ------------------------------------------------------

create table if not exists public.road_condition_votes (
  road_id uuid not null references public.blocked_roads (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  -- blocked_roads.flood_updated_at at the time of the vote.
  road_version timestamptz not null,
  vote text not null check (vote in ('still_flooded', 'water_receded')),
  created_at timestamptz not null default now(),
  primary key (road_id, user_id, road_version)
);

alter table public.road_condition_votes enable row level security;
revoke all on public.road_condition_votes from anon, authenticated;
grant select on public.road_condition_votes to authenticated;

drop policy if exists road_condition_votes_select_own on public.road_condition_votes;
create policy road_condition_votes_select_own on public.road_condition_votes
  for select to authenticated using (user_id = (select auth.uid()));

-- One vote per resident for each road update. Three votes that disagree with
-- the road status ask the responders to check the road again.
create or replace function public.vote_flooded_road(
  p_road_id uuid,
  p_vote text,
  p_seen_at timestamptz default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  threshold constant integer := 3;
  road public.blocked_roads%rowtype;
begin
  if auth.uid() is null or not private.is_resident() then
    raise exception 'Only signed-in residents can confirm a road.' using errcode = '42501';
  end if;
  if p_vote is null or p_vote not in ('still_flooded', 'water_receded') then
    raise exception 'Unknown vote.' using errcode = '22023';
  end if;

  select * into road from public.blocked_roads
   where id = p_road_id and hazard_type is null and status in ('pending', 'verified')
     for update;
  if not found then
    raise exception 'Road report not found.' using errcode = 'P0002';
  end if;
  -- The phone may round the time to milliseconds.
  if road.flood_updated_at > p_seen_at + interval '1 millisecond' then
    raise exception 'This road was updated after you saw it.' using errcode = 'RD001';
  end if;

  insert into public.road_condition_votes (road_id, user_id, road_version, vote)
  values (road.id, auth.uid(), road.flood_updated_at, p_vote)
  on conflict do nothing;
  if not found then
    raise exception 'You already voted on this road update.' using errcode = 'RD002';
  end if;

  if p_vote = 'still_flooded' then
    road.still_flooded_votes := road.still_flooded_votes + 1;
  else
    road.water_receded_votes := road.water_receded_votes + 1;
  end if;
  road.needs_recheck := road.needs_recheck or case
    when road.passability = 'passable' or road.lifecycle_stage = 'reopened'
      then road.still_flooded_votes >= threshold
    else road.water_receded_votes >= threshold
  end;

  update public.blocked_roads
     set still_flooded_votes = road.still_flooded_votes,
         water_receded_votes = road.water_receded_votes,
         needs_recheck = road.needs_recheck
   where id = road.id;

  return jsonb_build_object(
    'still_flooded_votes', road.still_flooded_votes,
    'water_receded_votes', road.water_receded_votes,
    'needs_recheck', road.needs_recheck);
end;
$$;

revoke all on function public.vote_flooded_road(uuid, text, timestamptz) from public, anon;
grant execute on function public.vote_flooded_road(uuid, text, timestamptz) to authenticated;

-- 4. Duplicate check within 200 m ----------------------------------------

-- Includes reports that still wait for verification. For those, only a
-- match is returned: not the name or note another resident typed.
create or replace function public.find_flooded_roads_near(
  p_latitude double precision,
  p_longitude double precision,
  p_radius_m integer default 200
) returns table (
  id uuid,
  road_name text,
  status text,
  passability text,
  depth_tier text,
  water_trend text,
  lifecycle_stage text,
  source_type text,
  latitude double precision,
  longitude double precision,
  flood_updated_at timestamptz,
  distance_m double precision
)
language sql
stable
security definer
set search_path = ''
as $$
  select r.id,
    case when r.status = 'verified' or r.reporter_id = auth.uid() then r.road_name end,
    r.status, r.passability, r.depth_tier, r.water_trend, r.lifecycle_stage,
    r.source_type, r.latitude, r.longitude, r.flood_updated_at, d.metres
  from public.blocked_roads r
  cross join lateral (
    select 2 * 6371000 * asin(least(1, sqrt(
      power(sin(radians(r.latitude - p_latitude) / 2), 2)
      + cos(radians(p_latitude)) * cos(radians(r.latitude))
        * power(sin(radians(r.longitude - p_longitude) / 2), 2)))) as metres
  ) d
  where (private.can_use_personal_sos() or private.active_responder())
    and r.hazard_type is null
    and r.status in ('pending', 'verified')
    and r.lifecycle_stage <> 'reopened'
    and r.latitude between p_latitude - 0.01 and p_latitude + 0.01
    and d.metres <= least(p_radius_m, 500)
  order by d.metres
  limit 5
$$;

revoke all on function public.find_flooded_roads_near(double precision, double precision, integer)
  from public, anon;
grant execute on function public.find_flooded_roads_near(double precision, double precision, integer)
  to authenticated;

-- 5. District figures for the Reports tab ---------------------------------

-- Verified and official flooded roads only. Hazard pins and roads blocked
-- only by a tree or landslide are not flooded roads.
create or replace function public.get_flooded_road_stats()
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with roads as (
    select r.*,
      r.lifecycle_stage = 'reopened' as reopened,
      coalesce(r.depth_tier, case r.water_level
        when 'Knee Deep' then 'knee'
        when 'Waist Deep' then 'waist'
        when 'High (Impassable)' then 'above_waist' end) as depth
    from public.blocked_roads r
    where r.status = 'verified'
      and r.hazard_type is null
      and (r.passability is not null or coalesce(r.water_level, 'None') <> 'None')
  ),
  groups as (
    select g.kind, g.label,
      count(*) filter (where not r.reopened) as active,
      count(*) filter (where r.reopened) as reopened
    from roads r
    cross join lateral (values
      ('by_district', coalesce(r.district, 'unknown')),
      ('by_category', coalesce(r.road_category, 'unknown')),
      ('by_depth', coalesce(r.depth, 'unknown')),
      ('by_trend', coalesce(r.water_trend, 'unknown'))
    ) as g(kind, label)
    group by g.kind, g.label
  )
  select jsonb_build_object(
    'active', (select count(*) from roads where not reopened),
    'reopened', (select count(*) from roads where reopened),
    'flooded_to_receded_minutes', (select round(avg(
      extract(epoch from receded_at - flooded_at) / 60)) from roads
      where receded_at >= flooded_at),
    'receded_to_reopened_minutes', (select round(avg(
      extract(epoch from reopened_at - receded_at) / 60)) from roads
      where reopened_at >= receded_at),
    'flooded_to_reopened_minutes', (select round(avg(
      extract(epoch from reopened_at - flooded_at) / 60)) from roads
      where reopened_at >= flooded_at)
  ) || coalesce((
    select jsonb_object_agg(kind, items) from (
      select kind, jsonb_agg(jsonb_build_object(
        'label', label, 'active', active, 'reopened', reopened)
        order by active desc, reopened desc, label) as items
      from groups group by kind) k), '{}'::jsonb)
  where private.active_responder()
$$;

revoke all on function public.get_flooded_road_stats() from public, anon;
grant execute on function public.get_flooded_road_stats() to authenticated;

-- 6. Official JKR import ---------------------------------------------------

-- Called by the import-jkr-flood-feed Edge Function with the login of the
-- admin. The Edge Function checks and cleans the rows first.
create or replace function public.import_jkr_flood_roads(p_rows jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  item jsonb;
  old_road public.blocked_roads%rowtype;
  v public.blocked_roads%rowtype;
  inserted integer := 0;
  updated integer := 0;
  unchanged integer := 0;
begin
  if not private.active_admin() then
    raise exception 'Only an active admin can import official closures.' using errcode = '42501';
  end if;
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) > 500 then
    raise exception 'Expected a list of at most 500 closures.' using errcode = '22023';
  end if;

  for item in select * from jsonb_array_elements(p_rows) loop
    if item ->> 'incident_type' is distinct from 'flood' then
      raise exception 'Only flood closures can be imported.' using errcode = '22023';
    end if;
    if coalesce(btrim(item ->> 'external_ref'), '') = ''
       or coalesce(btrim(item ->> 'road_name'), '') = ''
       or item ->> 'passability' is null then
      raise exception 'A closure has no reference, road name or passability.'
        using errcode = '22023';
    end if;

    v := null;
    v.external_ref := btrim(item ->> 'external_ref');
    v.road_name := btrim(item ->> 'road_name');
    v.latitude := (item ->> 'latitude')::double precision;
    v.longitude := (item ->> 'longitude')::double precision;
    v.flood_type := item ->> 'flood_type';
    v.passability := item ->> 'passability';
    v.water_trend := item ->> 'water_trend';
    v.depth_tier := item ->> 'depth_tier';
    v.water_depth_cm := (item ->> 'water_depth_cm')::integer;
    v.road_category := item ->> 'road_category';
    v.route_number := nullif(upper(btrim(item ->> 'route_number')), '');
    v.section_km := nullif(btrim(item ->> 'section_km'), '');
    v.district := nullif(initcap(btrim(item ->> 'district')), '');
    v.flooded_length_m := (item ->> 'flooded_length_m')::integer;
    v.detour_note := nullif(btrim(item ->> 'detour_note'), '');
    v.lifecycle_stage := coalesce(item ->> 'lifecycle_stage', 'active_flood');
    if v.passability = 'passable' and v.lifecycle_stage = 'active_flood' then
      v.lifecycle_stage := 'receding';
    end if;

    select * into old_road from public.blocked_roads
     where external_ref = v.external_ref for update;

    if not found then
      insert into public.blocked_roads (
        reporter_id, external_ref, source_type, status, verified_at, road_name,
        note, latitude, longitude, flood_type, passability, water_trend,
        depth_tier, water_depth_cm, road_category, route_number, section_km,
        district, flooded_length_m, detour_note, lifecycle_stage, flooded_at
      ) values (
        null, v.external_ref, 'official_jkr', 'verified', now(), v.road_name,
        '', v.latitude, v.longitude, v.flood_type, v.passability, v.water_trend,
        v.depth_tier, v.water_depth_cm, v.road_category, v.route_number, v.section_km,
        v.district, v.flooded_length_m, v.detour_note, v.lifecycle_stage,
        least(coalesce((item ->> 'started_at')::timestamptz, now()), now())
      );
      inserted := inserted + 1;
    elsif (
        old_road.source_type = 'official_jkr'
        and (old_road.road_name, old_road.latitude, old_road.longitude,
             old_road.flood_type, old_road.passability, old_road.water_trend,
             old_road.depth_tier, old_road.water_depth_cm, old_road.road_category,
             old_road.route_number, old_road.section_km, old_road.district,
             old_road.flooded_length_m, old_road.detour_note, old_road.lifecycle_stage)
          is not distinct from
            (v.road_name, v.latitude, v.longitude,
             v.flood_type, v.passability, v.water_trend,
             v.depth_tier, v.water_depth_cm, v.road_category,
             v.route_number, v.section_km, v.district,
             v.flooded_length_m, v.detour_note, v.lifecycle_stage)
      ) or (
        -- A responder checked the road after this feed row was written.
        old_road.source_type <> 'official_jkr'
        and coalesce((item ->> 'updated_at')::timestamptz, 'infinity')
          <= old_road.flood_updated_at
      ) then
      unchanged := unchanged + 1;
    else
      update public.blocked_roads set
        source_type = 'official_jkr', status = 'verified',
        road_name = v.road_name, latitude = v.latitude, longitude = v.longitude,
        flood_type = v.flood_type, passability = v.passability,
        water_trend = v.water_trend, depth_tier = v.depth_tier,
        water_depth_cm = v.water_depth_cm, road_category = v.road_category,
        route_number = v.route_number, section_km = v.section_km,
        district = v.district, flooded_length_m = v.flooded_length_m,
        detour_note = v.detour_note, lifecycle_stage = v.lifecycle_stage
       where id = old_road.id;
      updated := updated + 1;
    end if;
  end loop;

  return jsonb_build_object(
    'inserted', inserted, 'updated', updated, 'unchanged', unchanged);
end;
$$;

revoke all on function public.import_jkr_flood_roads(jsonb) from public, anon;
grant execute on function public.import_jkr_flood_roads(jsonb) to authenticated;
