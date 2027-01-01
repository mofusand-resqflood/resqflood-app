-- RQF-448: Privacy-safe cross-shelter lookup by anonymous household ID.
--
-- An approved shelter manager can enter an anonymous household code (e.g.
-- HH-8402) to check whether that household has checked into a shelter.
-- Returns ONLY shelter name and check-in status. Never returns victim names,
-- phone numbers, account IDs, age groups, or medical/mobility notes.

CREATE OR REPLACE FUNCTION public.lookup_household_shelter_status(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_code text := upper(btrim(p_code));
  v_resident_id uuid;
  v_checkin record;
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