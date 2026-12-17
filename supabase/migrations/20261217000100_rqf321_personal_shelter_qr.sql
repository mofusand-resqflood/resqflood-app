-- RQF-321: Personal resident shelter QR pass and verified shelter check-in.
-- This migration is local until it is explicitly applied to Supabase.

ALTER TABLE public.households
  ADD COLUMN IF NOT EXISTS resident_id uuid
  REFERENCES public.profiles(id) ON DELETE SET NULL;

ALTER TABLE public.checkins
  ADD COLUMN IF NOT EXISTS resident_id uuid
  REFERENCES public.profiles(id) ON DELETE SET NULL;

CREATE UNIQUE INDEX IF NOT EXISTS checkins_one_active_resident
  ON public.checkins (resident_id)
  WHERE resident_id IS NOT NULL AND checked_out_at IS NULL;

CREATE TABLE IF NOT EXISTS public.resident_shelter_qr_passes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  resident_id uuid NOT NULL
    REFERENCES public.profiles(id) ON DELETE CASCADE,
  token_hash text NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL DEFAULT (now() + interval '30 days'),
  revoked_at timestamptz
);

CREATE INDEX IF NOT EXISTS resident_shelter_qr_passes_resident_idx
  ON public.resident_shelter_qr_passes (resident_id);

ALTER TABLE public.resident_shelter_qr_passes ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.resident_shelter_qr_passes
  FROM PUBLIC, anon, authenticated;

-- Residents receive a random 256-bit token. Only its SHA-256 hash is stored.
CREATE OR REPLACE FUNCTION public.get_my_shelter_qr_pass()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_token text;
  v_profile record;
  v_people_count integer;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT p.full_name, p.phone, p.role, p.adults, p.elderly,
         p.children, p.disabled, p.medical_notes, p.mobility_notes
    INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF NOT FOUND OR v_profile.role <> 'resident' THEN
    RAISE EXCEPTION 'Only resident accounts can create a personal shelter pass';
  END IF;

  v_people_count :=
    COALESCE(v_profile.adults, 0) +
    COALESCE(v_profile.elderly, 0) +
    COALESCE(v_profile.children, 0);

  IF v_people_count = 0 THEN
    v_people_count := COALESCE(v_profile.disabled, 0);
  END IF;

  -- Serialize concurrent pass refreshes for this resident.
  PERFORM pg_advisory_xact_lock(
    hashtextextended(v_user_id::text, 321)
  );

  -- Revoke previous passes so only the newest QR remains valid.
  UPDATE public.resident_shelter_qr_passes
  SET revoked_at = now()
  WHERE resident_id = v_user_id
    AND revoked_at IS NULL;

  -- Generate a fresh 256-bit token.
  v_token := encode(extensions.gen_random_bytes(32), 'hex');

  INSERT INTO public.resident_shelter_qr_passes
    (resident_id, token_hash, created_at, expires_at, revoked_at)
  VALUES (
    v_user_id,
    encode(extensions.digest(convert_to(v_token, 'UTF8'), 'sha256'), 'hex'),
    now(),
    now() + interval '30 days',
    NULL
  );

  RETURN jsonb_build_object(
    'token', v_token,
    'full_name', COALESCE(v_profile.full_name, ''),
    'phone', COALESCE(v_profile.phone, ''),
    'adults', COALESCE(v_profile.adults, 0),
    'elderly', COALESCE(v_profile.elderly, 0),
    'children', COALESCE(v_profile.children, 0),
    'disabled', COALESCE(v_profile.disabled, 0),
    'people_count', v_people_count,
    'medical_notes', COALESCE(v_profile.medical_notes, ''),
    'mobility_notes', COALESCE(v_profile.mobility_notes, '')
  );
END;
$$;

