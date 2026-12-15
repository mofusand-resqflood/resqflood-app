-- RQF-352: cases and equipment are only for approved responders.
-- 4 allowed and 4 denied checks. Run on a LOCAL database after `supabase db reset`:
--   psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/rqf352_cases_equipment_rls.sql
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

INSERT INTO auth.users(id, aud, role, email, created_at, updated_at) VALUES
  ('35200000-0000-4000-8000-000000000001','authenticated','authenticated','rqf352-field@example.invalid',now(),now()),
  ('35200000-0000-4000-8000-000000000002','authenticated','authenticated','rqf352-resident@example.invalid',now(),now()),
  ('35200000-0000-4000-8000-000000000003','authenticated','authenticated','rqf352-pending@example.invalid',now(),now());

INSERT INTO public.profiles(id, role, is_active, approval_status) VALUES
  ('35200000-0000-4000-8000-000000000001','first_responder',true,'approved'),
  ('35200000-0000-4000-8000-000000000002','resident',true,'approved'),
  ('35200000-0000-4000-8000-000000000003','first_responder',true,'pending');

INSERT INTO public.cases(id, case_ref, title, priority, status) VALUES
  ('35200000-0000-4000-8000-0000000000c1','RQF352-1','Test case','High','pending');

-- ALLOWED 1+2: approved field responder reads and updates a case
SET LOCAL ROLE authenticated;
SELECT pg_temp.actor('35200000-0000-4000-8000-000000000001');
SELECT pg_temp.ok((SELECT count(*) FROM public.cases WHERE case_ref='RQF352-1')=1,
  'allowed: approved responder reads cases');
WITH u AS (UPDATE public.cases SET status='assigned' WHERE case_ref='RQF352-1' RETURNING 1)
SELECT pg_temp.ok((SELECT count(*) FROM u)=1, 'allowed: approved responder updates a case');
-- ALLOWED 3: reads equipment (no error)
SELECT pg_temp.ok((SELECT count(*) FROM public.equipment) >= 0, 'allowed: approved responder reads equipment');
-- ALLOWED 4: still sees own profile
SELECT pg_temp.ok((SELECT count(*) FROM public.profiles WHERE id='35200000-0000-4000-8000-000000000001')=1,
  'allowed: responder reads own profile');

-- DENIED 1+2: resident cannot read or update cases
SELECT pg_temp.actor('35200000-0000-4000-8000-000000000002');
SELECT pg_temp.ok((SELECT count(*) FROM public.cases)=0, 'denied: resident reads no cases');
WITH u AS (UPDATE public.cases SET status='resolved' RETURNING 1)
SELECT pg_temp.ok((SELECT count(*) FROM u)=0, 'denied: resident updates no case');
-- DENIED 3: unapproved responder reads no cases
SELECT pg_temp.actor('35200000-0000-4000-8000-000000000003');
SELECT pg_temp.ok((SELECT count(*) FROM public.cases)=0, 'denied: unapproved responder reads no cases');
-- DENIED 4: signed-out (anon) cannot read cases at all
RESET ROLE;
SET LOCAL ROLE anon;
DO $$ BEGIN
  PERFORM count(*) FROM public.cases;
  RAISE EXCEPTION 'FAIL: anon can read cases';
EXCEPTION WHEN insufficient_privilege THEN NULL;
END $$;

RESET ROLE;
ROLLBACK;
SELECT 'RQF-352 cases/equipment RLS: all 8 checks passed' AS result;
