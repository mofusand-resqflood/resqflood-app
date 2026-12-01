BEGIN;

CREATE TEMP TABLE rqf_checks(label text NOT NULL);
GRANT INSERT, SELECT ON rqf_checks TO authenticated;

CREATE FUNCTION pg_temp.ok(value boolean, label text)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  IF value IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'FAIL: %', label;
  END IF;

  INSERT INTO rqf_checks VALUES (label);
END
$$;

CREATE FUNCTION pg_temp.denied(
  statement text,
  expected_state text,
  label text
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  BEGIN
    EXECUTE statement;
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE <> expected_state THEN
      RAISE;
    END IF;

    PERFORM pg_temp.ok(true, label);
    RETURN;
  END;

  RAISE EXCEPTION
    'FAIL: expected SQLSTATE %: %',
    expected_state,
    label;
END
$$;

CREATE FUNCTION pg_temp.actor(id uuid)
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

CREATE FUNCTION pg_temp.no_public_rows(label text)
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
  t record;
  n bigint;
BEGIN
  FOR t IN
    SELECT tablename
    FROM pg_tables
    WHERE schemaname = 'public'
  LOOP
    BEGIN
      EXECUTE format(
        'SELECT count(*) FROM public.%I',
        t.tablename
      ) INTO n;

      IF n <> 0 THEN
        RAISE EXCEPTION
          'FAIL: pending/rejected user read %',
          t.tablename;
      END IF;
    EXCEPTION WHEN insufficient_privilege THEN
      NULL;
    END;
  END LOOP;

  PERFORM pg_temp.ok(true, label);
END
$$;

-- Synthetic identities, not login accounts or production seed data.
INSERT INTO auth.users(
  id, aud, role, email, created_at, updated_at
)
SELECT
  (
    '35200000-0000-4000-8000-' ||
    lpad(n::text, 12, '0')
  )::uuid,
  'authenticated',
  'authenticated',
  'rqf352-' || n || '@example.invalid',
  now(),
  now()
FROM generate_series(1, 10) n;

INSERT INTO auth.users(
  id, aud, role, email, created_at, updated_at
)
SELECT
  (
    '40300000-0000-4000-8000-' ||
    lpad(n::text, 12, '0')
  )::uuid,
  'authenticated',
  'authenticated',
  'rqf403-' || n || '@example.invalid',
  now(),
  now()
FROM generate_series(1, 6) n;

INSERT INTO public.profiles(id, role)
SELECT
  id,
  CASE
    WHEN id = '35200000-0000-4000-8000-000000000001'
      THEN 'resident'
    ELSE 'first_responder'
  END
FROM auth.users
WHERE id::text LIKE '35200000-%'
  AND id <> '35200000-0000-4000-8000-000000000010';

INSERT INTO public.profiles(id, role)
SELECT id, 'shelter_manager'
FROM auth.users
WHERE id::text LIKE '40300000-%'
  AND id <> '40300000-0000-4000-8000-000000000006';

INSERT INTO public.stations(id, name)
VALUES
  ('TEST-A', 'Test A'),
  ('TEST-B', 'Test B');

INSERT INTO public.responder_members(
  id,
  station_id,
  member_id,
  role,
  pin_salt,
  pin_hash,
  is_active
)
SELECT
  id,
  CASE
    WHEN id = '35200000-0000-4000-8000-000000000005'
      THEN 'TEST-B'
    ELSE 'TEST-A'
  END,
  id::text,
  CASE
    WHEN id = '35200000-0000-4000-8000-000000000007'
      THEN 'admin'
    ELSE 'first_responder'
  END,
  'not-a-login-fixture',
  'not-a-login-fixture',
  id <> '35200000-0000-4000-8000-000000000006'
FROM public.profiles
WHERE role = 'first_responder'
  AND id::text LIKE '35200000-%';

UPDATE public.members
SET duty_role = 'dispatcher'
WHERE id = '35200000-0000-4000-8000-000000000004';

UPDATE public.members
SET duty_role = 'team_lead'
WHERE id = '35200000-0000-4000-8000-000000000009';

UPDATE public.members
SET sectors = ARRAY['EAST']
WHERE id = '35200000-0000-4000-8000-000000000008';

INSERT INTO public.requests(
  id,
  resident_id,
  station_id,
  zone,
  assigned_responder_id
)
VALUES
(
  '35200000-0000-4000-8000-000000000101',
  '35200000-0000-4000-8000-000000000001',
  'TEST-A',
  'NORTH',
  '35200000-0000-4000-8000-000000000002'
),
(
  '35200000-0000-4000-8000-000000000102',
  '35200000-0000-4000-8000-000000000001',
  'TEST-A',
  'NORTH',
  NULL
),
(
  '35200000-0000-4000-8000-000000000103',
  '35200000-0000-4000-8000-000000000001',
  'TEST-B',
  'SOUTH',
  NULL
),
(
  '35200000-0000-4000-8000-000000000104',
  '35200000-0000-4000-8000-000000000001',
  'TEST-B',
  'EAST',
  NULL
);

INSERT INTO public.organisations(id, code, name)
VALUES
(
  '40300000-0000-4000-8000-000000000101',
  'TEST-ORG-A',
  'Test Organisation A'
),
(
  '40300000-0000-4000-8000-000000000102',
  'TEST-ORG-B',
  'Test Organisation B'
);

INSERT INTO public.shelters(
  id,
  organisation_id,
  zone,
  name,
  latitude,
  longitude,
  capacity,
  current_occupancy
)
VALUES
(
  '40300000-0000-4000-8000-000000000201',
  '40300000-0000-4000-8000-000000000101',
  'NORTH',
  'Test A1',
  1.5, 103.6, 100, 3
),
(
  '40300000-0000-4000-8000-000000000202',
  '40300000-0000-4000-8000-000000000101',
  'NORTH',
  'Test A2',
  1.5, 103.6, 100, 2
),
(
  '40300000-0000-4000-8000-000000000203',
  '40300000-0000-4000-8000-000000000102',
  'SOUTH',
  'Test B1',
  1.5, 103.6, 100, 9
);

INSERT INTO public.shelter_managers(
  id,
  approval_status,
  organisation_id,
  shelter_id
)
VALUES
(
  '40300000-0000-4000-8000-000000000001',
  'approved',
  '40300000-0000-4000-8000-000000000101',
  '40300000-0000-4000-8000-000000000201'
),
(
  '40300000-0000-4000-8000-000000000002',
  'approved',
  '40300000-0000-4000-8000-000000000101',
  '40300000-0000-4000-8000-000000000202'
),
(
  '40300000-0000-4000-8000-000000000003',
  'approved',
  '40300000-0000-4000-8000-000000000102',
  '40300000-0000-4000-8000-000000000203'
),
(
  '40300000-0000-4000-8000-000000000004',
  'pending', NULL, NULL
),
(
  '40300000-0000-4000-8000-000000000005',
  'rejected', NULL, NULL
);

INSERT INTO public.households(
  id,
  organisation_id,
  shelter_id,
  people_count,
  food_needed,
  created_by
)
VALUES
(
  '40300000-0000-4000-8000-000000000301',
  '40300000-0000-4000-8000-000000000101',
  '40300000-0000-4000-8000-000000000201',
  3, 3,
  '40300000-0000-4000-8000-000000000001'
),
(
  '40300000-0000-4000-8000-000000000302',
  '40300000-0000-4000-8000-000000000101',
  '40300000-0000-4000-8000-000000000202',
  2, 2,
  '40300000-0000-4000-8000-000000000002'
),
(
  '40300000-0000-4000-8000-000000000303',
  '40300000-0000-4000-8000-000000000102',
  '40300000-0000-4000-8000-000000000203',
  9, 9,
  '40300000-0000-4000-8000-000000000003'
);

INSERT INTO public.checkins(
  organisation_id,
  shelter_id,
  household_id,
  created_by
)
SELECT organisation_id, shelter_id, id, created_by
FROM public.households
WHERE id::text LIKE '40300000-%';

INSERT INTO public.stock_items(
  id,
  organisation_id,
  shelter_id,
  sku,
  name,
  quantity,
  created_by
)
VALUES
(
  '40300000-0000-4000-8000-000000000401',
  '40300000-0000-4000-8000-000000000101',
  '40300000-0000-4000-8000-000000000201',
  'WATER', 'Water', 10,
  '40300000-0000-4000-8000-000000000001'
),
(
  '40300000-0000-4000-8000-000000000402',
  '40300000-0000-4000-8000-000000000101',
  '40300000-0000-4000-8000-000000000202',
  'WATER', 'Water', 20,
  '40300000-0000-4000-8000-000000000002'
),
(
  '40300000-0000-4000-8000-000000000403',
  '40300000-0000-4000-8000-000000000102',
  '40300000-0000-4000-8000-000000000203',
  'WATER', 'Water', 30,
  '40300000-0000-4000-8000-000000000003'
);

-- Populate every shelter child table.
DO $$
DECLARE
  m record;
  h uuid;
  stock uuid;
  convoy uuid;
  channel uuid;
  pledge uuid;
BEGIN
  FOR m IN
    SELECT *
    FROM public.shelter_managers
    WHERE approval_status = 'approved'
  LOOP
    SELECT id INTO h
    FROM public.households
    WHERE shelter_id = m.shelter_id
    LIMIT 1;

    SELECT id INTO stock
    FROM public.stock_items
    WHERE shelter_id = m.shelter_id
    LIMIT 1;

    INSERT INTO public.aid_pledges(
      organisation_id, shelter_id, item_name, quantity, created_by
    )
    VALUES (
      m.organisation_id, m.shelter_id, 'Fixture aid', 1, m.id
    )
    RETURNING id INTO pledge;

    INSERT INTO public.stock_movements(
      organisation_id, shelter_id, stock_item_id,
      delta, reason, created_by
    )
    VALUES (
      m.organisation_id, m.shelter_id, stock,
      1, 'received', m.id
    );

    INSERT INTO public.restock_orders(
      organisation_id, shelter_id, stock_item_id,
      quantity, created_by
    )
    VALUES (
      m.organisation_id, m.shelter_id, stock, 1, m.id
    );

    INSERT INTO public.convoys(
      organisation_id, shelter_id, code, created_by
    )
    VALUES (
      m.organisation_id, m.shelter_id, 'TEST', m.id
    )
    RETURNING id INTO convoy;

    INSERT INTO public.convoy_steps(
      organisation_id, shelter_id, convoy_id,
      step_order, label, created_by
    )
    VALUES (
      m.organisation_id, m.shelter_id, convoy,
      1, 'Fixture stop', m.id
    );

    INSERT INTO public.arrival_logs(
      organisation_id, shelter_id, household_id,
      convoy_id, people_count, source, created_by
    )
    VALUES (
      m.organisation_id, m.shelter_id, h,
      convoy, 1, 'convoy', m.id
    );

    INSERT INTO public.deliveries(
      organisation_id, shelter_id, convoy_id,
      aid_pledge_id, stock_item_id, quantity, created_by
    )
    VALUES (
      m.organisation_id, m.shelter_id, convoy,
      pledge, stock, 1, m.id
    );

    INSERT INTO public.chat_channels(
      organisation_id, shelter_id, name, created_by
    )
    VALUES (
      m.organisation_id, m.shelter_id, 'Fixture channel', m.id
    )
    RETURNING id INTO channel;

    INSERT INTO public.chat_messages(
      organisation_id, shelter_id, channel_id,
      body, created_by
    )
    VALUES (
      m.organisation_id, m.shelter_id, channel,
      'Fixture message', m.id
    );

    INSERT INTO public.volunteers(
      organisation_id, shelter_id, display_name, created_by
    )
    VALUES (
      m.organisation_id, m.shelter_id, 'Fixture volunteer', m.id
    );

    INSERT INTO public.equipment(
      organisation_id, shelter_id, asset_code,
      name, created_by
    )
    VALUES (
      m.organisation_id, m.shelter_id, 'TEST-ASSET',
      'Fixture asset', m.id
    );
  END LOOP;
END
$$;

SET LOCAL ROLE authenticated;

-- RQF-352: four allowed cases.
SELECT pg_temp.actor('35200000-0000-4000-8000-000000000002');

SELECT pg_temp.ok(
  (
    SELECT count(*) = 1
    FROM public.requests
    WHERE id = '35200000-0000-4000-8000-000000000101'
  ),
  '352 ALLOW 1: own station case'
);

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000008');

SELECT pg_temp.ok(
  (
    SELECT count(*) = 1
    FROM public.requests
    WHERE id = '35200000-0000-4000-8000-000000000104'
  ),
  '352 ALLOW 2: authorised sector in another station'
);

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000002');

WITH changed AS (
  UPDATE public.requests
  SET status = 'on_scene'
  WHERE id = '35200000-0000-4000-8000-000000000101'
  RETURNING id
)
SELECT pg_temp.ok(
  (SELECT count(*) = 1 FROM changed),
  '352 ALLOW 3: assigned case update'
);

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000004');

WITH changed AS (
  UPDATE public.requests
  SET
    status = 'assigned',
    priority = 'high',
    assigned_team = 'TEAM-35200000-0000-4000-8000-000000000002',
    assigned_responder_id =
      '35200000-0000-4000-8000-000000000002'
  WHERE id = '35200000-0000-4000-8000-000000000102'
  RETURNING id
)
SELECT pg_temp.ok(
  (SELECT count(*) = 1 FROM changed),
  '352 ALLOW 4: dispatcher assigns scoped case'
);

-- RQF-352: four denied cases.
SELECT pg_temp.actor('35200000-0000-4000-8000-000000000002');

SELECT pg_temp.ok(
  (
    SELECT count(*) = 0
    FROM public.requests
    WHERE id = '35200000-0000-4000-8000-000000000103'
  ),
  '352 DENY 1: other station and sector filtered'
);

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000003');

WITH changed AS (
  UPDATE public.requests
  SET status = 'on_scene'
  WHERE id = '35200000-0000-4000-8000-000000000101'
  RETURNING id
)
SELECT pg_temp.ok(
  (SELECT count(*) = 0 FROM changed),
  '352 DENY 2: unassigned member update affects zero rows'
);

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000001');

SELECT pg_temp.denied(
  $q$
    INSERT INTO public.responder_members(
      id, station_id, member_id, pin_salt, pin_hash
    )
    VALUES (
      '35200000-0000-4000-8000-000000000001',
      'TEST-A', 'SELF', 'x', 'x'
    )
  $q$,
  '42501',
  '352 DENY 3: no responder self-registration'
);

SELECT pg_temp.denied(
  $q$
    UPDATE public.profiles
    SET role = 'first_responder'
    WHERE id = '35200000-0000-4000-8000-000000000001'
  $q$,
  '42501',
  '352 DENY 4: no profile role escalation'
);

-- Additional responder boundaries.
SELECT pg_temp.actor('35200000-0000-4000-8000-000000000002');

SELECT pg_temp.denied(
  'SELECT pin_hash FROM public.responder_members',
  '42501',
  '352 EXTRA: credential hashes are not readable'
);

SELECT pg_temp.denied(
  $q$
    UPDATE public.requests SET priority = 'critical'
    WHERE id = '35200000-0000-4000-8000-000000000101'
  $q$,
  '42501',
  '352 EXTRA: field member cannot dispatch'
);

SELECT pg_temp.denied(
  $q$
    UPDATE public.members SET sectors = ARRAY['SOUTH']
    WHERE id = '35200000-0000-4000-8000-000000000002'
  $q$,
  '42501',
  '352 EXTRA: no sector self-escalation'
);

INSERT INTO public.case_updates(request_id, note)
VALUES (
  '35200000-0000-4000-8000-000000000101',
  'Fixture update'
);

SELECT pg_temp.ok(
  (SELECT count(*) = 1 FROM public.case_updates),
  '352 EXTRA: assigned case journal'
);

INSERT INTO public.team_locations(
  team_id,
  station_id,
  responder_id,
  request_id,
  latitude,
  longitude
)
VALUES (
  'TEAM-35200000-0000-4000-8000-000000000002',
  'TEST-A',
  '35200000-0000-4000-8000-000000000002',
  '35200000-0000-4000-8000-000000000101',
  1.5,
  103.6
)
ON CONFLICT(team_id)
DO UPDATE SET latitude = EXCLUDED.latitude;

SELECT pg_temp.ok(
  (
    SELECT count(*) = 1
    FROM public.team_locations
    WHERE responder_id = auth.uid()
  ),
  '352 EXTRA: existing GPS upsert API works'
);

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000006');

SELECT pg_temp.ok(
  (SELECT count(*) = 0 FROM public.requests),
  '352 EXTRA: inactive responder denied'
);

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000009');

WITH changed AS (
  UPDATE public.requests SET priority = 'normal'
  WHERE id = '35200000-0000-4000-8000-000000000102'
  RETURNING id
)
SELECT pg_temp.ok(
  (SELECT count(*) = 1 FROM changed),
  '352 EXTRA: team lead dispatch authority'
);

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000004');

SELECT pg_temp.denied(
  $q$
    UPDATE public.requests SET status = 'rescued'
    WHERE id = '35200000-0000-4000-8000-000000000102'
  $q$,
  '42501',
  '352 EXTRA: dispatcher cannot fake an unassigned mission outcome'
);

SELECT pg_temp.denied(
  $q$
    UPDATE public.requests
    SET
      assigned_team = NULL,
      assigned_responder_id =
        '35200000-0000-4000-8000-000000000005'
    WHERE id = '35200000-0000-4000-8000-000000000102'
  $q$,
  '42501',
  '352 EXTRA: dispatcher cannot assign outside scope'
);

-- Verify every shelter table is scoped with populated fixtures.
SELECT pg_temp.actor('40300000-0000-4000-8000-000000000001');

DO $$
DECLARE
  t text;
  n bigint;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'organisations',
    'shelter_managers',
    'households',
    'checkins',
    'arrival_logs',
    'aid_pledges',
    'stock_items',
    'stock_movements',
    'restock_orders',
    'convoys',
    'convoy_steps',
    'deliveries',
    'chat_channels',
    'chat_messages',
    'volunteers',
    'equipment'
  ]
  LOOP
    EXECUTE format(
      'SELECT count(*) FROM public.%I',
      t
    ) INTO n;

    PERFORM pg_temp.ok(
      n = 1,
      '403 EXTRA: scoped SELECT on ' || t
    );
  END LOOP;
