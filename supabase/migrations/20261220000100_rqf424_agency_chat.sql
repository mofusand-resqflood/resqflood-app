-- RQF-424 | Agency chat: district + agency channels, unread markers, RLS.
--
-- The hosted database already has most of this (created by hand from the
-- Supabase SQL editor), but it was never saved in the repo. This file records
-- it, so every environment gets the same structure. It is safe to run again.
--
-- One real fix is included: can_access_chat_channel() used to check only the
-- profile row, so a manager who was still PENDING approval could read the
-- agency and district channels and their messages. It now needs an approved,
-- active Shelter Manager row, like every other table (private.manager_scope).
--
-- Rules:
--   agency channel   -> readable by approved managers of that organisation
--   district channel -> readable by approved managers whose profile district
--                       is the same
--   a manager can only post as themselves, in a channel they can read.

-- 1. Columns the chat code uses -------------------------------------------
alter table public.chat_channels
  add column if not exists channel_type text not null default 'agency',
  add column if not exists district text,
  add column if not exists description text;

alter table public.chat_channels
  alter column organisation_id drop not null,
  alter column shelter_id drop not null;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.chat_channels'::regclass
      and conname = 'chat_channels_channel_type_check'
  ) then
    alter table public.chat_channels
      add constraint chat_channels_channel_type_check
      check (channel_type in ('district', 'agency'));
  end if;
end $$;

alter table public.chat_messages
  add column if not exists sender_id uuid,
  add column if not exists sender_name text default 'Manager',
  add column if not exists sender_role text default 'shelter_manager';

alter table public.chat_messages
  alter column organisation_id drop not null,
  alter column shelter_id drop not null;

-- 2. Read markers (one row per user and channel) ---------------------------
create table if not exists public.chat_channel_reads (
  user_id uuid not null references auth.users (id) on delete cascade,
  channel_id uuid not null references public.chat_channels (id) on delete cascade,
  last_read_at timestamptz not null default now(),
  primary key (user_id, channel_id)
);

alter table public.chat_channel_reads enable row level security;

drop policy if exists "own reads" on public.chat_channel_reads;
create policy "own reads" on public.chat_channel_reads
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- 3. Who may use a channel -------------------------------------------------
create or replace function public.can_access_chat_channel(p_channel_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.chat_channels c
    join public.profiles p
      on p.id = auth.uid()
     and p.role = 'shelter_manager'
     and p.is_active is true
    join public.shelter_managers m
      on m.id = p.id
     and m.approval_status = 'approved'
     and m.is_active
    where c.id = p_channel_id
      and (
        (c.channel_type = 'agency'
          and c.organisation_id is not null
          and c.organisation_id = m.organisation_id)
        or
        (c.channel_type = 'district'
          and c.district is not null
          and p.district is not null
          and c.district = p.district)
      )
  );
$$;

revoke all on function public.can_access_chat_channel(uuid) from public, anon;
grant execute on function public.can_access_chat_channel(uuid) to authenticated;

-- 4. Row Level Security ----------------------------------------------------
alter table public.chat_channels enable row level security;
alter table public.chat_messages enable row level security;

drop policy if exists "read accessible channels" on public.chat_channels;
create policy "read accessible channels" on public.chat_channels
  for select to authenticated
  using (public.can_access_chat_channel(id));

drop policy if exists "read accessible messages" on public.chat_messages;
create policy "read accessible messages" on public.chat_messages
  for select to authenticated
  using (public.can_access_chat_channel(channel_id));

drop policy if exists "insert accessible messages" on public.chat_messages;
create policy "insert accessible messages" on public.chat_messages
  for insert to authenticated
  with check (
    sender_id = auth.uid()
    and public.can_access_chat_channel(channel_id)
  );

-- Nobody who is not signed in has any access to chat.
revoke all on table public.chat_channels from anon;
revoke all on table public.chat_messages from anon;
revoke all on table public.chat_channel_reads from anon;

grant select, insert, update on table public.chat_channel_reads to authenticated;

-- 5. Realtime: new messages and channels reach open screens ----------------
do $$
declare
  t text;
begin
  foreach t in array array['chat_messages', 'chat_channels'] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- 6. Starter channels (skipped when they already exist) --------------------
insert into public.chat_channels (id, organisation_id, name, channel_type, district, description)
select 'c0000000-0000-4000-8000-000000000001', o.id, 'Red Crescent Agency', 'agency', null,
       'Agency coordination channel'
from public.organisations o
where o.id = '10000000-0000-4000-8000-000000000001'
on conflict (id) do nothing;

insert into public.chat_channels (id, organisation_id, name, channel_type, district, description)
select 'c0000000-0000-4000-8000-000000000003', o.id, 'Mercy Agency', 'agency', null,
       'Mercy Malaysia coordination channel'
from public.organisations o
where o.id = '10000000-0000-4000-8000-000000000002'
on conflict (id) do nothing;

insert into public.chat_channels (id, organisation_id, name, channel_type, district, description)
values ('c0000000-0000-4000-8000-000000000002', null, 'Shah Alam District', 'district',
        'Shah Alam', 'District shelter managers channel')
on conflict (id) do nothing;
