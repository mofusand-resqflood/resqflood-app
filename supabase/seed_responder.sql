-- ==========================================
-- RQF-353: Responder Seed Data
-- ==========================================

begin;

ALTER TABLE public.stations ADD COLUMN IF NOT EXISTS code TEXT UNIQUE;

-- Update the station insert
INSERT INTO public.stations (id, code, name, latitude, longitude, status)
VALUES
('55000000-0000-4000-8000-000000000001', 'STN-ALPHA', 'Station Alpha (Shah Alam)', 3.0738, 101.5183, 'active'),
('55000000-0000-4000-8000-000000000002', 'STN-BETA', 'Station Beta (Klang)', 3.0449, 101.4456, 'active')
ON CONFLICT (id) DO UPDATE SET code = excluded.code;

-- 2. ADD 6 MEMBERS (Auth + Profiles)
INSERT INTO auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at)
VALUES
('66000000-0000-4000-8000-000000000001','00000000-0000-0000-0000-000000000000','authenticated','authenticated','+601111111111', now(), now(), now()), -- Dispatcher 1
('66000000-0000-4000-8000-000000000002','00000000-0000-0000-0000-000000000000','authenticated','authenticated','+601111111112', now(), now(), now()), -- Dispatcher 2
('66000000-0000-4000-8000-000000000003','00000000-0000-0000-0000-000000000000','authenticated','authenticated','+601111111113', now(), now(), now()), -- Team Lead 1
('66000000-0000-4000-8000-000000000004','00000000-0000-0000-0000-000000000000','authenticated','authenticated','+601111111114', now(), now(), now()), -- Team Lead 2
('66000000-0000-4000-8000-000000000005','00000000-0000-0000-0000-000000000000','authenticated','authenticated','+601111111115', now(), now(), now()), -- Field 1
('66000000-0000-4000-8000-000000000006','00000000-0000-0000-0000-000000000000','authenticated','authenticated','+601111111116', now(), now(), now())  -- Field 2
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.profiles (id, role, full_name, member_id, pin, station_id)
VALUES
('66000000-0000-4000-8000-000000000001', 'dispatcher', 'Disp Sarah', 'DISP-001', '1234', '55000000-0000-4000-8000-000000000001'),
('66000000-0000-4000-8000-000000000002', 'dispatcher', 'Disp Ahmad', 'DISP-002', '1234', '55000000-0000-4000-8000-000000000002'),
('66000000-0000-4000-8000-000000000003', 'team_lead', 'Lead Ravi', 'LEAD-001', '1234', '55000000-0000-4000-8000-000000000001'),
('66000000-0000-4000-8000-000000000004', 'team_lead', 'Lead Mei', 'LEAD-002', '1234', '55000000-0000-4000-8000-000000000002'),
('66000000-0000-4000-8000-000000000005', 'field_responder', 'Field John', 'FLD-001', '1234', '55000000-0000-4000-8000-000000000001'),
('66000000-0000-4000-8000-000000000006', 'field_responder', 'Field Ali', 'FLD-002', '1234', '55000000-0000-4000-8000-000000000002')
ON CONFLICT (id) DO UPDATE SET
role = excluded.role,
full_name = excluded.full_name,
member_id = excluded.member_id,
pin = excluded.pin,
station_id = excluded.station_id;

-- 3. ADD 3 TEAMS WITH ZONES
INSERT INTO public.teams (id, name, station_id, team_lead_id, zone_name, status)
VALUES
('77000000-0000-4000-8000-000000000001', 'Alpha Boat Team', '55000000-0000-4000-8000-000000000001', '66000000-0000-4000-8000-000000000003', 'Zone A - Shah Alam North', 'available'),
('77000000-0000-4000-8000-000000000002', 'Beta Land Team', '55000000-0000-4000-8000-000000000002', '66000000-0000-4000-8000-000000000004', 'Zone B - Klang Central', 'deployed'),
('77000000-0000-4000-8000-000000000003', 'Beta Rescue Team', '55000000-0000-4000-8000-000000000002', '66000000-0000-4000-8000-000000000004', 'Zone C - Port Klang', 'available')
ON CONFLICT (id) DO NOTHING;

