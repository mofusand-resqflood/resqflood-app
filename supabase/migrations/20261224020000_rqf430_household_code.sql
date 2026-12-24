-- RQF-430: scan a household QR code at shelter check-in.
--
-- The Resident QR pass now carries only an anonymous household ID such as
-- HH-8402. An approved Shelter Manager looks the household up by that ID and
-- sees the resident's name (to recognise them), the number of members, the age
-- groups and the medical alerts. The phone number and account ID are never
-- returned, and the name is never inside the QR.
--
-- Safe to run more than once. It only adds things. The RQF-321 functions and
-- table stay in place so that older app versions keep working.

-- 1. Infants (below age 2). They are part of `children`, so every existing
--    people count stays correct.
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS infants integer NOT NULL DEFAULT 0;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'profiles_infants_check'
      AND conrelid = 'public.profiles'::regclass
  ) THEN
    ALTER TABLE public.profiles
      ADD CONSTRAINT profiles_infants_check CHECK (infants >= 0);
  END IF;
END $$;

GRANT INSERT (infants), UPDATE (infants)
  ON TABLE public.profiles TO authenticated;

-- 2. One anonymous household ID for each resident account.
CREATE TABLE IF NOT EXISTS public.household_codes (
  resident_id uuid PRIMARY KEY
    REFERENCES public.profiles(id) ON DELETE CASCADE,
  code text NOT NULL UNIQUE
    CONSTRAINT household_codes_format CHECK (code ~ '^HH-[0-9]{4,8}$'),
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.household_codes ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.household_codes FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.household_codes TO authenticated;
GRANT ALL ON TABLE public.household_codes TO service_role;

-- A resident can read only their own row. Managers have no policy here, so
-- they cannot link a code to an account. They must use the lookup below.
DROP POLICY IF EXISTS household_codes_select_own ON public.household_codes;
CREATE POLICY household_codes_select_own
  ON public.household_codes
  FOR SELECT TO authenticated
  USING (resident_id = (SELECT auth.uid()));

-- 3. Resident: get my household ID. It is created on the first call and then
--    stays the same.
CREATE OR REPLACE FUNCTION public.get_my_household_pass()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_profile record;
  v_code text;
  v_digits integer;
  v_people_count integer;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT p.full_name, p.role, p.adults, p.elderly, p.children, p.disabled
    INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF NOT FOUND OR v_profile.role <> 'resident' THEN
    RAISE EXCEPTION 'Only resident accounts have a household pass';
  END IF;

  SELECT hc.code INTO v_code
  FROM public.household_codes hc
  WHERE hc.resident_id = v_user_id;

  -- Try random 4-digit IDs first. Use longer ones when those are taken.
  FOR v_attempt IN 1..60 LOOP
    EXIT WHEN v_code IS NOT NULL;

    v_digits := CASE
      WHEN v_attempt <= 20 THEN 4
      WHEN v_attempt <= 40 THEN 6
      ELSE 8
    END;

    INSERT INTO public.household_codes (resident_id, code)
    VALUES (
      v_user_id,
      'HH-' || (
        power(10, v_digits - 1)
        + floor(random() * 9 * power(10, v_digits - 1))
      )::bigint::text
    )
    ON CONFLICT DO NOTHING;

    SELECT hc.code INTO v_code
    FROM public.household_codes hc
    WHERE hc.resident_id = v_user_id;
  END LOOP;

  IF v_code IS NULL THEN
    RAISE EXCEPTION 'A household ID could not be created. Please try again';
  END IF;

  v_people_count := v_profile.adults + v_profile.elderly + v_profile.children;
  IF v_people_count = 0 THEN
    v_people_count := v_profile.disabled;
  END IF;

  -- The name is only for the resident's own screen. It is not in the QR.
  RETURN jsonb_build_object(
    'household_code', v_code,
    'full_name', v_profile.full_name,
    'people_count', v_people_count
  );
END;
$$;

-- 4. Manager: look up a household by its anonymous ID.
--    RLS lets a resident read only their own profile, so this function checks
--    the manager's scope and returns only the fields needed at check-in.
CREATE OR REPLACE FUNCTION public.lookup_household_by_code(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_code text := upper(btrim(p_code));
  v_household record;
  v_infants integer;
  v_people_count integer;
BEGIN
  IF NOT private.is_approved_shelter_manager() THEN
    RAISE EXCEPTION 'You are not authorised to manage this shelter';
  END IF;

  IF v_code IS NULL OR v_code !~ '^HH-[0-9]{4,8}$' THEN
    RAISE EXCEPTION 'This is not a valid household ID';
  END IF;

  SELECT hc.resident_id, p.full_name, p.adults, p.elderly, p.children, p.infants,
         p.disabled, p.medical_notes, p.mobility_notes
    INTO v_household
  FROM public.household_codes hc
  JOIN public.profiles p ON p.id = hc.resident_id
  WHERE hc.code = v_code
    AND p.role = 'resident';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'No household was found for %', v_code;
  END IF;

  v_infants := LEAST(v_household.infants, v_household.children);
  v_people_count :=
    v_household.adults + v_household.elderly + v_household.children;
  IF v_people_count = 0 THEN
    v_people_count := v_household.disabled;
  END IF;

  RETURN jsonb_build_object(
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
    'already_checked_in', EXISTS (
      SELECT 1
      FROM public.checkins c
      WHERE c.resident_id = v_household.resident_id
        AND c.checked_out_at IS NULL
    )
  );
END;
$$;

-- 5. Manager: confirm the check-in with the household ID.
--    Same rules as confirm_shelter_resident_checkin (RQF-321).
CREATE OR REPLACE FUNCTION public.confirm_household_checkin(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_code text := upper(btrim(p_code));
  v_manager record;
  v_resident record;
  v_resident_id uuid;
  v_people_count integer;
  v_household_id uuid;
  v_checkin_id uuid;
  v_shelter record;
  v_occupied integer;
  v_constraint_name text;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF v_code IS NULL OR v_code !~ '^HH-[0-9]{4,8}$' THEN
    RAISE EXCEPTION 'This is not a valid household ID';
  END IF;

  SELECT sm.organisation_id, sm.shelter_id
    INTO v_manager
  FROM public.shelter_managers sm
  WHERE sm.id = auth.uid()
    AND sm.approval_status = 'approved'
    AND sm.is_active IS TRUE;

  IF NOT FOUND OR NOT private.manager_scope(
    v_manager.organisation_id, v_manager.shelter_id
  ) THEN
    RAISE EXCEPTION 'You are not authorised to manage this shelter';
  END IF;

  -- Lock the assigned shelter to serialize capacity checks.
  SELECT s.id, s.capacity, s.status
    INTO v_shelter
  FROM public.shelters s
  WHERE s.id = v_manager.shelter_id
    AND s.organisation_id = v_manager.organisation_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Assigned shelter could not be found';
  END IF;

  IF v_shelter.status IN ('closed', 'full') THEN
    RAISE EXCEPTION 'This shelter is currently % and cannot accept check-ins', v_shelter.status;
  END IF;

  -- Lock the household row so two confirmations cannot race.
  SELECT hc.resident_id
    INTO v_resident_id
  FROM public.household_codes hc
  WHERE hc.code = v_code
  FOR UPDATE;

  IF v_resident_id IS NULL THEN
    RAISE EXCEPTION 'No household was found for %', v_code;
  END IF;

  SELECT p.role, p.adults, p.elderly, p.children, p.disabled
    INTO v_resident
  FROM public.profiles p
  WHERE p.id = v_resident_id;

  IF NOT FOUND OR v_resident.role <> 'resident' THEN
    RAISE EXCEPTION 'Household could not be verified';
  END IF;

  v_people_count :=
    COALESCE(v_resident.adults, 0) +
    COALESCE(v_resident.elderly, 0) +
    COALESCE(v_resident.children, 0);

  IF v_people_count = 0 THEN
    v_people_count := COALESCE(v_resident.disabled, 0);
  END IF;

  IF v_people_count < 1 OR v_people_count > 10000 THEN
    RAISE EXCEPTION 'Household details must be completed before check-in';
  END IF;

  -- Calculate live occupancy from active check-ins.
  SELECT COALESCE(SUM(h.people_count), 0)::integer
    INTO v_occupied
  FROM public.checkins c
  JOIN public.households h
    ON h.id = c.household_id
   AND h.organisation_id = c.organisation_id
   AND h.shelter_id = c.shelter_id
  WHERE c.shelter_id = v_manager.shelter_id
    AND c.organisation_id = v_manager.organisation_id
    AND c.checked_out_at IS NULL;

  -- Capacity zero means no configured capacity limit.
  IF v_shelter.capacity > 0
     AND v_occupied + v_people_count > v_shelter.capacity THEN
    RAISE EXCEPTION 'Shelter capacity would be exceeded. Available places: %',
      GREATEST(v_shelter.capacity - v_occupied, 0);
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.checkins c
    WHERE c.resident_id = v_resident_id
      AND c.checked_out_at IS NULL
  ) THEN
    RAISE EXCEPTION 'This household already has an active shelter check-in';
  END IF;

  INSERT INTO public.households (
    organisation_id, shelter_id, resident_id, people_count, created_by
  )
  VALUES (
    v_manager.organisation_id, v_manager.shelter_id,
    v_resident_id, v_people_count, auth.uid()
  )
  RETURNING id INTO v_household_id;

  INSERT INTO public.checkins (
    organisation_id, shelter_id, household_id, resident_id, created_by
  )
  VALUES (
    v_manager.organisation_id, v_manager.shelter_id,
    v_household_id, v_resident_id, auth.uid()
  )
  RETURNING id INTO v_checkin_id;

  RETURN jsonb_build_object(
    'success', true,
    'household_code', v_code,
    'checkin_id', v_checkin_id,
    'people_count', v_people_count
  );
EXCEPTION
  WHEN unique_violation THEN
    GET STACKED DIAGNOSTICS
      v_constraint_name = CONSTRAINT_NAME;

    IF v_constraint_name = 'checkins_one_active_resident' THEN
      RAISE EXCEPTION 'This household already has an active shelter check-in';
    END IF;

    RAISE;
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_household_pass() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.lookup_household_by_code(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.confirm_household_checkin(text) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.get_my_household_pass() TO authenticated;
GRANT EXECUTE ON FUNCTION public.lookup_household_by_code(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.confirm_household_checkin(text) TO authenticated;
