-- RQF-390: pre-shift readiness checklist. Safe to run twice.
alter table public.equipment
  add column if not exists fuel_battery_ok boolean,
  add column if not exists life_jackets_ok boolean,
  add column if not exists first_aid_ok boolean,
  add column if not exists comms_ok boolean,
  add column if not exists readiness_status text not null default 'unchecked',
  add column if not exists last_readiness_check_at timestamptz,
  add column if not exists readiness_notes text;

alter table public.equipment
  drop constraint if exists equipment_readiness_status_check;
alter table public.equipment
  add constraint equipment_readiness_status_check
  check (readiness_status in ('unchecked', 'ready', 'low_readiness', 'unready'));
