-- Run only on a disposable/local Supabase database after migration 012.
BEGIN;

CREATE TEMP TABLE rqf315_checks(label text);
GRANT INSERT, SELECT ON rqf315_checks TO authenticated;

CREATE FUNCTION pg_temp.eta_ok(value boolean, label text)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  IF value IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'FAIL: %', label;
  END IF;

  INSERT INTO rqf315_checks VALUES (label);
END
$$;

CREATE FUNCTION pg_temp.eta_denied(statement text, label text)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  BEGIN
    EXECUTE statement;
  EXCEPTION WHEN insufficient_privilege THEN
    PERFORM pg_temp.eta_ok(true, label);
    RETURN;
  END;

  RAISE EXCEPTION 'FAIL: write unexpectedly allowed: %', label;
END
$$;

CREATE FUNCTION pg_temp.eta_actor(id uuid)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  PERFORM set_config(
    'request.jwt.claim.sub',
    id::text,
    true
  );

  PERFORM set_config(
    'request.jwt.claims',
    jsonb_build_object(
      'sub', id,
      'role', 'authenticated'
    )::text,
    true
  );
END
$$;

INSERT INTO auth.users(
  id, aud, role, email, created_at, updated_at
)
SELECT
  (
    '31500000-0000-4000-8000-' ||
    lpad(n::text, 12, '0')
  )::uuid,
  'authenticated',
  'authenticated',
  'rqf315-' || n || '@example.invalid',
  now(),
  now()
FROM generate_series(1, 5) n;

INSERT INTO public.profiles(id, role)
SELECT
  id,
  CASE
    WHEN right(id::text, 1) IN ('1', '2')
      THEN 'resident'
    WHEN right(id::text, 1) = '5'
      THEN 'shelter_manager'
    ELSE 'first_responder'
  END
FROM auth.users
WHERE id::text LIKE '31500000-%';

INSERT INTO public.stations(id, name)
VALUES
  ('RQF315-A', 'ETA test A'),
  ('RQF315-B', 'ETA test B');

INSERT INTO public.responder_members(
  id, station_id, member_id, pin_salt, pin_hash
)
VALUES
(
  '31500000-0000-4000-8000-000000000003',
  'RQF315-A',
  'ETA-3',
  'not-a-login',
  'not-a-login'
),
(
  '31500000-0000-4000-8000-000000000004',
  'RQF315-B',
  'ETA-4',
  'not-a-login',
  'not-a-login'
);

INSERT INTO public.teams(id, station_id, name)
VALUES
  ('RQF315-WRONG', 'RQF315-A', 'Wrong team'),
  ('RQF315-NO-CASE', 'RQF315-A', 'No case');

INSERT INTO public.requests(
  id,
  resident_id,
  station_id,
  assigned_team,
  status,
  latitude,
  longitude
)
VALUES
(
  '31500000-0000-4000-8000-000000000101',
  '31500000-0000-4000-8000-000000000001',
  'RQF315-A',
  'TEAM-31500000-0000-4000-8000-000000000003',
  'on_the_way',
  1.6,
  103.6
),
(
  '31500000-0000-4000-8000-000000000102',
  '31500000-0000-4000-8000-000000000002',
  'RQF315-B',
  'TEAM-31500000-0000-4000-8000-000000000004',
  'on_the_way',
  1.7,
  103.7
);

INSERT INTO public.team_locations(
  team_id,
  station_id,
  responder_id,
  request_id,
  latitude,
  longitude,
  is_broadcasting,
  mission_status
)
VALUES
(
  'TEAM-31500000-0000-4000-8000-000000000003',
  'RQF315-A',
  '31500000-0000-4000-8000-000000000003',
  '31500000-0000-4000-8000-000000000101',
  1.61,
  103.61,
  true,
  'en_route'
),
(
  'TEAM-31500000-0000-4000-8000-000000000004',
  'RQF315-B',
  '31500000-0000-4000-8000-000000000004',
  '31500000-0000-4000-8000-000000000102',
  1.71,
  103.71,
  true,
  'en_route'
),
(
  'RQF315-WRONG',
  'RQF315-A',
  '31500000-0000-4000-8000-000000000003',
  '31500000-0000-4000-8000-000000000101',
  1.62,
  103.62,
  true,
  'en_route'
),
(
  'RQF315-NO-CASE',
  'RQF315-A',
  '31500000-0000-4000-8000-000000000003',
  NULL,
  1.63,
  103.63,
  true,
  'en_route'
);

