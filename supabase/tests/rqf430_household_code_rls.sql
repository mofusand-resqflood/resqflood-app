-- RQF-430: household codes, who can look them up, and what is returned.
-- Run on a LOCAL database after `supabase db reset`:
--   psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/rqf430_household_code_rls.sql
-- Everything is rolled back at the end. Not for the hosted database.
BEGIN;

CREATE FUNCTION pg_temp.ok(value boolean, label text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF value IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %', label; END IF;
END $$;

CREATE FUNCTION pg_temp.actor(id uuid)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', id::text, true);
  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub', id, 'role', 'authenticated')::text, true);
END $$;

-- Passes only if the statement is refused with the expected message.
CREATE FUNCTION pg_temp.denied(statement text, expected text, label text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE statement;
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE '%' || expected || '%' THEN RETURN; END IF;
    RAISE EXCEPTION 'FAIL: % (got: %)', label, SQLERRM;
  END;
  RAISE EXCEPTION 'FAIL: % (statement was allowed)', label;
END $$;

-- 01-05 residents, 11 approved manager, 12 pending manager.
INSERT INTO auth.users(id, aud, role, created_at, updated_at)
SELECT ('43f00000-0000-4000-8000-0000000000' || n)::uuid,
       'authenticated', 'authenticated', now(), now()
FROM unnest(ARRAY['01','02','03','04','05','11','12']) AS n;

INSERT INTO public.profiles
  (id, role, full_name, phone, elderly, adults, children, infants, disabled,
   medical_notes, mobility_notes, is_active)
VALUES
  ('43f00000-0000-4000-8000-000000000001','resident','Siti Aminah','+60110000001',1,2,3,1,0,'Diabetic','',true),
  ('43f00000-0000-4000-8000-000000000002','resident','B',null,0,2,0,0,0,'','',true),
  ('43f00000-0000-4000-8000-000000000003','resident','C',null,2,0,0,0,1,'','Wheelchair',true),
  ('43f00000-0000-4000-8000-000000000004','resident','D',null,0,1,2,2,0,'','',true),
  ('43f00000-0000-4000-8000-000000000005','resident','E',null,0,0,0,0,0,'','',true),
  ('43f00000-0000-4000-8000-000000000011','shelter_manager','M',null,0,0,0,0,0,'','',true),
  ('43f00000-0000-4000-8000-000000000012','shelter_manager','P',null,0,0,0,0,0,'','',true);

INSERT INTO public.organisations(id, code, name)
VALUES ('43f00000-0000-4000-8000-0000000000a1','RQF430','RQF-430 Org');
INSERT INTO public.shelters(id, name, latitude, longitude, capacity, status, organisation_id)
VALUES ('43f00000-0000-4000-8000-0000000000b1','RQF-430 Shelter',3,101,12,'open','43f00000-0000-4000-8000-0000000000a1');
INSERT INTO public.shelter_managers(id, approval_status, organisation_id, shelter_id, is_active)
VALUES
  ('43f00000-0000-4000-8000-000000000011','approved','43f00000-0000-4000-8000-0000000000a1','43f00000-0000-4000-8000-0000000000b1',true),
  ('43f00000-0000-4000-8000-000000000012','pending',null,null,false);

INSERT INTO public.household_codes(resident_id, code) VALUES
  ('43f00000-0000-4000-8000-000000000001','HH-84020001'),
  ('43f00000-0000-4000-8000-000000000002','HH-84020002'),
  ('43f00000-0000-4000-8000-000000000003','HH-84020003'),
  ('43f00000-0000-4000-8000-000000000004','HH-84020004');

SET LOCAL ROLE authenticated;

-- Resident E: the code is created once, stays the same and has no extra data.
SELECT pg_temp.actor('43f00000-0000-4000-8000-000000000005');
SELECT pg_temp.ok(public.get_my_household_pass()->>'household_code' ~ '^HH-[0-9]{4,8}$', 'new code has the right format');
SELECT pg_temp.ok(public.get_my_household_pass() = public.get_my_household_pass(), 'code stays the same');
SELECT pg_temp.ok((SELECT count(*) FROM public.household_codes) = 1, 'resident reads only their own code');
SELECT pg_temp.denied($q$SELECT public.lookup_household_by_code('HH-84020001')$q$, 'not authorised', 'resident cannot look up');
SELECT pg_temp.denied($q$UPDATE public.household_codes SET code = 'HH-1111'$q$, 'permission denied', 'resident cannot change a code');
UPDATE public.profiles SET children = 1, infants = 1 WHERE id = auth.uid();
SELECT pg_temp.ok((SELECT infants FROM public.profiles WHERE id = auth.uid()) = 1, 'resident saves infants');

-- Pending manager is refused.
SELECT pg_temp.actor('43f00000-0000-4000-8000-000000000012');
SELECT pg_temp.denied($q$SELECT public.lookup_household_by_code('HH-84020001')$q$, 'not authorised', 'pending manager cannot look up');
SELECT pg_temp.denied($q$SELECT public.confirm_household_checkin('HH-84020001')$q$, 'not authorised', 'pending manager cannot check in');

-- Approved manager: 5 codes (4 found, 1 unknown).
SELECT pg_temp.actor('43f00000-0000-4000-8000-000000000011');
SELECT pg_temp.ok(public.lookup_household_by_code(' hh-84020001 ') = jsonb_build_object(
  'household_code','HH-84020001','full_name','Siti Aminah','people_count',6,'elderly',1,'adults',2,'children',2,'infants',1,
  'disabled',0,'medical_notes','Diabetic','mobility_notes','','already_checked_in',false),
  'code 1: exact fields, no phone or account ID');
SELECT pg_temp.ok((public.lookup_household_by_code('HH-84020002')->>'people_count')::int = 2, 'code 2');
SELECT pg_temp.ok(public.lookup_household_by_code('HH-84020003')->>'mobility_notes' = 'Wheelchair', 'code 3');
SELECT pg_temp.ok((public.lookup_household_by_code('HH-84020004')->>'infants')::int = 2
  AND (public.lookup_household_by_code('HH-84020004')->>'children')::int = 0, 'code 4');
SELECT pg_temp.denied($q$SELECT public.lookup_household_by_code('HH-84020009')$q$, 'No household was found', 'code 5: unknown');
SELECT pg_temp.denied($q$SELECT public.lookup_household_by_code('hello')$q$, 'not a valid household ID', 'bad code');
SELECT pg_temp.ok((SELECT count(*) FROM public.household_codes) = 0, 'manager cannot link codes to accounts');
SELECT pg_temp.ok((SELECT count(*) FROM public.profiles WHERE role = 'resident') = 0, 'manager cannot read resident profiles');

-- Check-in: works once, then a second one and an over-capacity one are refused.
SELECT pg_temp.ok(public.confirm_household_checkin('HH-84020001') @> '{"success":true,"household_code":"HH-84020001","people_count":6}', 'check-in works');
SELECT pg_temp.ok((public.lookup_household_by_code('HH-84020001')->>'already_checked_in')::boolean, 'shows already checked in');
SELECT pg_temp.denied($q$SELECT public.confirm_household_checkin('HH-84020001')$q$, 'already has an active', 'no second check-in');
SELECT pg_temp.ok((public.confirm_household_checkin('HH-84020004')->>'success')::boolean, 'second household checks in');
SELECT pg_temp.ok((public.confirm_household_checkin('HH-84020003')->>'success')::boolean, 'third household checks in');
SELECT pg_temp.denied($q$SELECT public.confirm_household_checkin('HH-84020002')$q$, 'capacity would be exceeded', 'capacity is respected');

RESET ROLE;
SET LOCAL ROLE anon;
SELECT pg_temp.denied($q$SELECT public.lookup_household_by_code('HH-84020001')$q$, 'permission denied', 'signed-out user cannot look up');
SELECT pg_temp.denied($q$SELECT * FROM public.household_codes$q$, 'permission denied', 'signed-out user cannot read codes');
RESET ROLE;

ROLLBACK;
SELECT 'RQF-430 household code checks passed' AS result;
