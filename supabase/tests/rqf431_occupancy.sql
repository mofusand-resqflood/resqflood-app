-- RQF-431: occupancy, status and urgent need rules.
-- Run on a LOCAL database after `supabase db reset`:
--   psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/rqf431_occupancy.sql
-- Everything is rolled back at the end. Not for the hosted database.
BEGIN;

CREATE FUNCTION pg_temp.ok(value boolean, label text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF value IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %', label; END IF;
END $$;

CREATE FUNCTION pg_temp.actor(n text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE id text := '43100000-0000-4000-8000-0000000000' || n;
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
  WHERE id = ('43100000-0000-4000-8000-0000000000' || n)::uuid
$$;

-- 01-04 residents, 11 manager of A, 12 manager of B, 13 pending, 21 responder.
INSERT INTO auth.users(id, aud, role, created_at, updated_at)
SELECT ('43100000-0000-4000-8000-0000000000' || n)::uuid,
       'authenticated', 'authenticated', now(), now()
FROM unnest(ARRAY['01','02','03','04','11','12','13','21']) AS n;

INSERT INTO public.profiles(id, role, full_name, adults, is_active, approval_status)
SELECT ('43100000-0000-4000-8000-0000000000' || n)::uuid, r, n, a, true, 'approved'
FROM (VALUES
  ('01','resident',84), ('02','resident',1), ('03','resident',15),
  ('04','resident',16), ('11','shelter_manager',0), ('12','shelter_manager',0),
  ('13','shelter_manager',0), ('21','dispatcher',0)
) AS v(n, r, a);

INSERT INTO public.organisations(id, code, name)
VALUES ('43100000-0000-4000-8000-0000000000a1','RQF431','RQF-431 Org');
INSERT INTO public.shelters(id, name, latitude, longitude, capacity, organisation_id)
VALUES
  ('43100000-0000-4000-8000-0000000000b1','Shelter A',3,101,100,'43100000-0000-4000-8000-0000000000a1'),
  ('43100000-0000-4000-8000-0000000000b2','Shelter B',3,101,100,'43100000-0000-4000-8000-0000000000a1');
INSERT INTO public.shelter_managers(id, approval_status, organisation_id, shelter_id, is_active)
VALUES
  ('43100000-0000-4000-8000-000000000011','approved','43100000-0000-4000-8000-0000000000a1','43100000-0000-4000-8000-0000000000b1',true),
  ('43100000-0000-4000-8000-000000000012','approved','43100000-0000-4000-8000-0000000000a1','43100000-0000-4000-8000-0000000000b2',true),
  ('43100000-0000-4000-8000-000000000013','pending',null,null,false);
INSERT INTO public.household_codes(resident_id, code)
SELECT ('43100000-0000-4000-8000-0000000000' || n)::uuid, 'HH-431000' || n
FROM unnest(ARRAY['01','02','03','04']) AS n;

SET LOCAL ROLE authenticated;

-- Check in: 84% open, 85% nearly full, 100% full, never over capacity.
SELECT pg_temp.actor('11');
SELECT pg_temp.ok(public.check_in_household('HH-43100001') =
  '{"people_count":84,"current_occupancy":84,"capacity":100,"status":"open"}', '84% is open');
SELECT pg_temp.ok(public.check_in_household('HH-43100002')->>'status' = 'nearly_full', '85% is nearly full');
SELECT pg_temp.denied($q$SELECT public.check_in_household('HH-43100002')$q$, 'already has an active', 'no second check-in');
SELECT pg_temp.denied($q$SELECT public.check_in_household('HH-43100004')$q$, 'capacity would be exceeded', '101% is refused');
SELECT pg_temp.ok(pg_temp.shelter('b1') = '85 nearly_full', 'occupancy stays at 85');
SELECT pg_temp.ok(public.check_in_household('HH-43100003')->>'status' = 'full', '100% is full');
SELECT pg_temp.ok(pg_temp.shelter('b1') = '100 full', 'shelter A is full');
SELECT pg_temp.ok((SELECT shelter_status FROM public.area_need_summary
  WHERE shelter_id = '43100000-0000-4000-8000-0000000000b1') = 'full', 'manager map has the status');

-- Check out lowers it again. Another shelter's manager cannot do it.
SELECT pg_temp.actor('12');
SELECT pg_temp.denied($q$SELECT public.check_out_household('HH-43100003')$q$, 'at another shelter', 'wrong shelter');
SELECT pg_temp.actor('11');
SELECT pg_temp.ok(public.check_out_household(' hh-43100003 ') =
  '{"people_count":15,"current_occupancy":85,"capacity":100,"status":"nearly_full"}', 'check-out lowers it');
SELECT pg_temp.denied($q$SELECT public.check_out_household('HH-43100003')$q$, 'not checked in', 'no second check-out');
SELECT pg_temp.ok(public.check_out_household('HH-43100002')->>'status' = 'open', 'back to open');
SELECT pg_temp.ok(public.check_out_household('HH-43100001')->>'current_occupancy' = '0', 'back to 0');
SELECT pg_temp.ok((public.check_in_household('HH-43100002')->>'current_occupancy')::int = 1, 'can come back');

-- Only an approved manager.
SELECT pg_temp.actor('13');
SELECT pg_temp.denied($q$SELECT public.check_in_household('HH-43100001')$q$, 'not authorised', 'pending manager check-in');
SELECT pg_temp.denied($q$SELECT public.check_out_household('HH-43100002')$q$, 'not authorised', 'pending manager check-out');
SELECT pg_temp.denied($q$SELECT public.broadcast_urgent_need('medical')$q$, 'not authorised', 'pending manager broadcast');
SELECT pg_temp.actor('01');
SELECT pg_temp.denied($q$SELECT public.check_out_household('HH-43100002')$q$, 'not authorised', 'resident check-out');

-- Urgent need: the manager sends, responders read, others cannot.
SELECT pg_temp.actor('11');
SELECT pg_temp.ok(public.broadcast_urgent_need('medical', 3, ' Insulin ') IS NOT NULL, 'broadcast works');
SELECT pg_temp.denied($q$SELECT public.broadcast_urgent_need('pizza')$q$, 'need_type', 'unknown need type');
SELECT pg_temp.denied($q$INSERT INTO public.urgent_needs(shelter_name) VALUES ('x')$q$, 'permission denied', 'no direct insert');
SELECT pg_temp.actor('21');
SELECT pg_temp.ok((SELECT shelter_name || details || people_count FROM public.urgent_needs
  WHERE created_by = '43100000-0000-4000-8000-000000000011') = 'Shelter AInsulin3', 'Command reads it');
SELECT pg_temp.actor('12');
SELECT pg_temp.ok((SELECT count(*) FROM public.urgent_needs) = 0, 'other shelter cannot read it');
SELECT pg_temp.actor('01');
SELECT pg_temp.ok((SELECT count(*) FROM public.urgent_needs) = 0, 'resident cannot read it');

RESET ROLE;

-- Closed stays closed. Capacity changes and direct SQL follow the same rules.
UPDATE public.shelters SET status = 'closed' WHERE id = '43100000-0000-4000-8000-0000000000b1';
UPDATE public.checkins SET checked_out_at = now() WHERE shelter_id = '43100000-0000-4000-8000-0000000000b1' AND checked_out_at IS NULL;
SELECT pg_temp.ok(pg_temp.shelter('b1') = '0 closed', 'closed stays closed');
UPDATE public.shelters SET status = 'open', current_occupancy = 17, capacity = 20 WHERE id = '43100000-0000-4000-8000-0000000000b1';
SELECT pg_temp.ok(pg_temp.shelter('b1') = '17 nearly_full', 'a new capacity changes the status');

SET LOCAL ROLE anon;
SELECT pg_temp.denied($q$SELECT public.check_in_household('HH-43100001')$q$, 'permission denied', 'signed-out check-in');
SELECT pg_temp.denied($q$SELECT * FROM public.urgent_needs$q$, 'permission denied', 'signed-out read');
RESET ROLE;

ROLLBACK;
SELECT 'RQF-431 occupancy checks passed' AS result;