SET LOCAL ROLE authenticated;

SELECT pg_temp.eta_actor(
  '31500000-0000-4000-8000-000000000001'
);

SELECT pg_temp.eta_ok(
  (SELECT count(*) = 1 FROM public.team_locations),
  'resident sees only their assigned case GPS'
);

SELECT pg_temp.eta_ok(
  NOT EXISTS (
    SELECT 1 FROM public.team_locations
    WHERE team_id = 'RQF315-WRONG'
  ),
  'wrong team hidden even with own request ID'
);

SELECT pg_temp.eta_ok(
  NOT EXISTS (
    SELECT 1 FROM public.team_locations
    WHERE team_id = 'RQF315-NO-CASE'
  ),
  'unbound GPS hidden'
);

WITH changed AS (
  UPDATE public.team_locations
  SET latitude = 2
  RETURNING team_id
)
SELECT pg_temp.eta_ok(
  (SELECT count(*) = 0 FROM changed),
  'resident cannot modify team GPS'
);

SELECT pg_temp.eta_denied(
  $q$
    UPDATE public.requests
    SET last_known_eta_minutes = 1
    WHERE id = '31500000-0000-4000-8000-000000000101'
  $q$,
  'resident cannot forge ETA'
);

SELECT pg_temp.eta_denied(
  $q$
    INSERT INTO public.team_locations(
      team_id, station_id, responder_id, latitude, longitude
    )
    VALUES (
      'RQF315-WRONG',
      'RQF315-A',
      '31500000-0000-4000-8000-000000000003',
      1.6,
      103.6
    )
  $q$,
  'resident cannot insert GPS on behalf of a responder'
);

SELECT pg_temp.eta_actor(
  '31500000-0000-4000-8000-000000000002'
);

SELECT pg_temp.eta_ok(
  (SELECT count(*) = 1 FROM public.team_locations),
  'second resident sees only their GPS'
);

SELECT pg_temp.eta_ok(
  NOT EXISTS (
    SELECT 1 FROM public.team_locations
    WHERE request_id =
      '31500000-0000-4000-8000-000000000101'
  ),
  'other resident case hidden'
);

SELECT pg_temp.eta_actor(
  '31500000-0000-4000-8000-000000000005'
);

SELECT pg_temp.eta_ok(
  NOT EXISTS (SELECT 1 FROM public.team_locations),
  'manager gains no GPS access'
);

SELECT pg_temp.eta_actor(
  '31500000-0000-4000-8000-000000000003'
);

SELECT pg_temp.eta_ok(
  EXISTS (
    SELECT 1 FROM public.team_locations
    WHERE team_id =
      'TEAM-31500000-0000-4000-8000-000000000003'
  ),
  'responder own-scope read preserved'
);

SELECT pg_temp.eta_ok(
  NOT EXISTS (
    SELECT 1 FROM public.team_locations
    WHERE station_id = 'RQF315-B'
  ),
  'responder cross-station isolation preserved'
);

RESET ROLE;

UPDATE public.team_locations
SET is_broadcasting = false
WHERE team_id =
  'TEAM-31500000-0000-4000-8000-000000000003';

SET LOCAL ROLE authenticated;

SELECT pg_temp.eta_actor(
  '31500000-0000-4000-8000-000000000001'
);

SELECT pg_temp.eta_ok(
  NOT EXISTS (SELECT 1 FROM public.team_locations),
  'paused broadcasts hidden'
);

RESET ROLE;

UPDATE public.team_locations
SET is_broadcasting = true, is_on_duty = false
WHERE team_id =
  'TEAM-31500000-0000-4000-8000-000000000003';

