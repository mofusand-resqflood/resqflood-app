-- RQF-447: PPS drop-off confirmation when a rescue is completed.
-- Run once in the Supabase SQL Editor. Safe to run again.
--
-- The responder picks the PPS and can scan the anonymous household ID.
-- confirm_pps_dropoff saves everything in ONE transaction:
--   1. a case_updates row with the server time and the destination PPS;
--   2. an arrival_logs row, which the Shelter Manager sees live;
--   3. when a household was scanned, its check-in at that PPS. The RQF-431
--      trigger then changes the occupancy and the status.
-- The family has already arrived, so a full or closed PPS does not stop the
-- drop-off. The household is then not checked in and the manager sees why.

-- 1. New columns.
ALTER TABLE public.case_updates
  ADD COLUMN IF NOT EXISTS destination_shelter_id uuid
    REFERENCES public.shelters(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS dropped_off_at timestamptz;

-- The hosted table only allows a fixed list of update types. This is the same
-- list with pps_dropoff added.
ALTER TABLE public.case_updates
  DROP CONSTRAINT IF EXISTS case_updates_update_type_check;
ALTER TABLE public.case_updates
  ADD CONSTRAINT case_updates_update_type_check CHECK (
    update_type IN (
      'status', 'resident', 'note', 'eta_delay', 'duplicate_link',
      'pps_dropoff'
    )
  );

ALTER TABLE public.arrival_logs
  ADD COLUMN IF NOT EXISTS case_update_id uuid
    REFERENCES public.case_updates(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS household_code text,
  ADD COLUMN IF NOT EXISTS check_in_result text;

ALTER TABLE public.arrival_logs
  DROP CONSTRAINT IF EXISTS arrival_logs_check_in_result_check;
ALTER TABLE public.arrival_logs
  ADD CONSTRAINT arrival_logs_check_in_result_check CHECK (
    check_in_result IN (
      'checked_in', 'already_here', 'at_another_pps', 'shelter_full',
      'shelter_closed', 'details_missing', 'not_scanned'
    )
  );

-- One drop-off for each mission, so a retry never counts a family twice.
-- Residents can only add updates without a status, so they cannot add one.
CREATE UNIQUE INDEX IF NOT EXISTS case_updates_one_dropoff_request
  ON public.case_updates (request_id)
  WHERE update_type = 'pps_dropoff' AND status = 'transporting';
CREATE UNIQUE INDEX IF NOT EXISTS case_updates_one_dropoff_case
  ON public.case_updates (case_id)
  WHERE update_type = 'pps_dropoff' AND status = 'transporting';

-- 2. The responder confirms the drop-off, just before Completed.
CREATE OR REPLACE FUNCTION public.confirm_pps_dropoff(
  p_shelter_id uuid,
  p_request_id uuid DEFAULT NULL,
  p_case_id uuid DEFAULT NULL,
  p_household_code text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_code text := NULLIF(upper(btrim(p_household_code)), '');
  v_status text;
  v_people integer;
  v_shelter record;
  v_has_manager boolean;
  v_resident record;
  v_active record;
  v_household_id uuid;
  v_result text := 'not_scanned';
  v_actor record;
  v_note text;
  v_update_id uuid;
  v_saved jsonb;
BEGIN
  IF num_nonnulls(p_request_id, p_case_id) <> 1 THEN
    RAISE EXCEPTION 'Choose one mission';
  END IF;

  -- Same people who can already update this mission. The row is locked, so two
  -- taps cannot save two drop-offs.
  IF p_request_id IS NOT NULL THEN
    IF NOT private.responder_can_update_request(p_request_id) THEN
      RAISE EXCEPTION 'This mission is closed or not assigned to you';
    END IF;
    SELECT r.status, r.people_count INTO v_status, v_people
    FROM public.requests r WHERE r.id = p_request_id FOR UPDATE;
  ELSE
    IF NOT private.can_read_team_directory() THEN
      RAISE EXCEPTION 'Only approved responders can confirm a drop-off';
    END IF;
    -- The hosted table has a people column that is not in this repo.
    SELECT c.status,
           substring(COALESCE(to_jsonb(c) ->> 'people_count',
                              to_jsonb(c) ->> 'headcount')
                     FROM '^[0-9]{1,4}$')::integer
      INTO v_status, v_people
    FROM public.cases c WHERE c.id = p_case_id FOR UPDATE;
  END IF;

  IF v_status IS DISTINCT FROM 'transporting' THEN
    RAISE EXCEPTION 'Update "Transporting to PPS" first';
  END IF;

  -- A retry returns the drop-off that is already saved.
  SELECT jsonb_build_object(
      'shelter_name', s.name,
      'result', COALESCE(a.check_in_result, 'not_scanned'),
      'people_count', a.people_count,
      'household_code', a.household_code,
      'manager_notified', a.id IS NOT NULL,
      'dropped_off_at', u.dropped_off_at
    ) INTO v_saved
  FROM public.case_updates u
  LEFT JOIN public.shelters s ON s.id = u.destination_shelter_id
  LEFT JOIN public.arrival_logs a ON a.case_update_id = u.id
  WHERE (u.request_id = p_request_id OR u.case_id = p_case_id)
    AND u.update_type = 'pps_dropoff'
    AND u.status = 'transporting';
  IF FOUND THEN
    RETURN v_saved;
  END IF;

  -- Same lock order as check-in: the shelter before the household.
  SELECT s.id, s.name, s.organisation_id, s.capacity, s.current_occupancy,
         s.status
    INTO v_shelter
  FROM public.shelters s WHERE s.id = p_shelter_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'This PPS was not found. Select the PPS again';
  END IF;

  v_has_manager := v_shelter.organisation_id IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.shelter_managers m
    WHERE m.shelter_id = v_shelter.id
      AND m.organisation_id = v_shelter.organisation_id
      AND m.approval_status = 'approved'
      AND m.is_active
  );

  v_people := LEAST(GREATEST(COALESCE(v_people, 1), 1), 10000);

  IF v_code IS NOT NULL THEN
    IF v_code !~ '^HH-[0-9]{4,8}$' THEN
      RAISE EXCEPTION 'This is not a valid household ID';
    END IF;
    IF v_shelter.organisation_id IS NULL THEN
      RAISE EXCEPTION 'This PPS does not use household check-in. Remove the scan and try again';
    END IF;

    SELECT hc.resident_id, p.adults, p.elderly, p.children, p.disabled
      INTO v_resident
    FROM public.household_codes hc
    JOIN public.profiles p ON p.id = hc.resident_id AND p.role = 'resident'
    WHERE hc.code = v_code
    FOR UPDATE OF hc;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'No household was found for %', v_code;
    END IF;

    SELECT c.shelter_id, c.household_id, h.people_count INTO v_active
    FROM public.checkins c
    JOIN public.households h ON h.id = c.household_id
    WHERE c.resident_id = v_resident.resident_id
      AND c.checked_out_at IS NULL;

    IF FOUND THEN
      v_people := v_active.people_count;
      IF v_active.shelter_id = v_shelter.id THEN
        v_result := 'already_here';
        v_household_id := v_active.household_id;
      ELSE
        v_result := 'at_another_pps';
      END IF;
    ELSE
      -- Same people count as confirm_household_checkin (RQF-430).
      v_resident.adults := COALESCE(v_resident.adults, 0)
        + COALESCE(v_resident.elderly, 0) + COALESCE(v_resident.children, 0);
      IF v_resident.adults = 0 THEN
        v_resident.adults := COALESCE(v_resident.disabled, 0);
      END IF;

      IF v_resident.adults NOT BETWEEN 1 AND 10000 THEN
        v_result := 'details_missing';
      ELSE
        v_people := v_resident.adults;
        IF v_shelter.status = 'closed' THEN
          v_result := 'shelter_closed';
        ELSIF v_shelter.status = 'full' OR (
          v_shelter.capacity > 0
          AND v_shelter.current_occupancy + v_people > v_shelter.capacity
        ) THEN
          v_result := 'shelter_full';
        ELSE
          INSERT INTO public.households (
            organisation_id, shelter_id, resident_id, people_count, created_by
          ) VALUES (
            v_shelter.organisation_id, v_shelter.id, v_resident.resident_id,
            v_people, auth.uid()
          ) RETURNING id INTO v_household_id;

          INSERT INTO public.checkins (
            organisation_id, shelter_id, household_id, resident_id, created_by
          ) VALUES (
            v_shelter.organisation_id, v_shelter.id, v_household_id,
            v_resident.resident_id, auth.uid()
          );
          v_result := 'checked_in';
        END IF;
      END IF;
    END IF;
  END IF;

  SELECT p.full_name, p.role INTO v_actor
  FROM public.profiles p WHERE p.id = auth.uid();

  v_note := 'Dropped off at PPS: ' || v_shelter.name
    || CASE WHEN v_code IS NULL THEN '.' ELSE ' (' || v_code || ').' END;

  INSERT INTO public.case_updates (
    request_id, case_id, author_id, status, note, message, update_type,
    actor_name, actor_role, destination_shelter_id, dropped_off_at
  ) VALUES (
    p_request_id, p_case_id, auth.uid(), 'transporting', v_note, v_note,
    'pps_dropoff', COALESCE(NULLIF(btrim(v_actor.full_name), ''), 'Responder'),
    v_actor.role, v_shelter.id, now()
  ) RETURNING id INTO v_update_id;

  -- The Shelter Manager is notified by this row (Realtime).
  IF v_shelter.organisation_id IS NOT NULL THEN
    INSERT INTO public.arrival_logs (
      organisation_id, shelter_id, household_id, people_count, source,
      arrived_at, created_by, case_update_id, household_code, check_in_result
    ) VALUES (
      v_shelter.organisation_id, v_shelter.id, v_household_id, v_people,
      'responder', now(), auth.uid(), v_update_id, v_code, v_result
    );
  END IF;

  RETURN jsonb_build_object(
    'shelter_name', v_shelter.name,
    'result', v_result,
    'people_count', v_people,
    'household_code', v_code,
    'manager_notified', v_has_manager,
    'dropped_off_at', now()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.confirm_pps_dropoff(uuid, uuid, uuid, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.confirm_pps_dropoff(uuid, uuid, uuid, text)
  TO authenticated;

-- 3. Managers already read only their own shelter's arrival_logs (tenant_read).
--    Realtime sends them new rows with the same rule.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'arrival_logs'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.arrival_logs;
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
