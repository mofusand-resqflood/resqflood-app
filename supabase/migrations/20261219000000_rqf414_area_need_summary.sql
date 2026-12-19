-- RQF-414: privacy view for the Shelter Manager "Needs" tab.
--
-- One row per open shelter (an "area"). It returns only counts, totals and
-- labels. It never returns a name, phone number, household code or any other
-- personal field. The app reads this view and nothing else for the Needs tab.
--
-- Why a new name: on the hosted project, public.area_needs is an older TABLE
-- (need_type, description, urgency...). This migration does not touch it.
--
-- Rules (change them here if the team wants different ones):
--   severity    = evacuees / capacity: >= 90% critical, >= 70% high,
--                 >= 40% moderate, otherwise low.
--   water level = highest depth in an SOS request within 5 km in the last
--                 48 hours (metres). Empty when there is no reading.
--   road access = verified blocked roads within 3 km:
--                 0 clear, 1-2 limited, 3 or more blocked.
--   supply      = current stock + open pledges (pledged / in_transit)
--                 going to this shelter, for each category.
--   stock match = average share of each need that current stock alone covers.

create or replace view public.area_need_summary
with (security_barrier = true)
as
with base as (
  select
    s.id as shelter_id,
    s.name as destination_pps,
    coalesce(nullif(trim(s.address), ''), s.name) as target_area,
    s.zone,
    s.latitude,
    s.longitude,
    s.capacity,
    coalesce(s.occupied, s.current_occupancy, 0) as evacuees
  from public.shelters s
  where s.status is distinct from 'closed'
),
hh as (
  select
    h.shelter_id,
    count(*)::int as household_count,
    (coalesce(sum(h.food_needed), 0) + coalesce(sum(h.water_needed), 0))::numeric as need_food_water,
    coalesce(sum(h.medical_needed), 0)::numeric as need_medical
  from public.households h
  group by h.shelter_id
),
water as (
  select b.shelter_id, max(r.water_depth_max_m)::numeric as water_level_m
  from base b
  join public.requests r
    on r.water_depth_max_m is not null
   and r.created_at > now() - interval '48 hours'
   and 6371 * 2 * asin(sqrt(
         power(sin(radians(r.latitude - b.latitude) / 2), 2)
         + cos(radians(b.latitude)) * cos(radians(r.latitude))
           * power(sin(radians(r.longitude - b.longitude) / 2), 2)
       )) <= 5
  group by b.shelter_id
),
roads as (
  select b.shelter_id, count(*)::int as blocked_road_count
  from base b
  join public.blocked_roads br
    on br.status = 'verified'
   and 6371 * 2 * asin(sqrt(
         power(sin(radians(br.latitude - b.latitude) / 2), 2)
         + cos(radians(b.latitude)) * cos(radians(br.latitude))
           * power(sin(radians(br.longitude - b.longitude) / 2), 2)
       )) <= 3
  group by b.shelter_id
),
stock as (
  select
    st.shelter_id,
    coalesce(sum(st.quantity) filter (where st.category = 'Food and Water'), 0) as stock_food_water,
    coalesce(sum(st.quantity) filter (where st.category = 'Medical'), 0) as stock_medical,
    coalesce(sum(st.quantity) filter (where st.category = 'Shelter'), 0) as stock_bedding
  from public.stock_items st
  group by st.shelter_id
),
incoming as (
  select
    b.shelter_id,
    coalesce(sum(p.quantity) filter (where p.category = 'Food & Water'), 0) as in_food_water,
    coalesce(sum(p.quantity) filter (where p.category = 'Medical'), 0) as in_medical,
    coalesce(sum(p.quantity) filter (where p.category = 'Bedding & Shelter'), 0) as in_bedding
  from base b
  join public.aid_pledges p
    on p.destination_pps = b.destination_pps
   and p.status in ('pledged', 'in_transit')
  group by b.shelter_id
),
calc as (
  select
    b.shelter_id,
    b.destination_pps,
    b.target_area,
    b.zone,
    b.capacity,
    b.evacuees,
    coalesce(hh.household_count, 0) as household_count,
    w.water_level_m,
    coalesce(r.blocked_road_count, 0) as blocked_road_count,
    coalesce(hh.need_food_water, 0) as need_food_water,
    coalesce(hh.need_medical, 0) as need_medical,
    b.evacuees::numeric as need_bedding,
    coalesce(s.stock_food_water, 0) as stock_food_water,
    coalesce(s.stock_medical, 0) as stock_medical,
    coalesce(s.stock_bedding, 0) as stock_bedding,
    coalesce(s.stock_food_water, 0) + coalesce(i.in_food_water, 0) as supplied_food_water,
    coalesce(s.stock_medical, 0) + coalesce(i.in_medical, 0) as supplied_medical,
    coalesce(s.stock_bedding, 0) + coalesce(i.in_bedding, 0) as supplied_bedding
  from base b
  left join hh on hh.shelter_id = b.shelter_id
  left join water w on w.shelter_id = b.shelter_id
  left join roads r on r.shelter_id = b.shelter_id
  left join stock s on s.shelter_id = b.shelter_id
  left join incoming i on i.shelter_id = b.shelter_id
)
select
  c.shelter_id,
  c.destination_pps,
  c.target_area,
  c.zone,
  case
    when c.capacity is null or c.capacity <= 0 then 'unknown'
    when c.evacuees::numeric / c.capacity >= 0.9 then 'critical'
    when c.evacuees::numeric / c.capacity >= 0.7 then 'high'
    when c.evacuees::numeric / c.capacity >= 0.4 then 'moderate'
    else 'low'
  end as severity,
  c.evacuees::int as evacuee_count,
  c.household_count,
  c.water_level_m,
  case
    when c.blocked_road_count >= 3 then 'blocked'
    when c.blocked_road_count >= 1 then 'limited'
    else 'clear'
  end as road_access,
  c.blocked_road_count,
  c.need_food_water,
  c.supplied_food_water,
  c.need_medical,
  c.supplied_medical,
  c.need_bedding,
  c.supplied_bedding,
  (
    select round(100 * avg(least(1, x.stock / x.need)))::int
    from (values
      (c.need_food_water, c.stock_food_water),
      (c.need_medical, c.stock_medical),
      (c.need_bedding, c.stock_bedding)
    ) as x(need, stock)
    where x.need > 0
  ) as stock_match_pct
from calc c
where private.is_approved_shelter_manager();

revoke all on public.area_need_summary from public, anon, authenticated;
grant select on public.area_need_summary to authenticated, service_role;
