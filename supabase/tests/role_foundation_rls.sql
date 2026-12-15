-- RQF-352: role foundation RLS checks (responder side), written for the
-- baseline schema (profiles, responder_members, requests, teams).
-- 8 allowed and 8 denied cases, using two residents and four responders.
-- Run on a LOCAL database after `supabase db reset`:
--   psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/role_foundation_rls.sql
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

-- Runs a statement and passes only if it is refused with the expected SQLSTATE.
CREATE FUNCTION pg_temp.denied(statement text, expected_state text, label text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE statement;
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE = expected_state THEN RETURN; END IF;
    RAISE EXCEPTION 'FAIL: % (got %: %)', label, SQLSTATE, SQLERRM;
  END;
  RAISE EXCEPTION 'FAIL: % (statement was allowed)', label;
END $$;

-- Test identities. Last digit: 1 dispatcher, 2 team lead, 3 field (assigned),
-- 4 field (not assigned), 5 resident A, 6 resident B, 7 unapproved responder.
INSERT INTO auth.users(id, aud, role, email, created_at, updated_at)
SELECT ('35200000-0000-4000-8000-00000000010' || n)::uuid,
       'authenticated', 'authenticated',
       'rqf352-role-' || n || '@example.invalid', now(), now()
FROM generate_series(1, 7) AS n;

INSERT INTO public.stations(id, name, latitude, longitude, status) VALUES
  ('35200000-0000-4000-8000-0000000001a1', 'RQF352 Station', 3.0, 101.0, 'active');

INSERT INTO public.profiles(id, role, is_active, approval_status, station_id) VALUES
  ('35200000-0000-4000-8000-000000000101','dispatcher',      true,'approved','35200000-0000-4000-8000-0000000001a1'),
  ('35200000-0000-4000-8000-000000000102','team_lead',       true,'approved','35200000-0000-4000-8000-0000000001a1'),
  ('35200000-0000-4000-8000-000000000103','field_responder', true,'approved','35200000-0000-4000-8000-0000000001a1'),
  ('35200000-0000-4000-8000-000000000104','field_responder', true,'approved','35200000-0000-4000-8000-0000000001a1'),
  ('35200000-0000-4000-8000-000000000105','resident',        true,'approved',NULL),
  ('35200000-0000-4000-8000-000000000106','resident',        true,'approved',NULL),
  ('35200000-0000-4000-8000-000000000107','field_responder', true,'pending', '35200000-0000-4000-8000-0000000001a1');

INSERT INTO public.responder_members(id, station_id, member_id, role, pin_salt, pin_hash) VALUES
  ('35200000-0000-4000-8000-000000000103','RQF352','F-1','first_responder',repeat('a',32),repeat('b',64)),
  ('35200000-0000-4000-8000-000000000104','RQF352','F-2','first_responder',repeat('c',32),repeat('d',64));

-- Request 1: resident A, assigned to field responder 3. Request 2: resident B, unassigned.
INSERT INTO public.requests(id, resident_id, status, station_id, assigned_responder_id) VALUES
  ('35200000-0000-4000-8000-0000000002a1','35200000-0000-4000-8000-000000000105','pending','35200000-0000-4000-8000-0000000001a1','35200000-0000-4000-8000-000000000103'),
  ('35200000-0000-4000-8000-0000000002a2','35200000-0000-4000-8000-000000000106','pending','35200000-0000-4000-8000-0000000001a1',NULL);

SET LOCAL ROLE authenticated;

-- ===== ALLOWED (8) =====
SELECT pg_temp.actor('35200000-0000-4000-8000-000000000101');
SELECT pg_temp.ok((SELECT count(*) FROM public.requests WHERE id::text LIKE '35200000%')=2,
  'allowed 1: dispatcher reads all requests');

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000102');
SELECT pg_temp.ok((SELECT count(*) FROM public.requests WHERE id::text LIKE '35200000%')=2,
  'allowed 2: team lead reads requests of their station');

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000103');
SELECT pg_temp.ok((SELECT count(*) FROM public.requests WHERE id::text LIKE '35200000%')=1,
  'allowed 3: field responder reads the request assigned to them');
WITH u AS (UPDATE public.requests SET status='on_the_way'
           WHERE id='35200000-0000-4000-8000-0000000002a1' RETURNING 1)
SELECT pg_temp.ok((SELECT count(*) FROM u)=1,
  'allowed 4: field responder updates the status of their assigned request');
SELECT pg_temp.ok((SELECT count(*) FROM public.responder_members)=1,
  'allowed 5: responder reads only their own responder_members row');
SELECT pg_temp.ok((SELECT count(*) FROM public.profiles WHERE id='35200000-0000-4000-8000-000000000103')=1,
  'allowed 6: responder reads their own profile');

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000105');
SELECT pg_temp.ok((SELECT count(*) FROM public.requests WHERE id::text LIKE '35200000%')=1,
  'allowed 7: resident reads only their own request');
WITH u AS (UPDATE public.requests SET status='cancelled'
           WHERE id='35200000-0000-4000-8000-0000000002a1' RETURNING 1)
SELECT pg_temp.ok((SELECT count(*) FROM u)=1,
  'allowed 8: resident cancels their own request');

-- ===== DENIED (8) =====
SELECT pg_temp.actor('35200000-0000-4000-8000-000000000104');
SELECT pg_temp.ok((SELECT count(*) FROM public.requests WHERE id::text LIKE '35200000%')=0,
  'denied 1: field responder not assigned reads no requests');

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000107');
SELECT pg_temp.ok((SELECT count(*) FROM public.requests WHERE id::text LIKE '35200000%')=0,
  'denied 2: unapproved responder reads no requests');

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000106');
SELECT pg_temp.ok((SELECT count(*) FROM public.requests WHERE id::text LIKE '35200000%')=1
  AND NOT EXISTS (SELECT 1 FROM public.requests WHERE id='35200000-0000-4000-8000-0000000002a1'),
  'denied 3: resident B cannot read resident A request');
WITH u AS (UPDATE public.requests SET status='cancelled'
           WHERE id='35200000-0000-4000-8000-0000000002a1' RETURNING 1)
SELECT pg_temp.ok((SELECT count(*) FROM u)=0,
  'denied 4: resident B cannot cancel resident A request');

-- Nobody can self-register as a responder or promote themselves.
SELECT pg_temp.denied(
  $$INSERT INTO public.profiles(id, role) VALUES ('35200000-0000-4000-8000-0000000009f9','first_responder')$$,
  '42501', 'denied 5: cannot create a first_responder profile');
SELECT pg_temp.denied(
  $$UPDATE public.profiles SET role='dispatcher' WHERE id='35200000-0000-4000-8000-000000000106'$$,
  '42501', 'denied 6: resident cannot change their own role (no column grant)');
SELECT pg_temp.denied(
  $$INSERT INTO public.responder_members(id, station_id, member_id, pin_salt, pin_hash)
    VALUES ('35200000-0000-4000-8000-000000000106','X','Y',repeat('a',32),repeat('b',64))$$,
  '42501', 'denied 7: signed-in user cannot create a responder member');

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000103');
SELECT pg_temp.denied(
  $$SELECT pin_hash FROM public.responder_members$$,
  '42501', 'denied 8: PIN hash is never readable by the app');

RESET ROLE;
ROLLBACK;
SELECT 'role foundation RLS: all 16 checks passed' AS result;
