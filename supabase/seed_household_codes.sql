-- RQF-430: 5 sample households for testing the check-in scanner.
--
-- Run it after the migration 20261224020000_rqf430_household_code.sql.
-- These sample accounts have no phone or email, so nobody can sign in to them.
-- It never changes real accounts and is safe to run more than once.
BEGIN;

INSERT INTO auth.users
  (id, instance_id, aud, role, created_at, updated_at,
   confirmation_token, recovery_token, email_change, email_change_token_new)
SELECT id, '00000000-0000-0000-0000-000000000000', 'authenticated',
       'authenticated', now(), now(), '', '', '', ''
FROM (VALUES
  ('43000000-0000-4000-8000-000000000001'::uuid),
  ('43000000-0000-4000-8000-000000000002'::uuid),
  ('43000000-0000-4000-8000-000000000003'::uuid),
  ('43000000-0000-4000-8000-000000000004'::uuid),
  ('43000000-0000-4000-8000-000000000005'::uuid)
) AS sample(id)
ON CONFLICT (id) DO NOTHING;

-- children includes infants.
INSERT INTO public.profiles
  (id, role, full_name, elderly, adults, children, infants, disabled,
   medical_notes, mobility_notes)
VALUES
  ('43000000-0000-4000-8000-000000000001', 'resident', 'RQF-430 Sample 1',
   1, 2, 3, 1, 0, 'Diabetic, needs insulin', ''),
  ('43000000-0000-4000-8000-000000000002', 'resident', 'RQF-430 Sample 2',
   0, 2, 0, 0, 0, '', ''),
  ('43000000-0000-4000-8000-000000000003', 'resident', 'RQF-430 Sample 3',
   2, 0, 0, 0, 1, 'High blood pressure', 'Uses a wheelchair'),
  ('43000000-0000-4000-8000-000000000004', 'resident', 'RQF-430 Sample 4',
   0, 1, 2, 2, 0, 'Baby formula needed', ''),
  ('43000000-0000-4000-8000-000000000005', 'resident', 'RQF-430 Sample 5',
   0, 4, 1, 0, 1, '', 'Needs help on stairs')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.household_codes (resident_id, code)
VALUES
  ('43000000-0000-4000-8000-000000000001', 'HH-8402'),
  ('43000000-0000-4000-8000-000000000002', 'HH-1157'),
  ('43000000-0000-4000-8000-000000000003', 'HH-3926'),
  ('43000000-0000-4000-8000-000000000004', 'HH-5073'),
  ('43000000-0000-4000-8000-000000000005', 'HH-9418')
ON CONFLICT (resident_id) DO NOTHING;

COMMIT;