END
$$;

-- RQF-403: four allowed cases.
SELECT pg_temp.ok(
  (SELECT count(*) = 1 FROM public.households)
  AND (SELECT count(*) = 1 FROM public.shelters),
  '403 ALLOW 1: own organisation AND shelter only'
);

INSERT INTO public.households(
  id, organisation_id, shelter_id, people_count
)
VALUES (
  '40300000-0000-4000-8000-000000000304',
  '40300000-0000-4000-8000-000000000101',
  '40300000-0000-4000-8000-000000000201',
  1
);

SELECT pg_temp.ok(
  (
    SELECT count(*) = 1
    FROM public.households
    WHERE id = '40300000-0000-4000-8000-000000000304'
  ),
  '403 ALLOW 2: create own anonymous household'
);

WITH changed AS (
  UPDATE public.stock_items SET quantity = 12
  WHERE id = '40300000-0000-4000-8000-000000000401'
  RETURNING quantity
)
SELECT pg_temp.ok(
  (
    SELECT count(*) = 1 AND min(quantity) = 12
    FROM changed
  ),
  '403 ALLOW 3: update own stock'
);

SELECT pg_temp.ok(
  (
    SELECT
      count(*) = 1
      AND min(people_count) = 3
      AND min(household_count) = 1
    FROM public.area_needs
  ),
  '403 ALLOW 4: own counts-only needs view'
);

