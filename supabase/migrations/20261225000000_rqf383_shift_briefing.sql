-- RQF-383: Shift Briefing SQL view and shift_logs persistence

create table if not exists public.shift_logs (
  id uuid primary key default gen_random_uuid(),
  created_by uuid references auth.users (id) on delete set null,
  shift_start timestamptz not null,
  shift_end timestamptz not null,
  summary_text text not null,
  source_snapshot jsonb not null default '{}'::jsonb,
  used_ai boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.shift_logs enable row level security;

drop policy if exists "Authenticated users can read shift logs" on public.shift_logs;
create policy "Authenticated users can read shift logs"
  on public.shift_logs for select
  to authenticated
  using (true);

drop policy if exists "Authenticated users can insert shift logs" on public.shift_logs;
create policy "Authenticated users can insert shift logs"
  on public.shift_logs for insert
  to authenticated
  with check (auth.uid() = created_by or created_by is null);

drop policy if exists "Authors can update shift logs" on public.shift_logs;
create policy "Authors can update shift logs"
  on public.shift_logs for update
  to authenticated
  using (auth.uid() = created_by or created_by is null);

-- View collecting logged shift activity (cases, open issues, road changes, equipment)
create or replace view public.v_shift_briefing_data as
select
  (select coalesce(jsonb_agg(jsonb_build_object(
    'id', id,
    'case_ref', case_ref,
    'title', title,
    'status', status,
    'priority', priority,
    'updated_at', updated_at
  ) order by updated_at desc), '[]'::jsonb)
   from public.rescue_cases
   where updated_at >= now() - interval '24 hours') as cases,
  (select coalesce(jsonb_agg(jsonb_build_object(
    'id', id,
    'case_ref', case_ref,
    'title', title,
    'priority', priority
  ) order by priority asc), '[]'::jsonb)
   from public.rescue_cases
   where status <> 'resolved') as open_issues,
  (select coalesce(jsonb_agg(jsonb_build_object(
    'id', id,
    'road_name', road_name,
    'hazard_type', hazard_type,
    'severity', severity,
    'note', note,
    'updated_at', updated_at
  ) order by updated_at desc), '[]'::jsonb)
   from public.road_status
   where updated_at >= now() - interval '24 hours') as road_changes;

grant select on public.v_shift_briefing_data to authenticated;