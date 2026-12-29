-- RQF-450: idempotency keys for check-in, check-out and proof of delivery.
-- Run on a LOCAL database after `supabase db reset`:
--   psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/rqf450_idempotency_keys.sql
-- Everything is rolled back at the end. Not for the hosted database.
BEGIN;

CREATE FUNCTION pg_temp.ok(value boolean, label text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF value IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %', label; END IF;
END $$;

CREATE FUNCTION pg_temp.actor(n text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE id text := '45000000-0000-4000-8000-0000000000' || n;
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

-- "occupancy / check-in rows / proofs / deliveries" of shelter A.
CREATE FUNCTION pg_temp.counts()
RETURNS text LANGUAGE sql SECURITY DEFINER AS $$
  SELECT concat_ws('/',
    (SELECT current_occupancy FROM public.shelters
     WHERE id = '45000000-0000-4000-8000-0000000000b1'),
    (SELECT count(*) FROM public.checkins
     WHERE shelter_id = '45000000-0000-4000-8000-0000000000b1'),
    (SELECT count(*) FROM public.proof_of_delivery
     WHERE convoy_id = '45000000-0000-4000-8000-0000000000c1'),
    (SELECT count(*) FROM public.deliveries
     WHERE convoy_id = '45000000-0000-4000-8000-0000000000c1'))
$$;

-- 01 and 02 residents (2 and 9 people), 11 and 12 managers of A.
INSERT INTO auth.users(id, aud, role, created_at, updated_at)
SELECT ('45000000-0000-4000-8000-0000000000' || n)::uuid,
       'authenticated', 'authenticated', now(), now()
FROM unnest(ARRAY['01','02','11','12']) AS n;

INSERT INTO public.profiles(id, role, full_name, adults, is_active, approval_status)
SELECT ('45000000-0000-4000-8000-0000000000' || n)::uuid, r, n, a, true, 'approved'
FROM (VALUES
  ('01','resident',2), ('02','resident',9),
  ('11','shelter_manager',0), ('12','shelter_manager',0)
) AS v(n, r, a);

INSERT INTO public.organisations(id, code, name)
VALUES ('45000000-0000-4000-8000-0000000000a1','RQF450','RQF-450 Org');
INSERT INTO public.shelters(id, name, latitude, longitude, capacity, organisation_id)
VALUES ('45000000-0000-4000-8000-0000000000b1','Shelter A',3,101,10,'45000000-0000-4000-8000-0000000000a1');
INSERT INTO public.shelter_managers(id, approval_status, organisation_id, shelter_id, is_active)
SELECT ('45000000-0000-4000-8000-0000000000' || n)::uuid, 'approved',
       '45000000-0000-4000-8000-0000000000a1',
       '45000000-0000-4000-8000-0000000000b1', true
FROM unnest(ARRAY['11','12']) AS n;
INSERT INTO public.household_codes(resident_id, code)
SELECT ('45000000-0000-4000-8000-0000000000' || n)::uuid, 'HH-450000' || n
FROM unnest(ARRAY['01','02']) AS n;

-- A convoy that is ready for its proof of delivery.
INSERT INTO public.convoys(id, organisation_id, shelter_id, code, status, created_by)
VALUES ('45000000-0000-4000-8000-0000000000c1',
        '45000000-0000-4000-8000-0000000000a1',
        '45000000-0000-4000-8000-0000000000b1', 'RQF450-1', 'en_route',
        '45000000-0000-4000-8000-000000000011');
INSERT INTO public.convoy_cargo(convoy_id, item_name, unit, expected_quantity, received_quantity, is_checked)
VALUES ('45000000-0000-4000-8000-0000000000c1', 'Water', 'bottles', 10, 10, true);
INSERT INTO public.convoy_unloading_checklists(convoy_id, is_complete)
VALUES ('45000000-0000-4000-8000-0000000000c1', true);
INSERT INTO storage.objects(bucket_id, name)
VALUES
  ('proof-of-delivery', '45000000-0000-4000-8000-0000000000c1/k_photo.jpg'),
  ('proof-of-delivery', '45000000-0000-4000-8000-0000000000c1/k_signature.png');

SET LOCAL ROLE authenticated;
SELECT pg_temp.actor('11');

-- Check-in: the same key gives the same answer and changes nothing.
CREATE TEMP TABLE answer AS
SELECT public.check_in_household('HH-45000001',
  '45000000-0000-4000-8000-0000000000f1') AS first;
SELECT pg_temp.ok(pg_temp.counts() = '2/1/0/0', 'checked in once');
SELECT pg_temp.ok(public.check_in_household('HH-45000001',
  '45000000-0000-4000-8000-0000000000f1') = (SELECT first FROM answer),
  'the retry gets the first answer');
SELECT pg_temp.ok(pg_temp.counts() = '2/1/0/0', 'the retry saves nothing');

-- A new key is a new action, so the normal rules answer.
SELECT pg_temp.denied($q$SELECT public.check_in_household('HH-45000001',
  '45000000-0000-4000-8000-0000000000f2')$q$, 'already has an active', 'a second check-in');

-- A key cannot be used for something else.
SELECT pg_temp.denied($q$SELECT public.check_in_household('HH-45000002',
  '45000000-0000-4000-8000-0000000000f1')$q$, 'another action', 'key of another household');
SELECT pg_temp.denied($q$SELECT public.check_out_household('HH-45000001',
  '45000000-0000-4000-8000-0000000000f1')$q$, 'another action', 'key of a check-in');

-- A refused check-in does not use up its key.
SELECT pg_temp.denied($q$SELECT public.check_in_household('HH-45000002',
  '45000000-0000-4000-8000-0000000000f3')$q$, 'capacity would be exceeded', 'too many people');

-- Check-out: twice with one key, then the refused household fits.
SELECT public.check_out_household('HH-45000001', '45000000-0000-4000-8000-0000000000f4');
SELECT public.check_out_household('HH-45000001', '45000000-0000-4000-8000-0000000000f4');
SELECT pg_temp.ok(pg_temp.counts() = '0/1/0/0', 'checked out once');
SELECT public.check_in_household('HH-45000002', '45000000-0000-4000-8000-0000000000f3');
SELECT pg_temp.ok(pg_temp.counts() = '9/2/0/0', 'the refused key works later');

-- Every user has their own keys.
SELECT pg_temp.actor('12');
SELECT public.check_out_household('HH-45000002', '45000000-0000-4000-8000-0000000000f3');
SELECT pg_temp.ok(pg_temp.counts() = '0/2/0/0', 'the same key of another user');

-- Older app versions without a key still work.
SELECT public.check_in_household('HH-45000001');
SELECT pg_temp.ok(pg_temp.counts() = '2/3/0/0', 'check-in without a key');

-- Proof of delivery: one proof and one delivery, also after a retry.
SELECT pg_temp.actor('11');
DO $$
BEGIN
  FOR i IN 1..2 LOOP
    PERFORM public.complete_delivery(
      p_convoy_id => '45000000-0000-4000-8000-0000000000c1',
      p_received_by => 'Aiman',
      p_photo_path => '45000000-0000-4000-8000-0000000000c1/k_photo.jpg',
      p_signature_path => '45000000-0000-4000-8000-0000000000c1/k_signature.png',
      p_aid_pledge_id => null,
      p_notes => null,
      p_idempotency_key => '45000000-0000-4000-8000-0000000000f5');
  END LOOP;
END $$;
SELECT pg_temp.ok(pg_temp.counts() = '2/3/1/1', 'delivered once');
SELECT pg_temp.denied($q$SELECT public.complete_delivery(
  '45000000-0000-4000-8000-0000000000c1', 'Nurul',
  '45000000-0000-4000-8000-0000000000c1/k_photo.jpg',
  '45000000-0000-4000-8000-0000000000c1/k_signature.png', null, null,
  '45000000-0000-4000-8000-0000000000f6')$q$,
  'already been completed', 'a changed form after delivery');

-- The key table is private, and signed-out users have no access.
SELECT pg_temp.denied('SELECT * FROM private.idempotency_keys',
  'permission denied', 'reading the keys');
SELECT pg_temp.denied($q$SELECT private.claim_idempotency_key(
  '45000000-0000-4000-8000-0000000000f7', 'x')$q$,
  'permission denied', 'claiming a key directly');
SET LOCAL ROLE anon;
SELECT pg_temp.denied($q$SELECT public.check_in_household('HH-45000001',
  '45000000-0000-4000-8000-0000000000f8')$q$, 'permission denied', 'signed out');

ROLLBACK;
SELECT 'RQF-450: all checks passed' AS result;
