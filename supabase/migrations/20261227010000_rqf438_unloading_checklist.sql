-- RQF-438: unloading checklist and proof of delivery.
-- The three tables already exist on the hosted database. This file puts them
-- in the repo and replaces their open "any signed-in user" policies with
-- policies that limit every row to the manager of that convoy's shelter.
-- Safe to run twice.

create table if not exists public.convoy_cargo (
  id uuid primary key default gen_random_uuid(),
  convoy_id uuid not null references public.convoys(id) on delete cascade,
  item_name text not null,
  unit text default 'pcs',
  expected_quantity numeric not null,
  received_quantity numeric,
  damaged_quantity numeric default 0,
  missing_quantity numeric default 0,
  storage_note text,
  is_checked boolean default false,
  checked_by uuid references auth.users(id),
  checked_at timestamptz,
  created_at timestamptz default now()
);

create table if not exists public.convoy_unloading_checklists (
  id uuid primary key default gen_random_uuid(),
  convoy_id uuid not null unique references public.convoys(id) on delete cascade,
  general_notes text,
  is_complete boolean default false,
  confirmed_by uuid references auth.users(id),
  confirmed_at timestamptz,
  created_at timestamptz default now()
);

create table if not exists public.proof_of_delivery (
  id uuid primary key default gen_random_uuid(),
  convoy_id uuid not null references public.convoys(id) on delete cascade,
  received_by text not null,
  notes text,
  signature text,
  submitted_by uuid references auth.users(id),
  submitted_at timestamptz default now()
);

-- One proof of delivery per convoy.
create unique index if not exists proof_of_delivery_convoy_key
  on public.proof_of_delivery (convoy_id);

-- Quantities cannot be negative, and received + damaged + missing cannot be
-- more than expected.
alter table public.convoy_cargo
  drop constraint if exists convoy_cargo_quantities_check;
alter table public.convoy_cargo
  add constraint convoy_cargo_quantities_check check (
    expected_quantity >= 0
    and coalesce(received_quantity, 0) >= 0
    and coalesce(damaged_quantity, 0) >= 0
    and coalesce(missing_quantity, 0) >= 0
    and coalesce(received_quantity, 0) + coalesce(damaged_quantity, 0)
        + coalesce(missing_quantity, 0) <= expected_quantity
  );

alter table public.convoy_cargo enable row level security;
alter table public.convoy_unloading_checklists enable row level security;
alter table public.proof_of_delivery enable row level security;

-- Remove the open policies.
drop policy if exists "Allow authenticated all convoy_cargo" on public.convoy_cargo;
drop policy if exists "Allow manager write convoy_cargo" on public.convoy_cargo;
drop policy if exists "Allow responder read convoy_cargo" on public.convoy_cargo;
drop policy if exists "Allow manager write checklists" on public.convoy_unloading_checklists;
drop policy if exists "Allow manager read checklists" on public.convoy_unloading_checklists;
drop policy if exists "Allow authenticated insert pod" on public.proof_of_delivery;
drop policy if exists "Allow authenticated read pod" on public.proof_of_delivery;

-- Cargo: the manager of the convoy's shelter reads and edits it.
drop policy if exists cargo_manager_read on public.convoy_cargo;
create policy cargo_manager_read on public.convoy_cargo
  for select to authenticated
  using (exists (
    select 1 from public.convoys c
    where c.id = convoy_id
      and private.manager_scope(c.organisation_id, c.shelter_id)));

drop policy if exists cargo_manager_insert on public.convoy_cargo;
create policy cargo_manager_insert on public.convoy_cargo
  for insert to authenticated
  with check (exists (
    select 1 from public.convoys c
    where c.id = convoy_id
      and private.manager_scope(c.organisation_id, c.shelter_id)));

drop policy if exists cargo_manager_update on public.convoy_cargo;
create policy cargo_manager_update on public.convoy_cargo
  for update to authenticated
  using (exists (
    select 1 from public.convoys c
    where c.id = convoy_id
      and private.manager_scope(c.organisation_id, c.shelter_id)))
  with check (exists (
    select 1 from public.convoys c
    where c.id = convoy_id
      and private.manager_scope(c.organisation_id, c.shelter_id)));

