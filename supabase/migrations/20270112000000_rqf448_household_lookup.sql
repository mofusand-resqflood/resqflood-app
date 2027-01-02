-- RQF-448: Privacy-safe cross-shelter lookup by anonymous household ID.
--
-- An approved shelter manager can enter an anonymous household code (e.g.
-- HH-8402) to check whether that household has checked into a shelter.
-- Returns ONLY shelter name and check-in status. Never returns victim names,
-- phone numbers, account IDs, age groups, or medical/mobility notes.
--
-- District rule (the same district as the district chat, profiles.district):
-- a manager only sees check-ins at their own shelter or at a shelter run by a
-- manager of their district. Every lookup is written to household_lookup_log.

CREATE OR REPLACE FUNCTION public.lookup_household_shelter_status(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_code text := upper(btrim(p_code));
  v_resident_id uuid;
  v_checkin record;
  v_district text;
  v_shelter_id uuid;
BEGIN
  -- 1. Only approved shelter managers may call this RPC.
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF NOT private.is_approved_shelter_manager() THEN
    RAISE EXCEPTION 'You are not authorised to look up households';
  END IF;

  -- 2. Validate anonymous household ID format (same rule as RQF-430).
  IF v_code IS NULL OR v_code !~ '^HH-[0-9]{4,8}$' THEN
    RAISE EXCEPTION 'This is not a valid household ID';
  END IF;

  SELECT p.district INTO v_district
  FROM public.profiles p WHERE p.id = auth.uid();

  SELECT m.shelter_id INTO v_shelter_id
  FROM public.shelter_managers m WHERE m.id = auth.uid();

  INSERT INTO public.household_lookup_log (manager_id, household_code)
  VALUES (auth.uid(), v_code);

  -- 3. Resolve anonymous code to resident_id internally (never returned).
  SELECT hc.resident_id
    INTO v_resident_id
  FROM public.household_codes hc
  WHERE hc.code = v_code;

  IF NOT FOUND THEN
    RETURN jsonb_build_object(
      'household_code', v_code,
      'status', 'not_found',
      'shelter_name', NULL
    );
  END IF;

  -- 4. Find the most recent check-in record for this household.
  --    Active check-in (checked_out_at IS NULL) takes priority.
  SELECT s.name AS shelter_name,
         c.checked_in_at,
         c.checked_out_at
    INTO v_checkin
  FROM public.checkins c
  JOIN public.shelters s ON s.id = c.shelter_id
  WHERE c.resident_id = v_resident_id
    AND (
      c.shelter_id = v_shelter_id
      OR EXISTS (
        SELECT 1
        FROM public.shelter_managers m
        JOIN public.profiles p ON p.id = m.id
        WHERE m.shelter_id = c.shelter_id
          AND m.approval_status = 'approved'
          AND m.is_active
          AND p.district = v_district
      )
    )
  ORDER BY (c.checked_out_at IS NULL) DESC,
           c.checked_in_at DESC
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object(
      'household_code', v_code,
      'status', 'not_checked_in',
      'shelter_name', NULL
    );
  END IF;

  IF v_checkin.checked_out_at IS NULL THEN
    RETURN jsonb_build_object(
      'household_code', v_code,
      'status', 'checked_in',
      'shelter_name', v_checkin.shelter_name,
      'checked_in_at', v_checkin.checked_in_at
    );
  END IF;

  RETURN jsonb_build_object(
    'household_code', v_code,
    'status', 'checked_out',
    'shelter_name', v_checkin.shelter_name,
    'checked_out_at', v_checkin.checked_out_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.lookup_household_shelter_status(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.lookup_household_shelter_status(text) TO authenticated;
