-- RQF-298: two resident test users. Resident A must not read or change
-- resident B's rows, must not change their own role, and may only create a
-- pending blocked road report.
-- Run on a LOCAL database after `supabase db reset`:
--   psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/resident_rls_two_users.sql
-- Everything is rolled back at the end. Not for the hosted database.
BEGIN;

CREATE TEMP TABLE rqf298_checks(label text NOT NULL);
GRANT INSERT, SELECT ON rqf298_checks TO authenticated;

CREATE FUNCTION pg_temp.ok(value boolean, label text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF value IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'FAIL: %', label;
  END IF;
  INSERT INTO rqf298_checks VALUES (label);
END
$$;

CREATE FUNCTION pg_temp.actor(id uuid)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', id::text, true);
  PERFORM set_config(
    'request.jwt.claims',
    jsonb_build_object('sub', id, 'role', 'authenticated')::text,
    true
  );
END
$$;

-- Test identities (rolled back at the end).
INSERT INTO auth.users(id, aud, role, email, created_at, updated_at) VALUES
  ('29800000-0000-4000-8000-000000000001', 'authenticated', 'authenticated',
   'rqf298-a@example.invalid', now(), now()),
  ('29800000-0000-4000-8000-000000000002', 'authenticated', 'authenticated',
   'rqf298-b@example.invalid', now(), now());

INSERT INTO public.profiles(id, role, full_name, phone, address) VALUES
  ('29800000-0000-4000-8000-000000000001', 'resident', 'Resident A',
   '+60129800001', 'Address A, Johor Bahru'),
  ('29800000-0000-4000-8000-000000000002', 'resident', 'Resident B',
   '+60129800002', 'Address B, Johor Bahru');

INSERT INTO public.requests(id, resident_id, status, description) VALUES
  ('29800000-0000-4000-8000-0000000000a1',
   '29800000-0000-4000-8000-000000000001', 'pending', 'request of A'),
  ('29800000-0000-4000-8000-0000000000b1',
   '29800000-0000-4000-8000-000000000002', 'pending', 'request of B');

SET LOCAL ROLE authenticated;

-- ===== Resident A =====
SELECT pg_temp.actor('29800000-0000-4000-8000-000000000001');

SELECT pg_temp.ok(
  (SELECT count(*) = 1 FROM public.profiles),
  'A sees exactly one profile (own)'
);
SELECT pg_temp.ok(
  (SELECT count(*) = 0 FROM public.profiles
   WHERE id = '29800000-0000-4000-8000-000000000002'),
  'A cannot read B profile'
);
SELECT pg_temp.ok(
  (SELECT count(*) = 1 FROM public.requests),
  'A sees exactly one request (own)'
);
SELECT pg_temp.ok(
  (SELECT count(*) = 0 FROM public.requests
   WHERE resident_id = '29800000-0000-4000-8000-000000000002'),
  'A cannot read B requests'
);

-- A updates own profile.
UPDATE public.profiles SET full_name = 'Resident A edited'
WHERE id = '29800000-0000-4000-8000-000000000001';
SELECT pg_temp.ok(
  (SELECT full_name = 'Resident A edited' FROM public.profiles
   WHERE id = '29800000-0000-4000-8000-000000000001'),
  'A can update own profile'
);

-- A updates B profile: no row is changed.
UPDATE public.profiles SET full_name = 'hacked'
WHERE id = '29800000-0000-4000-8000-000000000002';

-- A cannot change own role (no UPDATE right on the role column).
DO $$
BEGIN
  BEGIN
    UPDATE public.profiles SET role = 'first_responder'
    WHERE id = '29800000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'FAIL: A changed own role';
  EXCEPTION WHEN insufficient_privilege THEN
    PERFORM pg_temp.ok(true, 'A cannot change own role');
  END;
END
$$;

-- A cancels own request, cannot cancel B request.
UPDATE public.requests SET status = 'cancelled'
WHERE id = '29800000-0000-4000-8000-0000000000b1';

UPDATE public.requests SET status = 'cancelled'
WHERE id = '29800000-0000-4000-8000-0000000000a1';

SELECT pg_temp.ok(
  (SELECT status = 'cancelled' FROM public.requests
   WHERE id = '29800000-0000-4000-8000-0000000000a1'),
  'A can cancel own request'
);

-- Blocked road: pending is allowed, verified is refused.
INSERT INTO public.blocked_roads(reporter_id, road_name, latitude, longitude, status)
VALUES ('29800000-0000-4000-8000-000000000001', 'Jalan Test A', 1.5, 103.7,
        'pending');
SELECT pg_temp.ok(true, 'A can insert a pending blocked road');

DO $$
BEGIN
  BEGIN
    INSERT INTO public.blocked_roads(reporter_id, road_name, latitude, longitude, status)
    VALUES ('29800000-0000-4000-8000-000000000001', 'Jalan Fake', 1.5, 103.7,
            'verified');
    RAISE EXCEPTION 'FAIL: A inserted a verified blocked road';
  EXCEPTION WHEN insufficient_privilege THEN
    PERFORM pg_temp.ok(true, 'A cannot insert a verified blocked road');
  END;
END
$$;

-- ===== Resident B: A changes did not touch B =====
SELECT pg_temp.actor('29800000-0000-4000-8000-000000000002');

SELECT pg_temp.ok(
  (SELECT full_name = 'Resident B' FROM public.profiles
   WHERE id = '29800000-0000-4000-8000-000000000002'),
  'B profile was not changed by A'
);
SELECT pg_temp.ok(
  (SELECT status = 'pending' FROM public.requests
   WHERE id = '29800000-0000-4000-8000-0000000000b1'),
  'B request was not cancelled by A'
);
SELECT pg_temp.ok(
  (SELECT count(*) = 0 FROM public.requests
   WHERE resident_id = '29800000-0000-4000-8000-000000000001'),
  'B cannot read A requests'
);

RESET ROLE;

SELECT label FROM rqf298_checks ORDER BY label;
SELECT count(*) AS passed_assertions FROM rqf298_checks;

ROLLBACK;