-- Checklist summary.
drop policy if exists checklist_manager_read on public.convoy_unloading_checklists;
create policy checklist_manager_read on public.convoy_unloading_checklists
  for select to authenticated
  using (exists (
    select 1 from public.convoys c
    where c.id = convoy_id
      and private.manager_scope(c.organisation_id, c.shelter_id)));

drop policy if exists checklist_manager_insert on public.convoy_unloading_checklists;
create policy checklist_manager_insert on public.convoy_unloading_checklists
  for insert to authenticated
  with check (exists (
    select 1 from public.convoys c
    where c.id = convoy_id
      and private.manager_scope(c.organisation_id, c.shelter_id)));

drop policy if exists checklist_manager_update on public.convoy_unloading_checklists;
create policy checklist_manager_update on public.convoy_unloading_checklists
  for update to authenticated
  using (exists (
    select 1 from public.convoys c
    where c.id = convoy_id
      and private.manager_scope(c.organisation_id, c.shelter_id)))
  with check (exists (
    select 1 from public.convoys c
    where c.id = convoy_id
      and private.manager_scope(c.organisation_id, c.shelter_id)));

-- Proof of delivery: read by the shelter manager. It can be inserted only
-- after the unloading checklist of that convoy is confirmed.
drop policy if exists pod_manager_read on public.proof_of_delivery;
create policy pod_manager_read on public.proof_of_delivery
  for select to authenticated
  using (exists (
    select 1 from public.convoys c
    where c.id = convoy_id
      and private.manager_scope(c.organisation_id, c.shelter_id)));

drop policy if exists pod_manager_insert on public.proof_of_delivery;
create policy pod_manager_insert on public.proof_of_delivery
  for insert to authenticated
  with check (
    submitted_by = auth.uid()
    and exists (
      select 1 from public.convoys c
      where c.id = convoy_id
        and private.manager_scope(c.organisation_id, c.shelter_id))
    and exists (
      select 1 from public.convoy_unloading_checklists l
      where l.convoy_id = proof_of_delivery.convoy_id
        and l.is_complete = true));

grant select, insert, update on public.convoy_cargo to authenticated;
grant select, insert, update on public.convoy_unloading_checklists to authenticated;
grant select, insert on public.proof_of_delivery to authenticated;

-- A cargo line cannot change after the checklist is confirmed. The database
-- records who checked a line and when.
create or replace function public.convoy_cargo_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if exists (
    select 1 from public.convoy_unloading_checklists l
    where l.convoy_id = old.convoy_id and l.is_complete
  ) then
    raise exception 'The unloading checklist is already confirmed.';
  end if;

  if new.is_checked and not coalesce(old.is_checked, false) then
    new.checked_by := auth.uid();
    new.checked_at := now();
  elsif not coalesce(new.is_checked, false) then
    new.checked_by := null;
    new.checked_at := null;
  end if;
  return new;
end;
$$;

drop trigger if exists convoy_cargo_guard on public.convoy_cargo;
create trigger convoy_cargo_guard
  before update on public.convoy_cargo
  for each row execute function public.convoy_cargo_guard();

-- The checklist can be confirmed only when the convoy has cargo and every
-- line is checked. Once confirmed it stays confirmed.
create or replace function public.convoy_checklist_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and old.is_complete and not coalesce(new.is_complete, false) then
    raise exception 'A confirmed unloading checklist cannot be reopened.';
  end if;

  if new.is_complete then
    if tg_op = 'UPDATE' and old.is_complete then
      raise exception 'The unloading checklist is already confirmed.';
    end if;
    if not exists (
      select 1 from public.convoy_cargo g where g.convoy_id = new.convoy_id
    ) then
      raise exception 'This convoy has no cargo list to check.';
    end if;
    if exists (
      select 1 from public.convoy_cargo g
      where g.convoy_id = new.convoy_id and not coalesce(g.is_checked, false)
    ) then
      raise exception 'Check every cargo item before confirming.';
    end if;
    new.confirmed_by := auth.uid();
    new.confirmed_at := now();
  end if;
  return new;
end;
$$;

drop trigger if exists convoy_checklist_guard on public.convoy_unloading_checklists;
create trigger convoy_checklist_guard
  before insert or update on public.convoy_unloading_checklists
  for each row execute function public.convoy_checklist_guard();