-- Manager preview: shelter and organisation are derived from the signed-in manager.
CREATE OR REPLACE FUNCTION public.preview_shelter_resident_pass(p_token text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_manager record;
  v_resident record;
  v_resident_id uuid;
  v_people_count integer;
  v_already_checked_in boolean;
BEGIN
  IF auth.uid() IS NULL OR p_token IS NULL OR length(p_token) <> 64 THEN
    RAISE EXCEPTION 'Invalid pass or authentication';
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

  SELECT pass.resident_id
    INTO v_resident_id
  FROM public.resident_shelter_qr_passes pass
  WHERE pass.token_hash =
    encode(extensions.digest(convert_to(p_token, 'UTF8'), 'sha256'), 'hex')
    AND pass.revoked_at IS NULL
    AND pass.expires_at > now();

  IF v_resident_id IS NULL THEN
    RAISE EXCEPTION 'This resident pass is invalid or has been revoked';
  END IF;

  SELECT p.full_name, p.phone, p.role, p.adults, p.elderly,
         p.children, p.disabled, p.medical_notes, p.mobility_notes
    INTO v_resident
  FROM public.profiles p
  WHERE p.id = v_resident_id;

  IF NOT FOUND OR v_resident.role <> 'resident' THEN
    RAISE EXCEPTION 'Resident account could not be verified';
  END IF;

  v_people_count :=
    COALESCE(v_resident.adults, 0) +
    COALESCE(v_resident.elderly, 0) +
    COALESCE(v_resident.children, 0);

  IF v_people_count = 0 THEN
    v_people_count := COALESCE(v_resident.disabled, 0);
  END IF;

  SELECT EXISTS (
    SELECT 1
    FROM public.checkins c
    WHERE c.resident_id = v_resident_id
      AND c.checked_out_at IS NULL
  ) INTO v_already_checked_in;

  RETURN jsonb_build_object(
    'resident_id', v_resident_id,
    'full_name', COALESCE(v_resident.full_name, ''),
    'phone', COALESCE(v_resident.phone, ''),
    'adults', COALESCE(v_resident.adults, 0),
    'elderly', COALESCE(v_resident.elderly, 0),
    'children', COALESCE(v_resident.children, 0),
    'disabled', COALESCE(v_resident.disabled, 0),
    'people_count', v_people_count,
    'medical_notes', COALESCE(v_resident.medical_notes, ''),
    'mobility_notes', COALESCE(v_resident.mobility_notes, ''),
    'already_checked_in', v_already_checked_in
  );
END;
$$;

-- Confirmation creates the household and check-in atomically.
CREATE OR REPLACE FUNCTION public.confirm_shelter_resident_checkin(p_token text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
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
  IF auth.uid() IS NULL OR p_token IS NULL OR length(p_token) <> 64 THEN
    RAISE EXCEPTION 'Invalid pass or authentication';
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

  -- Lock the pass row so concurrent confirmations cannot race.
  SELECT pass.resident_id
    INTO v_resident_id
  FROM public.resident_shelter_qr_passes pass
  WHERE pass.token_hash =
    encode(extensions.digest(convert_to(p_token, 'UTF8'), 'sha256'), 'hex')
    AND pass.revoked_at IS NULL
    AND pass.expires_at > now()
  FOR UPDATE;

  IF v_resident_id IS NULL THEN
    RAISE EXCEPTION 'This resident pass is invalid or has been revoked';
  END IF;

  SELECT p.full_name, p.phone, p.role, p.adults, p.elderly,
         p.children, p.disabled
    INTO v_resident
  FROM public.profiles p
  WHERE p.id = v_resident_id;

  IF NOT FOUND OR v_resident.role <> 'resident' THEN
    RAISE EXCEPTION 'Resident account could not be verified';
  END IF;

  v_people_count :=
    COALESCE(v_resident.adults, 0) +
    COALESCE(v_resident.elderly, 0) +
    COALESCE(v_resident.children, 0);

  IF v_people_count = 0 THEN
    v_people_count := COALESCE(v_resident.disabled, 0);
  END IF;

  IF v_people_count < 1 OR v_people_count > 10000 THEN
    RAISE EXCEPTION 'Resident household details must be completed before check-in';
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
    RAISE EXCEPTION 'This resident already has an active shelter check-in';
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
    'household_id', v_household_id,
    'checkin_id', v_checkin_id,
    'resident_id', v_resident_id,
    'people_count', v_people_count
  );
EXCEPTION
  WHEN unique_violation THEN
    GET STACKED DIAGNOSTICS
      v_constraint_name = CONSTRAINT_NAME;

    IF v_constraint_name = 'checkins_one_active_resident' THEN
      RAISE EXCEPTION 'This resident already has an active shelter check-in';
    END IF;

    RAISE;
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_shelter_qr_pass() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.preview_shelter_resident_pass(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.confirm_shelter_resident_checkin(text) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.get_my_shelter_qr_pass() TO authenticated;
GRANT EXECUTE ON FUNCTION public.preview_shelter_resident_pass(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.confirm_shelter_resident_checkin(text) TO authenticated;


REVOKE ALL ON FUNCTION public.get_my_shelter_qr_pass() FROM anon;
REVOKE ALL ON FUNCTION public.preview_shelter_resident_pass(text) FROM anon;
REVOKE ALL ON FUNCTION public.confirm_shelter_resident_checkin(text) FROM anon;