-- RQF-403: four denied cases.
SELECT pg_temp.ok(
  (
    SELECT count(*) = 0
    FROM public.households
    WHERE organisation_id =
      '40300000-0000-4000-8000-000000000102'
  ),
  '403 DENY 1: other organisation filtered'
);

WITH changed AS (
  UPDATE public.stock_items SET quantity = 99
  WHERE id = '40300000-0000-4000-8000-000000000402'
  RETURNING id
)
SELECT pg_temp.ok(
  (SELECT count(*) = 0 FROM changed)
  AND (
    SELECT count(*) = 0
    FROM public.households
    WHERE shelter_id =
      '40300000-0000-4000-8000-000000000202'
  ),
  '403 DENY 2: same organisation, different shelter cannot read or write'
);

SELECT pg_temp.actor('40300000-0000-4000-8000-000000000004');

SELECT pg_temp.no_public_rows(
  '403 DENY 3: pending account reads zero application-table rows'
);

SELECT pg_temp.denied(
  $q$
    INSERT INTO public.requests(description)
    VALUES ('forged resident request')
  $q$,
  '42501',
  '403 DENY 4: pending account cannot use resident request insert'
);

-- Additional manager boundaries.
SELECT pg_temp.ok(
  public.my_account_status()->>'approval_status' = 'pending',
  '403 EXTRA: waiting screen reads only self-status RPC'
);