-- 4. ADD EQUIPMENT
INSERT INTO public.equipment (id, name, team_id, status, quantity)
VALUES
('88000000-0000-4000-8000-000000000001', 'Rescue Boat', '77000000-0000-4000-8000-000000000001', 'operational', 1),
('88000000-0000-4000-8000-000000000002', 'Life Vests', '77000000-0000-4000-8000-000000000001', 'operational', 10),
('88000000-0000-4000-8000-000000000003', '4x4 Truck', '77000000-0000-4000-8000-000000000002', 'maintenance', 1),
('88000000-0000-4000-8000-000000000004', 'First Aid Kit', '77000000-0000-4000-8000-000000000003', 'operational', 5)
ON CONFLICT (id) DO NOTHING;

-- 5. ADD 8 SAMPLE CASES (All priorities, 2 duplicates, 1 offline)
INSERT INTO public.cases (id, case_ref, title, priority, status, latitude, longitude, assigned_team_id, is_duplicate, is_offline_sync)
VALUES
-- P1 (Critical) - Offline origin
('99000000-0000-4000-8000-000000000001', 'CASE-001', 'Elderly trapped on roof', 'P1', 'pending', 3.0738, 101.5183, NULL, false, true),
-- P1 (Critical)
('99000000-0000-4000-8000-000000000002', 'CASE-002', 'Medical emergency at shelter', 'P1', 'assigned', 3.0449, 101.4456, '77000000-0000-4000-8000-000000000002', false, false),
-- P2 (High)
('99000000-0000-4000-8000-000000000003', 'CASE-003', 'Family stranded in car', 'P2', 'in_progress', 3.0200, 101.4700, '77000000-0000-4000-8000-000000000001', false, false),
-- P2 (High) - Duplicate of CASE-003 (Same location)
('99000000-0000-4000-8000-000000000004', 'CASE-004', 'Car stuck in flood', 'P2', 'pending', 3.0200, 101.4700, NULL, true, false),
-- P3 (Medium)
('99000000-0000-4000-8000-000000000005', 'CASE-005', 'Need food supplies', 'P3', 'pending', 3.1073, 101.6067, NULL, false, false),
-- P3 (Medium) - Duplicate of CASE-005
('99000000-0000-4000-8000-000000000006', 'CASE-006', 'Running out of water', 'P3', 'pending', 3.1073, 101.6067, NULL, true, false),
-- P4 (Low)
('99000000-0000-4000-8000-000000000007', 'CASE-007', 'Pet rescue needed', 'P4', 'assigned', 2.9898, 101.4300, '77000000-0000-4000-8000-000000000003', false, false),
-- P4 (Low)
('99000000-0000-4000-8000-000000000008', 'CASE-008', 'Power outage report', 'P4', 'resolved', 3.0450, 101.4500, '77000000-0000-4000-8000-000000000003', false, false)
ON CONFLICT (id) DO NOTHING;

-- 6. ADD 3 ROAD STATUS RECORDS
INSERT INTO public.blocked_roads (id, reporter_id, road_name, note, latitude, longitude, status, verified_by, verified_at)
VALUES
('aa000000-0000-4000-8000-000000000001', '66000000-0000-4000-8000-000000000005', 'Jalan Kebun', 'Flood water 1m high', 3.0200, 101.4700, 'verified', '66000000-0000-4000-8000-000000000003', now() - interval '1 hour'),
('aa000000-0000-4000-8000-000000000002', '66000000-0000-4000-8000-000000000006', 'Jalan Klang Banting', 'Tree fallen across road', 2.9898, 101.4300, 'verified', '66000000-0000-4000-8000-000000000004', now() - interval '3 hours'),
('aa000000-0000-4000-8000-000000000003', '66000000-0000-4000-8000-000000000005', 'Persiaran Kayangan', 'Road collapsed', 3.0450, 101.4500, 'pending', NULL, NULL)
ON CONFLICT (id) DO NOTHING;

