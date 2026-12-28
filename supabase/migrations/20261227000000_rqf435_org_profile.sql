-- RQF-435: organisation profile and recognition status.
-- Safe to run twice. The columns already exist on the hosted database;
-- this file makes them part of the repo and adds two safety rules.

alter table public.organisations
  add column if not exists registration_number text,
  add column if not exists recognition_status text default 'active_field_pass',
  add column if not exists recognition_expires_at timestamptz,
  add column if not exists authorised_zones text[] default '{}',
  add column if not exists capabilities text[] default '{}',
  add column if not exists equipment text[] default '{}';

-- Only the known recognition statuses are allowed.
alter table public.organisations
  drop constraint if exists organisations_recognition_status_check;
alter table public.organisations
  add constraint organisations_recognition_status_check
  check (recognition_status in ('nadma_verified', 'active_field_pass', 'pending'))
  not valid;
alter table public.organisations
  validate constraint organisations_recognition_status_check;

-- Registration numbers, zones and equipment must not be readable by every
-- signed-in user (residents too). Managers keep reading their own
-- organisation through organisations_read_own.
drop policy if exists "Allow authenticated read organisations" on public.organisations;