SELECT pg_temp.ok(
  (SELECT count(*) = 0 FROM public.area_needs),
  '403 EXTRA: pending manager cannot read privacy view'
);

SELECT pg_temp.denied(
  $q$
    INSERT INTO storage.objects(bucket_id, name)
    VALUES (
      'incident-photos',
      '40300000-0000-4000-8000-000000000004/forged.jpg'
    )
  $q$,
  '42501',
  '403 EXTRA: pending manager cannot use resident storage policy'
);

SELECT pg_temp.denied(
  $q$
    SELECT public.submit_resident_sos(
      '40300000-0000-4000-8000-000000000901',
      '40300000-0000-4000-8000-000000000004',
      '{"help_type":"Fixture","people_count":1}'::jsonb
    )
  $q$,
  '42501',
  '403 EXTRA: resident RPC also denies pending manager'
);

SELECT pg_temp.actor('40300000-0000-4000-8000-000000000005');

SELECT pg_temp.no_public_rows(
  '403 EXTRA: rejected account reads zero application-table rows'
);

SELECT pg_temp.actor('40300000-0000-4000-8000-000000000001');

SELECT pg_temp.denied(
  $q$
    INSERT INTO public.checkins(
      organisation_id,
      shelter_id,
      household_id,
      checked_out_at
    )
    VALUES (
      '40300000-0000-4000-8000-000000000101',
      '40300000-0000-4000-8000-000000000201',
      '40300000-0000-4000-8000-000000000303',
      now()
    )
  $q$,
  '23503',
  '403 EXTRA: composite FK blocks cross-tenant parent'
);

