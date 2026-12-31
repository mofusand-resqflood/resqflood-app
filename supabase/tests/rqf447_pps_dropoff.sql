-- RQF-447: PPS drop-off rules.
-- Run on a LOCAL database after `supabase db reset`:
--   psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/rqf447_pps_dropoff.sql
-- Everything is rolled back at the end. Not for the hosted database.
BEGIN;

CREATE FUNCTION pg_temp.ok(value boolean, label text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF value IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %', label; END IF;
END $$;

CREATE FUNCTION pg_temp.id(n text) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('44700000-0000-4000-8000-0000000000' || n)::uuid $$;

CREATE FUNCTION pg_temp.actor(n text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', pg_temp.id(n)::text, true);
  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub', pg_temp.id(n), 'role', 'authenticated')::text, true);
END $$;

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

CREATE FUNCTION pg_temp.shelter(n text)
RETURNS text LANGUAGE sql SECURITY DEFINER AS $$
  SELECT current_occupancy || ' ' || status FROM public.shelters
  WHERE id = ('44700000-0000-4000-8000-0000000000' || n)::uuid
$$;

-- 01-04 residents (04 has no household details), 11 manager of A,
-- 12 manager of B, 21 and 22 responders, 23 responder waiting for approval.
INSERT INTO auth.users(id, aud, role, created_at, updated_at)
SELECT pg_temp.id(n), 'authenticated', 'authenticated', now(), now()
FROM unnest(ARRAY['01','02','03','04','11','12','21','22','23']) AS n;

INSERT INTO public.profiles(id, role, full_name, adults, is_active, approval_status)
SELECT pg_temp.id(n), r, n, a, true, s
FROM (VALUES
  ('01','resident',4,'approved'), ('02','resident',8,'approved'),
  ('03','resident',2,'approved'), ('04','resident',0,'approved'),
  ('11','shelter_manager',0,'approved'), ('12','shelter_manager',0,'approved'),
  ('21','first_responder',0,'approved'), ('22','first_responder',0,'approved'),
  ('23','first_responder',0,'pending')
) AS v(n, r, a, s);

INSERT INTO public.organisations(id, code, name)
VALUES (pg_temp.id('a1'), 'RQF447', 'RQF-447 Org');
INSERT INTO public.shelters(id, name, latitude, longitude, capacity, organisation_id)
VALUES
  (pg_temp.id('b1'), 'PPS A', 3, 101, 10, pg_temp.id('a1')),
  (pg_temp.id('b2'), 'PPS B', 3, 101, 10, pg_temp.id('a1')),
  (pg_temp.id('b3'), 'PPS C', 3, 101, 10, null);
INSERT INTO public.shelter_managers(id, approval_status, organisation_id, shelter_id, is_active)
VALUES
  (pg_temp.id('11'), 'approved', pg_temp.id('a1'), pg_temp.id('b1'), true),
  (pg_temp.id('12'), 'approved', pg_temp.id('a1'), pg_temp.id('b2'), true);
INSERT INTO public.household_codes(resident_id, code)
SELECT pg_temp.id(n), 'HH-447000' || n FROM unnest(ARRAY['01','02','03','04']) AS n;

INSERT INTO public.requests(id, resident_id, status, people_count, assigned_responder_id)
VALUES (pg_temp.id('c1'), pg_temp.id('01'), 'on_scene', 5, pg_temp.id('21'));
INSERT INTO public.cases(id, case_ref, title, priority, status)
SELECT pg_temp.id(n), 'RQF447-' || n, 'Test', 'P1', 'transporting'
FROM unnest(ARRAY['d1','d2','d3','d4','d5','d6','d7']) AS n;

SET LOCAL ROLE authenticated;

-- Who and when.
SELECT pg_temp.actor('21');
SELECT pg_temp.denied($q$SELECT public.confirm_pps_dropoff(pg_temp.id('b1'), pg_temp.id('c1'))$q$, 'Transporting to PPS', 'not transporting yet');
UPDATE public.requests SET status = 'transporting' WHERE id = pg_temp.id('c1');
SELECT pg_temp.denied($q$SELECT public.confirm_pps_dropoff(pg_temp.id('b1'))$q$, 'one mission', 'no mission');
SELECT pg_temp.denied($q$SELECT public.confirm_pps_dropoff(pg_temp.id('b9'), pg_temp.id('c1'))$q$, 'PPS was not found', 'unknown PPS');
SELECT pg_temp.denied($q$SELECT public.confirm_pps_dropoff(pg_temp.id('b1'), pg_temp.id('c1'), null, 'HH-99999999')$q$, 'No household', 'unknown household');
SELECT pg_temp.actor('22');
SELECT pg_temp.denied($q$SELECT public.confirm_pps_dropoff(pg_temp.id('b1'), pg_temp.id('c1'))$q$, 'not assigned to you', 'another responder');
SELECT pg_temp.actor('23');
SELECT pg_temp.denied($q$SELECT public.confirm_pps_dropoff(pg_temp.id('b1'), null, pg_temp.id('d1'))$q$, 'Only approved', 'pending responder');
SELECT pg_temp.actor('01');
SELECT pg_temp.denied($q$SELECT public.confirm_pps_dropoff(pg_temp.id('b1'), pg_temp.id('c1'))$q$, 'not assigned to you', 'resident');

-- A resident cannot block the drop-off with a fake row.
INSERT INTO public.case_updates(request_id, note, update_type)
VALUES (pg_temp.id('c1'), 'fake', 'pps_dropoff');

-- Scanned: checked in, logged and counted once, also when it is sent again.
SELECT pg_temp.actor('21');
SELECT pg_temp.ok(public.confirm_pps_dropoff(pg_temp.id('b1'), pg_temp.id('c1'), null, ' hh-44700001 ')
  @> '{"result":"checked_in","people_count":4,"manager_notified":true,"shelter_name":"PPS A"}', 'scan checks in');
SELECT pg_temp.ok(public.confirm_pps_dropoff(pg_temp.id('b2'), pg_temp.id('c1'), null, 'HH-44700001')
  @> '{"result":"checked_in","people_count":4,"shelter_name":"PPS A"}', 'retry returns the saved one');
SELECT pg_temp.ok(pg_temp.shelter('b1') = '4 open', 'occupancy counted once');
SELECT pg_temp.ok(pg_temp.shelter('b2') = '0 open', 'other PPS not changed');
SELECT pg_temp.ok((SELECT count(*) = 1 AND bool_and(dropped_off_at IS NOT NULL
    AND destination_shelter_id = pg_temp.id('b1')) FROM public.case_updates
  WHERE request_id = pg_temp.id('c1') AND status = 'transporting'), 'case_updates has time and PPS');
SELECT pg_temp.ok((SELECT count(*) FROM public.arrival_logs) = 0, 'responders cannot read arrival logs');

-- Cases: not scanned, same household again, another PPS, full, no details.
SELECT pg_temp.ok(public.confirm_pps_dropoff(pg_temp.id('b1'), null, pg_temp.id('d1'))
  @> '{"result":"not_scanned"}', 'no scan');
SELECT pg_temp.ok(pg_temp.shelter('b1') = '4 open', 'no scan does not change occupancy');
SELECT pg_temp.ok(public.confirm_pps_dropoff(pg_temp.id('b1'), null, pg_temp.id('d2'), 'HH-44700001')
  @> '{"result":"already_here"}', 'already here');
SELECT pg_temp.ok(public.confirm_pps_dropoff(pg_temp.id('b2'), null, pg_temp.id('d3'), 'HH-44700001')
  @> '{"result":"at_another_pps"}', 'at another PPS');
SELECT pg_temp.ok(public.confirm_pps_dropoff(pg_temp.id('b1'), null, pg_temp.id('d4'), 'HH-44700002')
  @> '{"result":"shelter_full","people_count":8}', 'over capacity is not checked in');
SELECT pg_temp.ok(public.confirm_pps_dropoff(pg_temp.id('b1'), null, pg_temp.id('d5'), 'HH-44700004')
  @> '{"result":"details_missing"}', 'no household details');
SELECT pg_temp.ok(pg_temp.shelter('b1') = '4 open', 'occupancy still right');
SELECT pg_temp.denied($q$SELECT public.confirm_pps_dropoff(pg_temp.id('b3'), null, pg_temp.id('d6'), 'HH-44700003')$q$, 'Remove the scan', 'PPS without manager organisation');
SELECT pg_temp.ok(public.confirm_pps_dropoff(pg_temp.id('b3'), null, pg_temp.id('d6'))
  @> '{"manager_notified":false}', 'nobody to notify');

RESET ROLE;
UPDATE public.shelters SET status = 'closed' WHERE id = pg_temp.id('b2');
SET LOCAL ROLE authenticated;
SELECT pg_temp.ok(public.confirm_pps_dropoff(pg_temp.id('b2'), null, pg_temp.id('d7'), 'HH-44700003')
  @> '{"result":"shelter_closed"}', 'closed PPS');

-- Only the manager of that PPS sees the arrivals, and can check them out.
SELECT pg_temp.actor('11');
SELECT pg_temp.ok((SELECT count(*) FROM public.arrival_logs WHERE source = 'responder') = 5, 'manager A sees A');
SELECT pg_temp.denied($q$SELECT public.check_in_household('HH-44700001')$q$, 'already has an active', 'manager cannot count them twice');
SELECT pg_temp.ok(public.check_out_household('HH-44700001')->>'current_occupancy' = '0', 'manager checks them out');
SELECT pg_temp.actor('12');
SELECT pg_temp.ok((SELECT count(*) FROM public.arrival_logs) = 2, 'manager B sees B');
SELECT pg_temp.actor('01');
SELECT pg_temp.ok((SELECT count(*) FROM public.arrival_logs) = 0, 'resident sees none');

RESET ROLE;
SELECT 'RQF-447: all checks passed' AS result;
ROLLBACK;
