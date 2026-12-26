ALTER TABLE public.equipment
  ADD COLUMN IF NOT EXISTS fuel_battery_ok boolean,
  ADD COLUMN IF NOT EXISTS life_jackets_ok boolean,
  ADD COLUMN IF NOT EXISTS first_aid_ok boolean,
  ADD COLUMN IF NOT EXISTS comms_ok boolean,
  ADD COLUMN IF NOT EXISTS readiness_status text NOT NULL DEFAULT 'unchecked',
  ADD COLUMN IF NOT EXISTS last_readiness_check_at timestamptz,
  ADD COLUMN IF NOT EXISTS readiness_notes text;