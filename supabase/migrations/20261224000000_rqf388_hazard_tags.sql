-- RQF-388: hazard tags on blocked_roads (electrical, swift-water, structural).
-- Run once in the Supabase SQL Editor. Safe to run again.

-- 1. Columns (already on the hosted database; this makes new setups match).
alter table public.blocked_roads
  add column if not exists hazard_type text,
  add column if not exists severity text not null default 'medium',
  add column if not exists infrastructure_tag text;

-- 2. Only the values the app uses are allowed.
alter table public.blocked_roads
  drop constraint if exists blocked_roads_hazard_type_check,
  drop constraint if exists blocked_roads_severity_check,
  drop constraint if exists blocked_roads_infrastructure_tag_check;

alter table public.blocked_roads
  add constraint blocked_roads_hazard_type_check
    check (hazard_type is null or hazard_type in (
      'fallen_power_line', 'live_wire', 'strong_current',
      'collapsed_structure', 'culvert_damage')),
  add constraint blocked_roads_severity_check
    check (severity in ('critical', 'high', 'medium', 'low')),
  add constraint blocked_roads_infrastructure_tag_check
    check (infrastructure_tag is null or infrastructure_tag in (
      'power_grid', 'drainage_culvert', 'bridge',
      'building_structure', 'waterway', 'road_surface'));

-- 3. Remove the open policies. They let anyone, even without signing in,
--    read every row (with the reporter id) and let any signed-in user add or
--    change a verified hazard pin.
drop policy if exists "Allow authenticated insert blocked_roads" on public.blocked_roads;
drop policy if exists "Allow insert blocked_roads" on public.blocked_roads;
drop policy if exists "Allow read blocked_roads" on public.blocked_roads;
drop policy if exists "Allow authenticated update blocked_roads" on public.blocked_roads;
drop policy if exists "Allow update blocked_roads" on public.blocked_roads;

-- 4. Only an approved, active responder can place or update a hazard pin.
drop policy if exists blocked_roads_insert_responder on public.blocked_roads;
create policy blocked_roads_insert_responder
  on public.blocked_roads
  for insert
  to authenticated
  with check (
    (select private.active_responder())
    and reporter_id = (select auth.uid())
  );

drop policy if exists blocked_roads_update_responder on public.blocked_roads;
create policy blocked_roads_update_responder
  on public.blocked_roads
  for update
  to authenticated
  using ((select private.active_responder()))
  with check ((select private.active_responder()));

-- The tactical map and live alerts feed already listen to this table
-- (it is in the supabase_realtime publication).