SELECT pg_temp.denied(
  $q$
    UPDATE public.households
    SET shelter_id = '40300000-0000-4000-8000-000000000202'
    WHERE id = '40300000-0000-4000-8000-000000000301'
  $q$,
  '42501',
  '403 EXTRA: tenant IDs immutable'
);

SELECT pg_temp.denied(
  $q$
    UPDATE public.shelter_managers
    SET approval_status = 'approved'
    WHERE id = auth.uid()
  $q$,
  '42501',
  '403 EXTRA: no client self-approval'
);

SELECT pg_temp.denied(
  $q$
    SELECT public.review_shelter_manager(
      '40300000-0000-4000-8000-000000000004',
      'approve',
      '40300000-0000-4000-8000-000000000101',
      '40300000-0000-4000-8000-000000000201'
    )
  $q$,
  '42501',
  '403 EXTRA: non-admin cannot call approval RPC'
);

SELECT pg_temp.ok(
  (
    SELECT array_agg(
      column_name::text ORDER BY ordinal_position
    )
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'area_needs'
  ) = ARRAY[
    'organisation_id',
    'shelter_id',
    'zone',
    'household_count',
    'people_count',
    'food_needed',
    'water_needed',
    'medical_needed'
  ],
  '403 EXTRA: privacy view column allowlist'
);

