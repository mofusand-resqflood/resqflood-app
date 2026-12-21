-- RQF-362: case_updates is not open to signed-out users or to residents.
-- 4 allowed and 4 denied checks. Run on a LOCAL database after `supabase db reset`:
--   psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/rqf362_case_updates_rls.sql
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

-- 1 approved field responder, 2 resident A, 3 resident B, 4 unapproved responder.
INSERT INTO auth.users(id, aud, role, email, created_at, updated_at) VALUES
  ('36200000-0000-4000-8000-000000000001','authenticated','authenticated','rqf362-field@example.invalid',now(),now()),
  ('36200000-0000-4000-8000-000000000002','authenticated','authenticated','rqf362-res-a@example.invalid',now(),now()),
  ('36200000-0000-4000-8000-000000000003','authenticated','authenticated','rqf362-res-b@example.invalid',now(),now()),
  ('36200000-0000-4000-8000-000000000004','authenticated','authenticated','rqf362-pending@example.invalid',now(),now());

INSERT INTO public.profiles(id, role, is_active, approval_status) VALUES
  ('36200000-0000-4000-8000-000000000001','field_responder',true,'approved'),
  ('36200000-0000-4000-8000-000000000002','resident',true,'approved'),
  ('36200000-0000-4000-8000-000000000003','resident',true,'approved'),
  ('36200000-0000-4000-8000-000000000004','first_responder',true,'pending');

INSERT INTO public.cases(id, case_ref, title, priority, status) VALUES
  ('36200000-0000-4000-8000-0000000000c1','RQF362-1','Test case','High','pending');
INSERT INTO public.requests(id, resident_id, status) VALUES
  ('36200000-0000-4000-8000-0000000002a1','36200000-0000-4000-8000-000000000002','pending');

-- Rows made by the service (service role) that the checks read.
INSERT INTO public.case_updates(id, case_id, message, update_type, status) VALUES
  ('36200000-0000-4000-8000-0000000003a1','36200000-0000-4000-8000-0000000000c1','seed timeline row','status','pending');
INSERT INTO public.case_updates(id, request_id, author_id, note) VALUES
  ('36200000-0000-4000-8000-0000000003a2','36200000-0000-4000-8000-0000000002a1','36200000-0000-4000-8000-000000000002','seed resident note');

-- ALLOWED 1+2: approved responder reads the case timeline and adds an entry as themselves
SET LOCAL ROLE authenticated;
SELECT pg_temp.actor('36200000-0000-4000-8000-000000000001');
SELECT pg_temp.ok((SELECT count(*) FROM public.case_updates WHERE case_id='36200000-0000-4000-8000-0000000000c1')=1,
  'allowed 1: approved responder reads the case timeline');
WITH i AS (INSERT INTO public.case_updates(case_id, message, update_type, status, actor_name, actor_role)
           VALUES ('36200000-0000-4000-8000-0000000000c1','on the way','status','assigned','Test','first_responder')
           RETURNING 1)
SELECT pg_temp.ok((SELECT count(*) FROM i)=1, 'allowed 2: approved responder adds a timeline entry');
-- ALLOWED 3: resident A reads own request update
SELECT pg_temp.actor('36200000-0000-4000-8000-000000000002');
SELECT pg_temp.ok((SELECT count(*) FROM public.case_updates WHERE request_id='36200000-0000-4000-8000-0000000002a1')=1,
  'allowed 3: resident reads own request update');
-- ALLOWED 4: resident A adds a note on own request
WITH i AS (INSERT INTO public.case_updates(request_id, status, note)
           VALUES ('36200000-0000-4000-8000-0000000002a1', NULL, 'water rising') RETURNING 1)
SELECT pg_temp.ok((SELECT count(*) FROM i)=1, 'allowed 4: resident adds a note on own request');

-- DENIED 1: resident B cannot read resident A's update, and sees no case timeline
SELECT pg_temp.actor('36200000-0000-4000-8000-000000000003');
SELECT pg_temp.ok((SELECT count(*) FROM public.case_updates)=0, 'denied 1: another resident reads no updates');
-- DENIED 2: resident cannot write a case timeline entry
SELECT pg_temp.denied(
  $$INSERT INTO public.case_updates(case_id, message) VALUES ('36200000-0000-4000-8000-0000000000c1','fake')$$,
  '42501', 'denied 2: resident cannot add a case timeline entry');
-- DENIED 3: unapproved responder reads nothing and cannot write
SELECT pg_temp.actor('36200000-0000-4000-8000-000000000004');
SELECT pg_temp.ok((SELECT count(*) FROM public.case_updates)=0, 'denied 3: unapproved responder reads no updates');
SELECT pg_temp.denied(
  $$INSERT INTO public.case_updates(case_id, message) VALUES ('36200000-0000-4000-8000-0000000000c1','fake')$$,
  '42501', 'denied 3b: unapproved responder cannot write');
-- DENIED 4: signed-out (anon) has no access to the table
RESET ROLE;
SET LOCAL ROLE anon;
SELECT pg_temp.denied($$SELECT count(*) FROM public.case_updates$$, '42501', 'denied 4: anon cannot read case_updates');
SELECT pg_temp.denied(
  $$INSERT INTO public.case_updates(case_id, message) VALUES ('36200000-0000-4000-8000-0000000000c1','fake')$$,
  '42501', 'denied 4b: anon cannot write case_updates');
RESET ROLE;

SELECT 'RQF-362 case_updates RLS: all 4 allowed and 4 denied checks passed' AS result;
ROLLBACK;
