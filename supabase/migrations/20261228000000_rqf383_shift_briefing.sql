-- RQF-383: shift briefing view and shift_logs rules. Safe to run twice.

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

-- Older rules let every signed-in user (residents too) read and write.
drop policy if exists "Allow authenticated insert shift_logs" on public.shift_logs;
drop policy if exists "Allow authenticated select shift_logs" on public.shift_logs;
drop policy if exists "Authenticated users can read shift logs" on public.shift_logs;
drop policy if exists "Authenticated users can insert shift logs" on public.shift_logs;
drop policy if exists "Authors can update shift logs" on public.shift_logs;

drop policy if exists shift_logs_responder_read on public.shift_logs;
create policy shift_logs_responder_read on public.shift_logs
  for select to authenticated
  using (private.active_responder());

drop policy if exists shift_logs_responder_insert on public.shift_logs;
create policy shift_logs_responder_insert on public.shift_logs
  for insert to authenticated
  with check (private.active_responder() and created_by = auth.uid());

revoke all on public.shift_logs from anon, authenticated;
grant select, insert on public.shift_logs to authenticated;

-- One row with the last 24 hours of logged data. Only approved responders
-- get the row, and the table rules of the caller still apply.
-- to_jsonb(...) ->> 'x' also works if a column does not exist.
create or replace view public.v_shift_briefing_data
with (security_invoker = true) as
select
  (select coalesce(jsonb_agg(jsonb_build_object(
      'id', c.id,
      'case_ref', c.case_ref,
      'title', c.title,
      'status', c.status,
      'priority', c.priority,
      'latest_note', (
        select coalesce(nullif(u.note, ''), to_jsonb(u) ->> 'message')
        from public.case_updates u
        where u.case_id = c.id
          and u.created_at >= now() - interval '24 hours'
        order by u.created_at desc
        limit 1)
    ) order by c.priority, c.created_at desc), '[]'::jsonb)
   from public.cases c
   where c.created_at >= now() - interval '24 hours'
      or exists (
        select 1 from public.case_updates u
        where u.case_id = c.id
          and u.created_at >= now() - interval '24 hours')
  ) as cases,
  (select coalesce(jsonb_agg(jsonb_build_object(
      'id', c.id,
      'case_ref', c.case_ref,
      'title', c.title,
      'status', c.status,
      'priority', c.priority
    ) order by c.priority, c.created_at), '[]'::jsonb)
   from public.cases c
   where coalesce(c.status, 'pending')
           not in ('resolved', 'completed', 'closed', 'cancelled')
     and coalesce(c.is_duplicate, false) = false
  ) as open_issues,
  (select coalesce(jsonb_agg(jsonb_build_object(
      'road_name', r.road_name,
      'status', r.status,
      'hazard_type', r.hazard_type,
      'severity', r.severity,
      'note', r.note
    ) order by r.updated_at desc), '[]'::jsonb)
   from public.blocked_roads r
   where greatest(r.created_at, r.updated_at, r.verified_at)
           >= now() - interval '24 hours'
  ) as road_changes,
  (select coalesce(jsonb_agg(jsonb_build_object(
      'name', e.name,
      'status', e.status,
      'readiness', to_jsonb(e) ->> 'readiness_status',
      'notes', to_jsonb(e) ->> 'readiness_notes'
    ) order by e.name), '[]'::jsonb)
   from public.equipment e
   where coalesce(e.status, 'operational') <> 'operational'
      or coalesce(to_jsonb(e) ->> 'readiness_status', 'unchecked')
           not in ('ready', 'unchecked')
  ) as equipment_problems
where private.active_responder();

revoke all on public.v_shift_briefing_data from anon, authenticated;
grant select on public.v_shift_briefing_data to authenticated;