SELECT pg_temp.ok(
  (
    SELECT occupied = current_occupancy
    FROM public.shelters
    WHERE id = '40300000-0000-4000-8000-000000000201'
  ),
  '403 EXTRA: occupancy alias is consistent'
);

SELECT pg_temp.actor('40300000-0000-4000-8000-000000000006');

SELECT pg_temp.ok(
  public.apply_shelter_manager()->>'approval_status' = 'pending',
  '403 EXTRA: new manager application is pending, never approved'
);

SELECT pg_temp.no_public_rows(
  '403 EXTRA: applicant cannot read tables after signup'
);

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000007');

SELECT pg_temp.denied(
  $q$
    SELECT public.review_shelter_manager(
      '40300000-0000-4000-8000-000000000004',
      'approve',
      '40300000-0000-4000-8000-000000000102',
      '40300000-0000-4000-8000-000000000201'
    )
  $q$,
  '22023',
  '403 EXTRA: approval rejects mismatched organisation and shelter'
);

SELECT pg_temp.ok(
  public.review_shelter_manager(
    '40300000-0000-4000-8000-000000000004',
    'approve',
    '40300000-0000-4000-8000-000000000101',
    '40300000-0000-4000-8000-000000000201'
  )->>'approval_status' = 'approved',
  '403 EXTRA: active admin approves atomically with tenant IDs'
);

