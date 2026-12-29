-- RQF-341: flooded road rules, votes, duplicate check, figures and import.
-- Run on a LOCAL database after `supabase db reset`:
--   psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/rqf341_flooded_roads.sql
-- Everything is rolled back at the end. Not for the hosted database.
BEGIN;

CREATE FUNCTION pg_temp.ok(value boolean, label text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF value IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %', label; END IF;
END $$;

CREATE FUNCTION pg_temp.actor(n text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE id text := '34100000-0000-4000-8000-0000000000' || n;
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

-- 01-04 residents, 11 shelter manager, 21 responder, 22 responder admin.
INSERT INTO auth.users(id, aud, role, created_at, updated_at)
SELECT ('34100000-0000-4000-8000-0000000000' || n)::uuid,
       'authenticated', 'authenticated', now(), now()
FROM unnest(ARRAY['01','02','03','04','11','21','22']) AS n;

INSERT INTO public.profiles(id, role, full_name, adults, is_active, approval_status)
SELECT ('34100000-0000-4000-8000-0000000000' || n)::uuid, r, n, 1, true, 'approved'
FROM (VALUES
  ('01','resident'), ('02','resident'), ('03','resident'), ('04','resident'),
  ('11','shelter_manager'), ('21','first_responder'), ('22','dispatcher')
) AS v(n, r);

INSERT INTO public.responder_members(id, station_id, member_id, role, is_active, pin_hash, pin_salt)
VALUES ('34100000-0000-4000-8000-000000000022','RQF341','RQF341-ADMIN','admin',true,'x','x');

-- Only this story's roads are counted below.
DELETE FROM public.blocked_roads;
SET LOCAL ROLE authenticated;

-- A resident cannot give a report a better badge or fake votes.
SELECT pg_temp.actor('01');
INSERT INTO public.blocked_roads(
  id, reporter_id, road_name, latitude, longitude, status, passability, depth_tier,
  water_trend, road_category, route_number, detour_note, source_type, external_ref,
  water_receded_votes, needs_recheck, lifecycle_stage)
VALUES (
  '34100000-0000-4000-8000-0000000000e1','34100000-0000-4000-8000-000000000001',
  'Jalan Private Name', 1.5000, 103.6000, 'pending', 'closed_light', 'knee',
  'rising', 'FT', ' ft 3 ', 'Go my way', 'official_jkr', 'FAKE', 99, true, 'reopened');
SELECT pg_temp.ok(source_type = 'resident_pending' AND external_ref IS NULL
  AND water_receded_votes = 0 AND NOT needs_recheck AND detour_note IS NULL
  AND lifecycle_stage = 'active_flood' AND route_number = 'FT 3', 'resident report is cleaned')
FROM public.blocked_roads WHERE id = '34100000-0000-4000-8000-0000000000e1';
SELECT pg_temp.denied(
  $q$INSERT INTO public.blocked_roads(reporter_id, road_name, latitude, longitude, status)
     VALUES ('34100000-0000-4000-8000-000000000001','X',1,103,'verified')$q$,
  'row-level security', 'resident cannot verify');
SELECT pg_temp.denied(
  $q$INSERT INTO public.blocked_roads(reporter_id, road_name, latitude, longitude)
     VALUES (NULL,'X',1,103)$q$,
  'row-level security', 'resident report needs a reporter');

-- Duplicate check: 200 m, and no name of an unverified report.
SELECT pg_temp.actor('02');
SELECT pg_temp.ok(count(*) = 0, 'other pending report is hidden') FROM public.blocked_roads;
SELECT pg_temp.ok(count(*) = 1 AND bool_and(road_name IS NULL AND distance_m BETWEEN 100 AND 125),
  'match about 111 m away, without its name')
FROM public.find_flooded_roads_near(1.5010, 103.6000);
SELECT pg_temp.ok(count(*) = 0, 'no match 222 m away')
FROM public.find_flooded_roads_near(1.5020, 103.6000);

-- Responder verifies, then changes the status.
SELECT pg_temp.actor('21');
SELECT public.verify_blocked_road('34100000-0000-4000-8000-0000000000e1');
SELECT pg_temp.ok(source_type = 'responder_verified' AND status = 'verified', 'badge after verify')
FROM public.blocked_roads WHERE id = '34100000-0000-4000-8000-0000000000e1';
UPDATE public.blocked_roads SET district = ' johor bahru ', detour_note = 'Use FT 1'
WHERE id = '34100000-0000-4000-8000-0000000000e1';
SELECT pg_temp.ok(district = 'Johor Bahru' AND detour_note = 'Use FT 1', 'responder adds metadata')
FROM public.blocked_roads WHERE id = '34100000-0000-4000-8000-0000000000e1';

-- Votes: once per update, three receded votes ask for a re-check.
SELECT pg_temp.actor('02');
SELECT public.vote_flooded_road('34100000-0000-4000-8000-0000000000e1','water_receded',
  (SELECT flood_updated_at FROM public.blocked_roads));
SELECT pg_temp.denied(
  $q$SELECT public.vote_flooded_road('34100000-0000-4000-8000-0000000000e1','still_flooded')$q$,
  'already voted', 'one vote per update');
SELECT pg_temp.denied(
  $q$SELECT public.vote_flooded_road('34100000-0000-4000-8000-0000000000e1','still_flooded', now() - interval '1 day')$q$,
  'was updated', 'vote on an old copy');
SELECT pg_temp.actor('03');
SELECT public.vote_flooded_road('34100000-0000-4000-8000-0000000000e1','water_receded');
SELECT pg_temp.ok(water_receded_votes = 2 AND NOT needs_recheck, 'two votes are not enough')
FROM public.blocked_roads;
SELECT pg_temp.actor('04');
SELECT public.vote_flooded_road('34100000-0000-4000-8000-0000000000e1','water_receded');
SELECT pg_temp.ok(water_receded_votes = 3 AND needs_recheck, 'three votes flag the road')
FROM public.blocked_roads;
SELECT pg_temp.ok(count(*) = 1, 'a resident sees only their own vote') FROM public.road_condition_votes;
SELECT pg_temp.denied(
  $q$INSERT INTO public.road_condition_votes VALUES ('34100000-0000-4000-8000-0000000000e1','34100000-0000-4000-8000-000000000004', now(), 'still_flooded')$q$,
  'permission denied', 'votes only through the function');
SELECT pg_temp.actor('11');
SELECT pg_temp.denied(
  $q$SELECT public.vote_flooded_road('34100000-0000-4000-8000-0000000000e1','still_flooded')$q$,
  'signed-in residents', 'only residents vote');
SELECT pg_temp.ok(count(*) = 1, 'a shelter manager sees the verified road') FROM public.blocked_roads;

-- A responder cannot edit votes. A hazard note is not a road update.
SELECT pg_temp.actor('21');
UPDATE public.blocked_roads SET water_receded_votes = 0, needs_recheck = false, note = 'n';
SELECT pg_temp.ok(water_receded_votes = 3 AND needs_recheck, 'votes stay') FROM public.blocked_roads;

-- Saving the same status again is a re-check: votes start again.
UPDATE public.blocked_roads SET flood_updated_at = now();
SELECT pg_temp.ok(water_receded_votes = 0 AND NOT needs_recheck, 're-check done') FROM public.blocked_roads;
SELECT pg_temp.actor('02');
SELECT public.vote_flooded_road('34100000-0000-4000-8000-0000000000e1','still_flooded');

-- Stages set the times.
SELECT pg_temp.actor('21');
UPDATE public.blocked_roads SET passability = 'passable';
SELECT pg_temp.ok(lifecycle_stage = 'receding' AND receded_at IS NOT NULL AND reopened_at IS NULL,
  'passable means receding') FROM public.blocked_roads;
UPDATE public.blocked_roads SET lifecycle_stage = 'reopened';
SELECT pg_temp.ok(reopened_at >= receded_at AND receded_at >= flooded_at, 'reopened time')
FROM public.blocked_roads;
UPDATE public.blocked_roads SET lifecycle_stage = 'active_flood', passability = 'closed_all';
SELECT pg_temp.ok(reopened_at IS NULL AND receded_at IS NULL, 'flooded again') FROM public.blocked_roads;

-- Import: admin only, flood only, no duplicates.
SELECT pg_temp.denied($q$SELECT public.import_jkr_flood_roads('[]')$q$, 'active admin', 'responder cannot import');
SELECT pg_temp.actor('22');
SELECT pg_temp.denied(
  $q$SELECT public.import_jkr_flood_roads('[{"incident_type":"landslide","external_ref":"L1","road_name":"X","passability":"closed_all","latitude":1,"longitude":103}]')$q$,
  'Only flood', 'non-flood row refused');
CREATE TEMP TABLE feed AS SELECT '[
  {"incident_type":"flood","external_ref":"JKR-1","road_name":"Jalan Skudai","passability":"closed_all",
   "latitude":1.53,"longitude":103.66,"road_category":"FT","route_number":"FT 001","district":"JOHOR BAHRU",
   "depth_tier":"waist","water_depth_cm":80,"water_trend":"rising","lifecycle_stage":"active_flood",
   "detour_note":"Use FT 5","flooded_length_m":600},
  {"incident_type":"flood","external_ref":"JKR-2","road_name":"Jalan Kulai","passability":"passable",
   "latitude":1.66,"longitude":103.60,"road_category":"J","route_number":"J 46","district":"Kulai",
   "water_trend":"receding","lifecycle_stage":"active_flood"}
]'::jsonb AS body;
SELECT pg_temp.ok(public.import_jkr_flood_roads(body) = '{"inserted":2,"updated":0,"unchanged":0}', 'first import') FROM feed;
SELECT pg_temp.ok(public.import_jkr_flood_roads(body) = '{"inserted":0,"updated":0,"unchanged":2}', 'second import') FROM feed;
SELECT pg_temp.ok(count(*) = 2 AND bool_and(source_type = 'official_jkr' AND reporter_id IS NULL
  AND verified_by IS NULL AND status = 'verified'), 'official rows have no person')
FROM public.blocked_roads WHERE external_ref IS NOT NULL;

-- A newer responder check is kept until the feed row is newer.
SELECT pg_temp.actor('21');
UPDATE public.blocked_roads SET water_trend = 'receding' WHERE external_ref = 'JKR-1';
SELECT pg_temp.ok(source_type = 'responder_verified', 'changed by a responder')
FROM public.blocked_roads WHERE external_ref = 'JKR-1';
SELECT pg_temp.actor('22');
SELECT pg_temp.ok(public.import_jkr_flood_roads(jsonb_set(body, '{0,updated_at}', '"2020-01-01T00:00:00Z"'))
  = '{"inserted":0,"updated":0,"unchanged":2}', 'old feed row is skipped') FROM feed;
SELECT pg_temp.ok(public.import_jkr_flood_roads(body) = '{"inserted":0,"updated":1,"unchanged":1}', 'new feed row wins') FROM feed;

-- Figures.
SELECT pg_temp.actor('01');
SELECT pg_temp.ok(public.get_flooded_road_stats() IS NULL, 'residents get no figures');
RESET ROLE;
UPDATE public.blocked_roads SET lifecycle_stage = 'reopened' WHERE external_ref = 'JKR-2';
ALTER TABLE public.blocked_roads DISABLE TRIGGER USER;
UPDATE public.blocked_roads SET flooded_at = '2026-12-01 00:00+00', receded_at = '2026-12-01 02:00+00',
  reopened_at = '2026-12-01 05:00+00' WHERE external_ref = 'JKR-2';
ALTER TABLE public.blocked_roads ENABLE TRIGGER USER;
SET LOCAL ROLE authenticated;
SELECT pg_temp.actor('21');
INSERT INTO public.blocked_roads(reporter_id, road_name, latitude, longitude, status, hazard_type)
VALUES ('34100000-0000-4000-8000-000000000021','Hazard pin',1,103,'verified','live_wire');
SELECT pg_temp.ok(
  (s ->> 'active')::int = 2 AND (s ->> 'reopened')::int = 1
  AND s -> 'by_category' = '[{"label":"FT","active":2,"reopened":0},{"label":"J","active":0,"reopened":1}]'
  AND s -> 'by_district' = '[{"label":"Johor Bahru","active":2,"reopened":0},{"label":"Kulai","active":0,"reopened":1}]'
  AND (s ->> 'flooded_to_receded_minutes')::int = 120
  AND (s ->> 'receded_to_reopened_minutes')::int = 180
  AND (s ->> 'flooded_to_reopened_minutes')::int = 300, 'figures: ' || s::text)
FROM public.get_flooded_road_stats() s;

RESET ROLE;
DELETE FROM public.blocked_roads;
SET LOCAL ROLE authenticated;
SELECT pg_temp.ok((s ->> 'active')::int = 0 AND s ->> 'flooded_to_receded_minutes' IS NULL,
  'no flooded roads') FROM public.get_flooded_road_stats() s;

RESET ROLE;
SELECT 'RQF-341 checks passed' AS result;
ROLLBACK;