SET LOCAL ROLE authenticated;

SELECT pg_temp.eta_ok(
  NOT EXISTS (SELECT 1 FROM public.team_locations),
  'off-duty GPS hidden'
);

RESET ROLE;

UPDATE public.team_locations
SET is_on_duty = true
WHERE team_id =
  'TEAM-31500000-0000-4000-8000-000000000003';

UPDATE public.responder_members
SET is_active = false
WHERE id = '31500000-0000-4000-8000-000000000003';

SET LOCAL ROLE authenticated;

SELECT pg_temp.eta_ok(
  NOT EXISTS (SELECT 1 FROM public.team_locations),
  'deactivated responder GPS hidden'
);

RESET ROLE;

UPDATE public.responder_members
SET is_active = true
WHERE id = '31500000-0000-4000-8000-000000000003';

UPDATE public.requests
SET last_known_eta_minutes = 12
WHERE id = '31500000-0000-4000-8000-000000000101';

UPDATE public.requests
SET
  assigned_team =
    'TEAM-31500000-0000-4000-8000-000000000004',
  station_id = 'RQF315-B'
WHERE id = '31500000-0000-4000-8000-000000000101';

SET LOCAL ROLE authenticated;

SELECT pg_temp.eta_actor(
  '31500000-0000-4000-8000-000000000001'
);

SELECT pg_temp.eta_ok(
  (
    SELECT last_known_eta_minutes IS NULL
    FROM public.requests
    WHERE id = '31500000-0000-4000-8000-000000000101'
  ),
  'reassignment invalidates old team ETA'
);

SELECT pg_temp.eta_ok(
  NOT EXISTS (SELECT 1 FROM public.team_locations),
  'reassignment does not expose a team serving another case'
);

RESET ROLE;

UPDATE public.team_locations
SET request_id =
  '31500000-0000-4000-8000-000000000101'
WHERE team_id =
  'TEAM-31500000-0000-4000-8000-000000000004';

SET LOCAL ROLE authenticated;

SELECT pg_temp.eta_ok(
  (SELECT count(*) = 1 FROM public.team_locations),
  'new team visible only after exact case binding'
);

RESET ROLE;

UPDATE public.requests
SET status = 'rescued'
WHERE id = '31500000-0000-4000-8000-000000000101';

SET LOCAL ROLE authenticated;

SELECT pg_temp.eta_ok(
  NOT EXISTS (SELECT 1 FROM public.team_locations),
  'completed case GPS hidden'
);

RESET ROLE;

UPDATE public.requests
SET
  status = 'on_the_way',
  assigned_team = NULL,
  assigned_responder_id =
    '31500000-0000-4000-8000-000000000003'
WHERE id = '31500000-0000-4000-8000-000000000101';

SET LOCAL ROLE authenticated;

SELECT pg_temp.eta_ok(
  (SELECT count(*) = 1 FROM public.team_locations),
  'responder-only assignment requires their current team and exact case'
);

RESET ROLE;

UPDATE public.requests
SET last_known_eta_minutes = 7
WHERE id = '31500000-0000-4000-8000-000000000101';

UPDATE public.requests
SET assigned_responder_id = NULL
WHERE id = '31500000-0000-4000-8000-000000000101';

SET LOCAL ROLE authenticated;

SELECT pg_temp.eta_ok(
  (
    SELECT last_known_eta_minutes IS NULL
    FROM public.requests
    WHERE id = '31500000-0000-4000-8000-000000000101'
  ),
  'unassignment invalidates responder ETA'
);

SELECT pg_temp.eta_ok(
  NOT EXISTS (SELECT 1 FROM public.team_locations),
  'removed assignment hides GPS'
);

RESET ROLE;

SELECT pg_temp.eta_ok(
  (
    SELECT count(*) = 2
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename IN ('requests', 'team_locations')
  ),
  'both tables enabled for Realtime'
);

SELECT count(*) AS passed FROM rqf315_checks;

ROLLBACK;