SELECT pg_temp.actor('40300000-0000-4000-8000-000000000004');

SELECT pg_temp.ok(
  (SELECT count(*) = 1 FROM public.stock_items),
  '403 EXTRA: newly approved account sees only assigned shelter'
);

-- Resident regressions.
SELECT pg_temp.actor('35200000-0000-4000-8000-000000000010');

INSERT INTO public.profiles(id, full_name)
VALUES (auth.uid(), 'Fixture new resident');

SELECT pg_temp.ok(
  (
    SELECT role = 'resident'
    FROM public.profiles
    WHERE id = auth.uid()
  ),
  'REGRESSION: resident signup still uses default resident role'
);

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000001');

SELECT pg_temp.ok(
  public.submit_resident_sos(
    '35200000-0000-4000-8000-000000000105',
    auth.uid(),
    '{"help_type":"Fixture","description":"Fixture","people_count":1}'::jsonb
  )->>'result' = 'applied',
  'REGRESSION: resident SOS still submits'
);

SELECT pg_temp.ok(
  public.submit_resident_sos(
    '35200000-0000-4000-8000-000000000105',
    auth.uid(),
    '{"help_type":"Fixture","description":"Fixture","people_count":1}'::jsonb
  )->>'result' = 'already_applied',
  'REGRESSION: SOS retry remains idempotent'
);

WITH changed AS (
  UPDATE public.requests SET status = 'cancelled'
  WHERE id = '35200000-0000-4000-8000-000000000105'
  RETURNING id
)
SELECT pg_temp.ok(
  (SELECT count(*) = 1 FROM changed),
  'REGRESSION: resident can cancel own request'
);

SELECT pg_temp.denied(
  $q$
    UPDATE public.requests SET priority = 'critical'
    WHERE id = '35200000-0000-4000-8000-000000000101'
  $q$,
  '42501',
  'REGRESSION: wider grants do not give residents dispatch'
);

SELECT pg_temp.ok(
  (SELECT count(*) = 0 FROM public.team_locations),
  'REGRESSION: resident cannot read responder GPS'
);

INSERT INTO public.requests(description, source)
VALUES ('Fixture offline request', 'offline_sync');

SELECT pg_temp.ok(
  (
    SELECT count(*) = 1
    FROM public.requests
    WHERE description = 'Fixture offline request'
      AND source = 'offline_sync'
  ),
  'REGRESSION: offline source accepted'
);

SELECT pg_temp.denied(
  $q$
    INSERT INTO public.requests(description, source)
    VALUES ('Forged SMS', 'sms')
  $q$,
  '42501',
  'REGRESSION: only trusted ingestion may label SMS'
);

RESET ROLE;

UPDATE public.members
SET team_id = 'TEAM-35200000-0000-4000-8000-000000000002'
WHERE id = '35200000-0000-4000-8000-000000000003';

SET LOCAL ROLE authenticated;

SELECT pg_temp.actor('35200000-0000-4000-8000-000000000003');

WITH changed AS (
  UPDATE public.requests SET status = 'on_the_way'
  WHERE id = '35200000-0000-4000-8000-000000000102'
  RETURNING id
)
SELECT pg_temp.ok(
  (SELECT count(*) = 1 FROM changed),
  '352 EXTRA: assigned team member can update'
);

RESET ROLE;

SELECT pg_temp.ok(
  (
    SELECT count(*) = 10
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = ANY(ARRAY[
        'requests',
        'case_updates',
        'live_alerts',
        'team_locations',
        'panic_alerts',
        'shelters',
        'aid_pledges',
        'convoys',
        'chat_messages',
        'stock_items'
      ])
  ),
  'REGRESSION: all ten required Realtime tables published'
);

SELECT pg_temp.ok(
  (
    SELECT count(*) = 0
    FROM pg_tables
    WHERE schemaname = 'public'
      AND NOT rowsecurity
  ),
  'REGRESSION: every public table has RLS enabled'
);

SELECT split_part(label, ':', 1) AS check_name
FROM rqf_checks
ORDER BY label;

SELECT count(*) AS passed_assertions
FROM rqf_checks;

ROLLBACK;
