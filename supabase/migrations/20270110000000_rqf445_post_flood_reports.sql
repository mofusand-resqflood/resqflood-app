-- RQF-445: post-flood recovery reports with one private photo.
-- The table may already exist. Its rows are kept.

create table if not exists public.post_flood_reports (
  id uuid primary key default gen_random_uuid(),
  client_id text not null unique,
  request_id text,
  user_id uuid not null references auth.users (id) on delete cascade,
  electricity_ok boolean not null default false,
  clean_water_ok boolean not null default false,
  road_access_ok boolean not null default false,
  structural_damage boolean not null default false,
  notes text,
  photo_path text,
  latitude double precision,
  longitude double precision,
  reported_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

alter table public.post_flood_reports enable row level security;

revoke all on public.post_flood_reports from anon, authenticated;
grant select, insert on public.post_flood_reports to authenticated;

-- A coordinator is an approved, active dispatcher or team lead.
create or replace function private.recovery_coordinator()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid()
      and is_active is true
      and approval_status = 'approved'
      and role in ('dispatcher', 'team_lead')
  );
$$;

revoke all on function private.recovery_coordinator() from public, anon;
grant execute on function private.recovery_coordinator() to authenticated;

drop policy if exists "Residents can insert own recovery reports" on public.post_flood_reports;
drop policy if exists "Residents can view own recovery reports" on public.post_flood_reports;
drop policy if exists "Residents can insert own post_flood_reports" on public.post_flood_reports;
drop policy if exists "Residents can view own post_flood_reports" on public.post_flood_reports;
drop policy if exists "Coordinators view recovery reports" on public.post_flood_reports;

create policy "Residents can insert own recovery reports"
  on public.post_flood_reports for insert to authenticated
  with check (auth.uid() = user_id);

create policy "Residents can view own recovery reports"
  on public.post_flood_reports for select to authenticated
  using (auth.uid() = user_id);

create policy "Coordinators view recovery reports"
  on public.post_flood_reports for select to authenticated
  using (private.recovery_coordinator());

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('recovery-photos', 'recovery-photos', false, 5242880,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists "recovery_photos_upload" on storage.objects;
drop policy if exists "recovery_photos_read" on storage.objects;

create policy "recovery_photos_upload"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'recovery-photos'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy "recovery_photos_read"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'recovery-photos'
    and (
      (storage.foldername(name))[1] = auth.uid()::text
      or private.recovery_coordinator()
    )
  );
