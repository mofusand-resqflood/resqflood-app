-- RQF-437: offline check-in for shelter managers.
-- Run once in the Supabase SQL Editor. Safe to run again.
-- It only adds two functions. No table and no existing function changes.

-- 1. The households of the manager's own shelter, saved on the phone for
--    offline lookup. Each row has the same fields as lookup_household_by_code
--    (RQF-430: no phone number and no account ID), plus inside_here.
CREATE OR REPLACE FUNCTION public.list_shelter_households()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_shelter_id uuid;
  v_organisation_id uuid;
BEGIN
  SELECT sm.shelter_id, sm.organisation_id
    INTO v_shelter_id, v_organisation_id
  FROM public.shelter_managers sm
  WHERE sm.id = auth.uid();

  IF NOT FOUND
     OR NOT private.manager_scope(v_organisation_id, v_shelter_id) THEN
    RAISE EXCEPTION 'You are not authorised to manage this shelter';
  END IF;

  RETURN (
    SELECT COALESCE(
      jsonb_agg(
        public.lookup_household_by_code(r.code)
        || jsonb_build_object('inside_here', r.inside_here)
      ),
      '[]'::jsonb
    )
    FROM (
      SELECT hc.code, bool_or(c.checked_out_at IS NULL) AS inside_here
      FROM public.checkins c
      JOIN public.household_codes hc ON hc.resident_id = c.resident_id
      JOIN public.profiles p ON p.id = hc.resident_id AND p.role = 'resident'
      WHERE c.shelter_id = v_shelter_id
      GROUP BY hc.code
      -- Households that are inside come first, then the newest ones.
      ORDER BY bool_or(c.checked_out_at IS NULL) DESC, max(c.checked_in_at) DESC
      LIMIT 500
    ) r
  );
END;
$$;

-- 2. Check in a household that has no QR code. p_id is made on the phone, so
--    sending the same household again never saves it twice. The household and
--    the check-in are saved together or not at all, and the RQF-431 trigger
--    checks the capacity and changes the occupancy.
CREATE OR REPLACE FUNCTION public.check_in_manual_household(
  p_id uuid,
  p_people_count integer,
  p_elderly integer DEFAULT 0,
  p_children integer DEFAULT 0,
  p_infants integer DEFAULT 0,
  p_disabled integer DEFAULT 0,
  p_medical_notes text DEFAULT NULL,
  p_dietary_notes text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_shelter_id uuid;
  v_organisation_id uuid;
  v_status text;
  v_saved_shelter_id uuid;
BEGIN
  SELECT sm.shelter_id, sm.organisation_id
    INTO v_shelter_id, v_organisation_id
  FROM public.shelter_managers sm
  WHERE sm.id = auth.uid();

  IF NOT FOUND
     OR NOT private.manager_scope(v_organisation_id, v_shelter_id) THEN
    RAISE EXCEPTION 'You are not authorised to manage this shelter';
  END IF;

  IF p_id IS NULL OR p_people_count IS NULL
     OR p_people_count < 1 OR p_people_count > 10000
     OR LEAST(p_elderly, p_children, p_infants, p_disabled) < 0 THEN
    RAISE EXCEPTION 'Household details must be completed before check-in';
  END IF;

  -- Same lock order as the other check-ins: the shelter first.
  SELECT s.status INTO v_status
  FROM public.shelters s
  WHERE s.id = v_shelter_id
  FOR UPDATE;

  SELECT h.shelter_id INTO v_saved_shelter_id
  FROM public.households h
  WHERE h.id = p_id;

  IF NOT FOUND THEN
    IF v_status IN ('closed', 'full') THEN
      RAISE EXCEPTION 'This shelter is currently % and cannot accept check-ins', v_status;
    END IF;

    INSERT INTO public.households (
      id, organisation_id, shelter_id, people_count, num_elderly,
      num_children, num_infants, num_disabled, medical_notes, dietary_notes,
      created_by
    )
    VALUES (
      p_id, v_organisation_id, v_shelter_id, p_people_count,
      COALESCE(p_elderly, 0), COALESCE(p_children, 0),
      COALESCE(p_infants, 0), COALESCE(p_disabled, 0),
      NULLIF(btrim(p_medical_notes), ''), NULLIF(btrim(p_dietary_notes), ''),
      auth.uid()
    );

    INSERT INTO public.checkins (
      organisation_id, shelter_id, household_id, created_by
    )
    VALUES (v_organisation_id, v_shelter_id, p_id, auth.uid());
  ELSIF v_saved_shelter_id <> v_shelter_id THEN
    RAISE EXCEPTION 'This household belongs to another shelter';
  END IF;

  RETURN (
    SELECT jsonb_build_object(
      'people_count', p_people_count,
      'current_occupancy', s.current_occupancy,
      'capacity', s.capacity,
      'status', s.status
    )
    FROM public.shelters s
    WHERE s.id = v_shelter_id
  );
END;
$$;

REVOKE ALL ON FUNCTION public.list_shelter_households() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.check_in_manual_household(
  uuid, integer, integer, integer, integer, integer, text, text
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_shelter_households() TO authenticated;
GRANT EXECUTE ON FUNCTION public.check_in_manual_household(
  uuid, integer, integer, integer, integer, integer, text, text
) TO authenticated;
