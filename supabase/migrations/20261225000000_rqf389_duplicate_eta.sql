-- RQF-389: duplicate case link and ETA delay broadcast.
-- Run once in the Supabase SQL Editor. Safe to run again.
-- The two columns are already on the hosted database; this file makes new
-- setups match and adds checks on the values.

-- 1. Columns.
alter table public.cases
  add column if not exists duplicate_of_case_id uuid
    references public.cases (id) on delete set null;

alter table public.case_updates
  add column if not exists eta_delay_minutes integer;

-- 2. Checks: a case cannot be its own duplicate, and a delay is 1 to 720
--    minutes (the app uses the same limits).
alter table public.cases
  drop constraint if exists cases_not_own_duplicate_check;
alter table public.cases
  add constraint cases_not_own_duplicate_check
    check (duplicate_of_case_id is null or duplicate_of_case_id <> id);

alter table public.case_updates
  drop constraint if exists case_updates_eta_delay_minutes_check;
alter table public.case_updates
  add constraint case_updates_eta_delay_minutes_check
    check (eta_delay_minutes is null
           or (eta_delay_minutes between 1 and 720));

-- 3. Finding the cases linked to a primary case.
create index if not exists cases_duplicate_of_case_id_idx
  on public.cases (duplicate_of_case_id)
  where duplicate_of_case_id is not null;