-- 7. MAKE THE 6 MEMBERS ABLE TO SIGN IN (RQF-353 + RQF-355)
-- The real login (member_login Edge Function) checks public.responder_members,
-- not profiles.pin. Test PIN for every member: 123456 (6 digits, stored hashed
-- with PBKDF2-HMAC-SHA256, 100,000 rounds, same as admin_create_member).
-- The plain 4-digit PIN in profiles.pin above is not used by the app.
WITH seeded(id, station_id, member_id, email) AS (
VALUES
('66000000-0000-4000-8000-000000000001', 'STN-ALPHA', 'DISP-001', 'disp-001.stn-alpha@members.resqflood.internal'),
('66000000-0000-4000-8000-000000000002', 'STN-BETA', 'DISP-002', 'disp-002.stn-beta@members.resqflood.internal'),
('66000000-0000-4000-8000-000000000003', 'STN-ALPHA', 'LEAD-001', 'lead-001.stn-alpha@members.resqflood.internal'),
('66000000-0000-4000-8000-000000000004', 'STN-BETA', 'LEAD-002', 'lead-002.stn-beta@members.resqflood.internal'),
('66000000-0000-4000-8000-000000000005', 'STN-ALPHA', 'FLD-001', 'fld-001.stn-alpha@members.resqflood.internal'),
('66000000-0000-4000-8000-000000000006', 'STN-BETA', 'FLD-002', 'fld-002.stn-beta@members.resqflood.internal')
), auth_fix AS (
  UPDATE auth.users u
  SET email = s.email,
      email_confirmed_at = COALESCE(u.email_confirmed_at, now()),
      -- Supabase Auth needs empty text (not NULL) in these columns, otherwise the
      -- login service fails with "Database error finding user".
      confirmation_token = COALESCE(u.confirmation_token, ''),
      recovery_token = COALESCE(u.recovery_token, ''),
      email_change = COALESCE(u.email_change, ''),
      email_change_token_new = COALESCE(u.email_change_token_new, ''),
      raw_app_meta_data = jsonb_build_object(
        'provider', 'email', 'providers', jsonb_build_array('email'),
        'member_id', s.member_id, 'station_id', s.station_id,
        'member_role', 'first_responder'),
      raw_user_meta_data = '{"email_verified": true}'::jsonb
  FROM seeded s
  WHERE u.id = s.id::uuid
  RETURNING u.id
)
INSERT INTO public.responder_members (id, station_id, member_id, role, pin_salt, pin_hash, is_active)
SELECT s.id::uuid, s.station_id, s.member_id, 'first_responder',
       '5eed0000000000000000000000000353', '93584ed12b7ceac23b8a0288a19115786b44e0091697f2c888e101290dfe7d32', true
FROM seeded s
ON CONFLICT (id) DO UPDATE SET
  station_id = excluded.station_id,
  member_id = excluded.member_id,
  pin_salt = excluded.pin_salt,
  pin_hash = excluded.pin_hash,
  is_active = true;

-- An email identity, like a member created by the admin_create_member function.
INSERT INTO auth.identities (id, user_id, provider, provider_id, identity_data, last_sign_in_at, created_at, updated_at)
SELECT gen_random_uuid(), u.id, 'email', u.id::text,
       jsonb_build_object('sub', u.id::text, 'email', u.email,
                          'email_verified', false, 'phone_verified', false),
       now(), now(), now()
FROM auth.users u
WHERE u.id IN (
  '66000000-0000-4000-8000-000000000001','66000000-0000-4000-8000-000000000002',
  '66000000-0000-4000-8000-000000000003','66000000-0000-4000-8000-000000000004',
  '66000000-0000-4000-8000-000000000005','66000000-0000-4000-8000-000000000006'
)
AND NOT EXISTS (
  SELECT 1 FROM auth.identities i WHERE i.user_id = u.id AND i.provider = 'email'
);

-- Seeded responders must be approved to read cases and equipment.
UPDATE public.profiles
SET approval_status = 'approved', is_active = true
WHERE id IN (
  '66000000-0000-4000-8000-000000000001','66000000-0000-4000-8000-000000000002',
  '66000000-0000-4000-8000-000000000003','66000000-0000-4000-8000-000000000004',
  '66000000-0000-4000-8000-000000000005','66000000-0000-4000-8000-000000000006'
);

commit;