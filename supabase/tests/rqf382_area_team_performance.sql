BEGIN;

CREATE FUNCTION pg_temp.ok(value boolean, label text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    IF value IS DISTINCT FROM true THEN
        RAISE EXCEPTION 'FAIL: %', label;
    END IF;
END $$;

CREATE FUNCTION pg_temp.actor(id uuid)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    PERFORM set_config('request.jwt.claim.sub', id::text, true);
    PERFORM set_config(
        'request.jwt.claims',
        jsonb_build_object('sub', id, 'role', 'authenticated')::text,
        true
    );
END $$;

INSERT INTO auth.users(id, aud, role, email, created_at, updated_at)
VALUES
('38200000-0000-4000-8000-000000000001','authenticated','authenticated','rqf382-responder@example.invalid',now(),now()),
('38200000-0000-4000-8000-000000000002','authenticated','authenticated','rqf382-resident@example.invalid',now(),now());

INSERT INTO public.stations(id, name)
VALUES ('38200000-0000-4000-8000-000000000003', 'RQF-382 Test Station');

INSERT INTO public.profiles(id, role, is_active, approval_status, station_id)
VALUES
('38200000-0000-4000-8000-000000000001','field_responder',true,'approved','38200000-0000-4000-8000-000000000003'),
('38200000-0000-4000-8000-000000000002','resident',true,'approved',NULL);

INSERT INTO public.teams(id, name, station_id)
VALUES
('38200000-0000-4000-8000-000000000011','Test Team A','38200000-0000-4000-8000-000000000003'),
('38200000-0000-4000-8000-000000000012','Test Team B','38200000-0000-4000-8000-000000000003');

INSERT INTO public.requests(
    id, resident_id, station_id, assigned_team_id, zone, status, created_at
)
SELECT
    ('38200000-0000-4000-8000-' || lpad(g::text, 12, '0'))::uuid,
    '38200000-0000-4000-8000-000000000002',
    '38200000-0000-4000-8000-000000000003',
    CASE
        WHEN g BETWEEN 1 AND 3 OR g BETWEEN 9 AND 18
            THEN '38200000-0000-4000-8000-000000000011'::uuid
        WHEN g BETWEEN 21 AND 22 OR g BETWEEN 25 AND 29
            THEN '38200000-0000-4000-8000-000000000012'::uuid
        ELSE NULL
    END,
    CASE WHEN g <= 20 THEN 'North' ELSE 'South' END,
    CASE
        WHEN g BETWEEN 1 AND 8 OR g BETWEEN 21 AND 24
            THEN (ARRAY['assigned','on_the_way','on_scene','transporting'])[((g - 1) % 4) + 1]
        WHEN g BETWEEN 9 AND 18 OR g BETWEEN 25 AND 29
            THEN CASE WHEN g % 2 = 0 THEN 'rescued' ELSE 'closed' END
        ELSE 'cancelled'
    END,
    now() - interval '40 minutes'
FROM generate_series(1, 30) AS g;

INSERT INTO public.case_updates(request_id, author_id, status, created_at)
SELECT
    ('38200000-0000-4000-8000-' || lpad(g::text, 12, '0'))::uuid,
    '38200000-0000-4000-8000-000000000001',
    event.status,
    now() - interval '40 minutes' + make_interval(mins => event.delay)
FROM generate_series(1, 30) AS g
CROSS JOIN LATERAL (
    VALUES ('acknowledged'::text, g), ('on_scene'::text, g + 1)
) AS event(status, delay);

SET LOCAL ROLE authenticated;
SELECT pg_temp.actor('38200000-0000-4000-8000-000000000001');

SELECT pg_temp.ok(
    (SELECT received = 20 AND active = 8 AND resolved = 10
     AND median_ack_minutes = 10.5
     FROM public.get_my_station_area_performance('today')
     WHERE zone = 'North'),
    'North area metrics'
);

SELECT pg_temp.ok(
    (SELECT received = 10 AND active = 4 AND resolved = 5
     AND median_ack_minutes = 25.5
     FROM public.get_my_station_area_performance('today')
     WHERE zone = 'South'),
    'South area metrics'
);

SELECT pg_temp.ok(
    (SELECT resolved_cases = 10 AND current_load = 3
     AND median_arrival_minutes = 13.0
     FROM public.get_my_station_team_performance('today')
     WHERE team_name = 'Test Team A'),
    'Team A metrics'
);

SELECT pg_temp.ok(
    (SELECT resolved_cases = 5 AND current_load = 2
     AND median_arrival_minutes = 27.0
     FROM public.get_my_station_team_performance('today')
     WHERE team_name = 'Test Team B'),
    'Team B metrics'
);

RESET ROLE;
ROLLBACK;
