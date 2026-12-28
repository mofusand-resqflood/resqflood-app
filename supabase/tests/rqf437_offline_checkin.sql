-- RQF-437: offline household list and manual household check-in.
-- Run on a LOCAL database after `supabase db reset`:
--   psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/rqf437_offline_checkin.sql
-- Everything is rolled back at the end. Not for the hosted database.
BEGIN;

CREATE FUNCTION pg_temp.ok(value boolean, label text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF value IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %', label; END IF;
END $$;

CREATE FUNCTION pg_temp.actor(n text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE id text := '43700000-0000-4000-8000-0000000000' || n;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', id, true);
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

-- Occupancy and status of shelter A (b1) or B (b2), for example '84 open'.
CREATE FUNCTION pg_temp.shelter(n text)
RETURNS text LANGUAGE sql SECURITY DEFINER AS $$
  SELECT current_occupancy || ' ' || status FROM public.shelters
  WHERE id = ('43700000-0000-4000-8000-0000000000' || n)::uuid
$$;

-- 01-04 residents, 11 manager of A, 12 manager of B, 13 pending, 21 responder.
INSERT INTO auth.users(id, aud, role, created_at, updated_at)
SELECT ('43700000-0000-4000-8000-0000000000' || n)::uuid,
       'authenticated', 'authenticated', now(), now()
FROM unnest(ARRAY['01','02','03','04','11','12','13','21']) AS n;

INSERT INTO public.profiles(id, role, full_name, adults, is_active, approval_status)
SELECT ('43700000-0000-4000-8000-0000000000' || n)::uuid, r, n, a, true, 'approved'
FROM (VALUES
  ('01','resident',84), ('02','resident',1), ('03','resident',15),
  ('04','resident',16), ('11','shelter_manager',0), ('12','shelter_manager',0),
  ('13','shelter_manager',0), ('21','dispatcher',0)
) AS v(n, r, a);

INSERT INTO public.organisations(id, code, name)
VALUES ('43700000-0000-4000-8000-0000000000a1','RQF437','RQF-437 Org');
INSERT INTO public.shelters(id, name, latitude, longitude, capacity, organisation_id)
VALUES
  ('43700000-0000-4000-8000-0000000000b1','Shelter A',3,101,100,'43700000-0000-4000-8000-0000000000a1'),
  ('43700000-0000-4000-8000-0000000000b2','Shelter B',3,101,100,'43700000-0000-4000-8000-0000000000a1');
INSERT INTO public.shelter_managers(id, approval_status, organisation_id, shelter_id, is_active)
VALUES
  ('43700000-0000-4000-8000-000000000011','approved','43700000-0000-4000-8000-0000000000a1','43700000-0000-4000-8000-0000000000b1',true),
  ('43700000-0000-4000-8000-000000000012','approved','43700000-0000-4000-8000-0000000000a1','43700000-0000-4000-8000-0000000000b2',true),
  ('43700000-0000-4000-8000-000000000013','pending',null,null,false);
INSERT INTO public.household_codes(resident_id, code)
SELECT ('43700000-0000-4000-8000-0000000000' || n)::uuid, 'HH-437000' || n
FROM unnest(ARRAY['01','02','03','04']) AS n;

SET LOCAL ROLE authenticated;

-- The list has only households of the manager's own shelter.
SELECT pg_temp.actor('11');
SELECT pg_temp.ok(public.list_shelter_households() = '[]', 'the list starts empty');
SELECT public.check_in_household('HH-43700001');
SELECT public.check_in_household('HH-43700002');
SELECT public.check_out_household('HH-43700002');
SELECT pg_temp.actor('12');
SELECT public.check_in_household('HH-43700002');

SELECT pg_temp.actor('11');
SELECT pg_temp.ok(jsonb_array_length(public.list_shelter_households()) = 2, 'two households in A');
SELECT pg_temp.ok(public.list_shelter_households() @>
  '[{"household_code":"HH-43700001","people_count":84,"already_checked_in":true,"inside_here":true}]', 'inside A');
SELECT pg_temp.ok(public.list_shelter_households() @>
  '[{"household_code":"HH-43700002","already_checked_in":true,"inside_here":false}]', 'moved to B');
SELECT pg_temp.ok(NOT (public.list_shelter_households() -> 0) ?| ARRAY['phone','resident_id'], 'no phone or account ID');

-- Manual household: saved once, also when it is sent again.
SELECT pg_temp.ok(public.check_in_manual_household('43700000-0000-4000-8000-0000000000c1', 16, 2) =
  '{"people_count":16,"current_occupancy":100,"capacity":100,"status":"full"}', 'manual household fills A');
SELECT pg_temp.ok(public.check_in_manual_household('43700000-0000-4000-8000-0000000000c1', 16, 2)->>'current_occupancy' = '100', 'sent again, saved once');

-- Capacity is checked again, and a refused household leaves no row behind.
SELECT pg_temp.denied($q$SELECT public.check_in_manual_household('43700000-0000-4000-8000-0000000000c2', 1)$q$, 'currently full', 'full shelter');
SELECT public.check_out_household('HH-43700001');
SELECT pg_temp.denied($q$SELECT public.check_in_manual_household('43700000-0000-4000-8000-0000000000c2', 85)$q$, 'Available places: 84', 'over capacity');
SELECT pg_temp.ok((SELECT count(*) FROM public.households WHERE id = '43700000-0000-4000-8000-0000000000c2') = 0, 'no row left behind');
SELECT pg_temp.denied($q$SELECT public.check_in_manual_household('43700000-0000-4000-8000-0000000000c2', 0)$q$, 'must be completed', 'zero people');

-- Only an approved manager.
SELECT pg_temp.actor('13');
SELECT pg_temp.denied('SELECT public.list_shelter_households()', 'not authorised', 'pending manager, list');
SELECT pg_temp.denied($q$SELECT public.check_in_manual_household('43700000-0000-4000-8000-0000000000c3', 1)$q$, 'not authorised', 'pending manager, manual');
SELECT pg_temp.actor('21');
SELECT pg_temp.denied('SELECT public.list_shelter_households()', 'not authorised', 'responder, list');

SELECT 'RQF-437 PASSED' AS result;
ROLLBACK;
