-- RQF-431: check in and check out change the shelter occupancy and status.
-- Run once in the Supabase SQL Editor. Safe to run again.
--
-- The check-in or check-out row, the occupancy count and the status are saved
-- in ONE transaction, so all of them change or none of them do. The rules are
-- triggers, so every way of checking in (also older app versions) follows them.
--
--   status = full         when occupancy is 100% of capacity or more
--            nearly_full  when it is 85% or more
--            open         below 85%, or when capacity is 0 (no limit set)
--            closed       is never changed here. Only a person closes or opens
--                         a shelter.

-- 1. Status follows the occupancy.
CREATE OR REPLACE FUNCTION private.set_shelter_status()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF NEW.status <> 'closed' THEN
    NEW.status := CASE
      WHEN NEW.capacity <= 0 THEN 'open'
      WHEN NEW.current_occupancy >= NEW.capacity THEN 'full'
      WHEN NEW.current_occupancy::bigint * 100 >= NEW.capacity::bigint * 85
        THEN 'nearly_full'
      ELSE 'open'
    END;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS rqf431_set_status ON public.shelters;
CREATE TRIGGER rqf431_set_status
  BEFORE INSERT OR UPDATE OF current_occupancy, capacity, status
  ON public.shelters
  FOR EACH ROW EXECUTE FUNCTION private.set_shelter_status();

-- 2. Every check-in raises the occupancy and every check-out lowers it.
--    The UPDATE locks the shelter row, so two managers checking in at the same
--    moment can never go over the capacity.
CREATE OR REPLACE FUNCTION private.apply_checkin_occupancy()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_was_inside boolean := TG_OP <> 'INSERT' AND OLD.checked_out_at IS NULL;
  v_is_inside boolean := TG_OP <> 'DELETE' AND NEW.checked_out_at IS NULL;
  v_household_id uuid;
  v_shelter_id uuid;
  v_people integer;
BEGIN
  IF v_was_inside = v_is_inside THEN
    RETURN NULL;
  END IF;

  IF TG_OP = 'DELETE' THEN
    v_household_id := OLD.household_id;
    v_shelter_id := OLD.shelter_id;
  ELSE
    v_household_id := NEW.household_id;
    v_shelter_id := NEW.shelter_id;
  END IF;

  SELECT h.people_count INTO v_people
  FROM public.households h
  WHERE h.id = v_household_id;

  IF v_is_inside THEN
    UPDATE public.shelters s
    SET current_occupancy = s.current_occupancy + v_people
    WHERE s.id = v_shelter_id
      AND (s.capacity <= 0 OR s.current_occupancy + v_people <= s.capacity);

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Shelter capacity would be exceeded. Available places: %',
        (SELECT GREATEST(s.capacity - s.current_occupancy, 0)
         FROM public.shelters s WHERE s.id = v_shelter_id);
    END IF;
  ELSE
    UPDATE public.shelters s
    SET current_occupancy = GREATEST(s.current_occupancy - v_people, 0)
    WHERE s.id = v_shelter_id;
  END IF;

  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS rqf431_apply_occupancy ON public.checkins;
CREATE TRIGGER rqf431_apply_occupancy
  AFTER INSERT OR DELETE OR UPDATE OF checked_out_at
  ON public.checkins
  FOR EACH ROW EXECUTE FUNCTION private.apply_checkin_occupancy();

REVOKE ALL ON FUNCTION private.set_shelter_status() FROM PUBLIC;
REVOKE ALL ON FUNCTION private.apply_checkin_occupancy() FROM PUBLIC;

-- 3. Existing data: count households that were checked in before this file, and
--    give every shelter the right status. A higher saved count is kept.
UPDATE public.shelters s
SET current_occupancy = GREATEST(
  s.current_occupancy,
  (SELECT COALESCE(SUM(h.people_count), 0)::integer
   FROM public.checkins c
   JOIN public.households h ON h.id = c.household_id
   WHERE c.shelter_id = s.id
     AND c.checked_out_at IS NULL)
);

-- 4. Check in. confirm_household_checkin (RQF-430) checks the manager, the
--    household and the capacity. The trigger above changes the occupancy.
CREATE OR REPLACE FUNCTION public.check_in_household(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_result jsonb;
BEGIN
  v_result := public.confirm_household_checkin(p_code);

  RETURN (
    SELECT jsonb_build_object(
      'people_count', v_result -> 'people_count',
      'current_occupancy', s.current_occupancy,
      'capacity', s.capacity,
      'status', s.status
    )
    FROM public.shelter_managers sm
    JOIN public.shelters s ON s.id = sm.shelter_id
    WHERE sm.id = auth.uid()
  );
END;
$$;

-- 5. Check out. Only a household that is inside the manager's own shelter.
CREATE OR REPLACE FUNCTION public.check_out_household(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_code text := upper(btrim(p_code));
  v_shelter_id uuid;
  v_organisation_id uuid;
  v_resident_id uuid;
  v_household_id uuid;
BEGIN
  SELECT sm.shelter_id, sm.organisation_id
    INTO v_shelter_id, v_organisation_id
  FROM public.shelter_managers sm
  WHERE sm.id = auth.uid();

  IF NOT FOUND
     OR NOT private.manager_scope(v_organisation_id, v_shelter_id) THEN
    RAISE EXCEPTION 'You are not authorised to manage this shelter';
  END IF;

  IF v_code IS NULL OR v_code !~ '^HH-[0-9]{4,8}$' THEN
    RAISE EXCEPTION 'This is not a valid household ID';
  END IF;

  SELECT hc.resident_id INTO v_resident_id
  FROM public.household_codes hc
  WHERE hc.code = v_code;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'No household was found for %', v_code;
  END IF;

  -- Same lock order as check-in: the shelter first.
  PERFORM 1 FROM public.shelters s WHERE s.id = v_shelter_id FOR UPDATE;

  UPDATE public.checkins c
  SET checked_out_at = GREATEST(now(), c.checked_in_at)
  WHERE c.resident_id = v_resident_id
    AND c.shelter_id = v_shelter_id
    AND c.checked_out_at IS NULL
  RETURNING c.household_id INTO v_household_id;

  IF NOT FOUND THEN
    IF EXISTS (
      SELECT 1 FROM public.checkins c
      WHERE c.resident_id = v_resident_id AND c.checked_out_at IS NULL
    ) THEN
      RAISE EXCEPTION 'This household is checked in at another shelter';
    END IF;
    RAISE EXCEPTION 'This household is not checked in';
  END IF;

  RETURN (
    SELECT jsonb_build_object(
      'people_count', h.people_count,
      'current_occupancy', s.current_occupancy,
      'capacity', s.capacity,
      'status', s.status
    )
    FROM public.shelters s, public.households h
    WHERE s.id = v_shelter_id AND h.id = v_household_id
  );
END;
$$;

REVOKE ALL ON FUNCTION public.check_in_household(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.check_out_household(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.check_in_household(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.check_out_household(text) TO authenticated;

-- 6. Shelter Manager map: the RQF-414 view with one new last column,
--    shelter_status. Everything else in the view is the same.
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
    s.status,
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
    b.status,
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
  ) as stock_match_pct,
  c.status as shelter_status
from calc c
where private.is_approved_shelter_manager();

NOTIFY pgrst, 'reload schema';
