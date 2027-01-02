-- RQF-432: Manual household registration
-- Manual household IDs are mapped to household records without resident accounts.

CREATE TABLE IF NOT EXISTS public.manual_household_codes (
    household_id uuid PRIMARY KEY
        REFERENCES public.households(id) ON DELETE CASCADE,
    code text NOT NULL UNIQUE,
    CONSTRAINT manual_household_codes_format
        CHECK (code ~ '^HH-[0-9]{4,8}$')
);

ALTER TABLE public.manual_household_codes ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.manual_household_codes
FROM PUBLIC, anon, authenticated;

GRANT ALL ON public.manual_household_codes TO service_role;


CREATE OR REPLACE FUNCTION public.create_manual_household_and_checkin(
    p_people_count integer,
    p_elderly integer DEFAULT 0,
    p_children integer DEFAULT 0,
    p_infants integer DEFAULT 0,
    p_disabled integer DEFAULT 0,
    p_food_needed integer DEFAULT 0,
    p_water_needed integer DEFAULT 0,
    p_medical_needed integer DEFAULT 0,
    p_medical_notes text DEFAULT '',
    p_dietary_notes text DEFAULT ''
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_user_id uuid := auth.uid();
    v_organisation_id uuid;
    v_shelter_id uuid;
    v_household_id uuid;
    v_code text;
    v_attempt integer := 0;
BEGIN
    IF v_user_id IS NULL OR NOT private.is_approved_shelter_manager() THEN
        RAISE EXCEPTION 'Approved shelter manager access required';
    END IF;

    SELECT organisation_id, shelter_id
    INTO v_organisation_id, v_shelter_id
    FROM private.manager_scope();

    IF v_organisation_id IS NULL OR v_shelter_id IS NULL THEN
        RAISE EXCEPTION 'No active shelter assigned to this manager';
    END IF;

    IF p_people_count IS NULL
       OR p_elderly IS NULL OR p_children IS NULL
       OR p_infants IS NULL OR p_disabled IS NULL
       OR p_food_needed IS NULL OR p_water_needed IS NULL
       OR p_medical_needed IS NULL
       OR p_people_count NOT BETWEEN 1 AND 10000
       OR LEAST(p_elderly, p_children, p_infants, p_disabled,
                p_food_needed, p_water_needed, p_medical_needed) < 0
       OR GREATEST(p_elderly, p_children, p_infants, p_disabled,
                   p_food_needed, p_water_needed, p_medical_needed)
          > p_people_count
       OR p_elderly + p_children + p_infants > p_people_count THEN
        RAISE EXCEPTION 'Invalid household member or needs counts';
    END IF;

    PERFORM pg_advisory_xact_lock(hashtext('rqf432_manual_household_code'));

    LOOP
        v_attempt := v_attempt + 1;
        v_code := 'HH-' || lpad(
            floor(random() * 100000000)::bigint::text, 8, '0'
        );

        EXIT WHEN NOT EXISTS (
            SELECT 1 FROM public.manual_household_codes WHERE code = v_code
        ) AND NOT EXISTS (
            SELECT 1 FROM public.household_codes WHERE code = v_code
        );

        IF v_attempt > 100 THEN
            RAISE EXCEPTION 'Could not generate a unique household ID';
        END IF;
    END LOOP;

    INSERT INTO public.households (
        organisation_id, shelter_id, people_count,
        food_needed, water_needed, medical_needed,
        num_elderly, num_children, num_infants, num_disabled,
        medical_notes, dietary_notes, created_by
    )
    VALUES (
        v_organisation_id, v_shelter_id, p_people_count,
        p_food_needed, p_water_needed, p_medical_needed,
        p_elderly, p_children, p_infants, p_disabled,
        NULLIF(btrim(p_medical_notes), ''),
        NULLIF(btrim(p_dietary_notes), ''),
        v_user_id
    )
    RETURNING id INTO v_household_id;

    INSERT INTO public.manual_household_codes (household_id, code)
    VALUES (v_household_id, v_code);

    INSERT INTO public.checkins (
        organisation_id, shelter_id, household_id, created_by
    )
    VALUES (
        v_organisation_id, v_shelter_id, v_household_id, v_user_id
    );

    RETURN jsonb_build_object(
        'household_code', v_code,
        'full_name', '',
        'people_count', p_people_count,
        'elderly', p_elderly,
        'adults', p_people_count - p_elderly - p_children - p_infants,
        'children', p_children,
        'infants', p_infants,
        'disabled', p_disabled,
        'medical_notes', COALESCE(NULLIF(btrim(p_medical_notes), ''), ''),
        'mobility_notes', '',
        'already_checked_in', true
    );
END;
$$;

REVOKE ALL ON FUNCTION public.create_manual_household_and_checkin(
    integer, integer, integer, integer, integer,
    integer, integer, integer, text, text
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.create_manual_household_and_checkin(
    integer, integer, integer, integer, integer,
    integer, integer, integer, text, text
) TO authenticated;

CREATE OR REPLACE FUNCTION public.lookup_household_by_code_v2(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_code text := upper(btrim(p_code));
    v_household record;
    v_shelter_id uuid;
BEGIN
    IF auth.uid() IS NULL OR NOT private.is_approved_shelter_manager() THEN
        RAISE EXCEPTION 'Approved shelter manager access required';
    END IF;

    SELECT shelter_id INTO v_shelter_id
    FROM private.manager_scope();

    SELECT h.id, h.people_count, h.num_elderly, h.num_children,
           h.num_infants, h.num_disabled, h.medical_notes,
           EXISTS (
               SELECT 1 FROM public.checkins c
               WHERE c.household_id = h.id
                 AND c.shelter_id = v_shelter_id
                 AND c.checked_out_at IS NULL
           ) AS already_checked_in
    INTO v_household
    FROM public.manual_household_codes m
    JOIN public.households h ON h.id = m.household_id
    WHERE m.code = v_code
      AND h.shelter_id = v_shelter_id;

    IF FOUND THEN
        INSERT INTO public.household_lookup_log (manager_id, household_code)
        VALUES (auth.uid(), v_code);

        RETURN jsonb_build_object(
            'household_code', v_code,
            'full_name', '',
            'people_count', v_household.people_count,
            'elderly', v_household.num_elderly,
            'adults', v_household.people_count - v_household.num_elderly
                       - v_household.num_children - v_household.num_infants,
            'children', v_household.num_children,
            'infants', v_household.num_infants,
            'disabled', v_household.num_disabled,
            'medical_notes', COALESCE(v_household.medical_notes, ''),
            'mobility_notes', '',
            'already_checked_in', v_household.already_checked_in
        );
    END IF;

    RETURN public.lookup_household_by_code(v_code);
END;
$$;

REVOKE ALL ON FUNCTION public.lookup_household_by_code_v2(text)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.lookup_household_by_code_v2(text)
TO authenticated;

-- RQF-432: Support checkout for manually registered households.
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
    v_is_manual boolean := false;
    v_updated_household_id uuid;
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

    SELECT m.household_id
    INTO v_household_id
    FROM public.manual_household_codes m
    WHERE m.code = v_code;

    IF FOUND THEN
        v_is_manual := true;
    ELSE
        SELECT hc.resident_id
        INTO v_resident_id
        FROM public.household_codes hc
        WHERE hc.code = v_code;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'No household was found for %', v_code;
        END IF;
    END IF;

    PERFORM 1
    FROM public.shelters s
    WHERE s.id = v_shelter_id
    FOR UPDATE;

    IF v_is_manual THEN
        UPDATE public.checkins c
        SET checked_out_at = GREATEST(now(), c.checked_in_at)
        WHERE c.household_id = v_household_id
          AND c.shelter_id = v_shelter_id
          AND c.checked_out_at IS NULL
        RETURNING c.household_id INTO v_updated_household_id;

        IF NOT FOUND THEN
            IF EXISTS (
                SELECT 1 FROM public.checkins c
                WHERE c.household_id = v_household_id
                  AND c.checked_out_at IS NULL
            ) THEN
                RAISE EXCEPTION 'This household is checked in at another shelter';
            END IF;
            RAISE EXCEPTION 'This household is not checked in';
        END IF;
    ELSE
        UPDATE public.checkins c
        SET checked_out_at = GREATEST(now(), c.checked_in_at)
        WHERE c.resident_id = v_resident_id
          AND c.shelter_id = v_shelter_id
          AND c.checked_out_at IS NULL
        RETURNING c.household_id INTO v_updated_household_id;

        IF NOT FOUND THEN
            IF EXISTS (
                SELECT 1 FROM public.checkins c
                WHERE c.resident_id = v_resident_id
                  AND c.checked_out_at IS NULL
            ) THEN
                RAISE EXCEPTION 'This household is checked in at another shelter';
            END IF;
            RAISE EXCEPTION 'This household is not checked in';
        END IF;
    END IF;

    v_household_id := v_updated_household_id;

    RETURN (
        SELECT jsonb_build_object(
            'people_count', h.people_count,
            'current_occupancy', s.current_occupancy,
            'capacity', s.capacity,
            'status', s.status
        )
        FROM public.shelters s, public.households h
        WHERE s.id = v_shelter_id
          AND h.id = v_household_id
    );
END;
$$;

-- RQF-432: Support privacy-safe status lookup for manual households.
CREATE OR REPLACE FUNCTION public.lookup_household_shelter_status(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_code text := upper(btrim(p_code));
    v_resident_id uuid;
    v_household_id uuid;
    v_checkin record;
    v_district text;
    v_shelter_id uuid;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required';
    END IF;

    IF NOT private.is_approved_shelter_manager() THEN
        RAISE EXCEPTION 'You are not authorised to look up households';
    END IF;

    IF v_code IS NULL OR v_code !~ '^HH-[0-9]{4,8}$' THEN
        RAISE EXCEPTION 'This is not a valid household ID';
    END IF;

    SELECT p.district
    INTO v_district
    FROM public.profiles p
    WHERE p.id = auth.uid();

    SELECT m.shelter_id
    INTO v_shelter_id
    FROM public.shelter_managers m
    WHERE m.id = auth.uid();


    SELECT m.household_id
    INTO v_household_id
    FROM public.manual_household_codes m
    WHERE m.code = v_code;

    IF NOT FOUND THEN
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
    END IF;

    INSERT INTO public.household_lookup_log (manager_id, household_code)
    VALUES (auth.uid(), v_code);

    SELECT s.name AS shelter_name,
           c.checked_in_at,
           c.checked_out_at
    INTO v_checkin
    FROM public.checkins c
    JOIN public.shelters s ON s.id = c.shelter_id
    WHERE (
        (v_household_id IS NOT NULL AND c.household_id = v_household_id)
        OR
        (v_household_id IS NULL AND c.resident_id = v_resident_id)
    )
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

REVOKE ALL ON FUNCTION public.check_out_household(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.check_out_household(text) TO authenticated;

REVOKE ALL ON FUNCTION public.lookup_household_shelter_status(text)
FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.lookup_household_shelter_status(text)
TO authenticated;

