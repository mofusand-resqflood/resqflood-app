-- RQF-443: dispatcher / team lead approval of aid pledges.
-- Safe to run on a database that already has some of these objects.

alter table public.aid_pledges
  add column if not exists rejection_reason text,
  add column if not exists reviewed_by uuid references auth.users (id),
  add column if not exists reviewed_at timestamptz;

alter table public.aid_pledges drop constraint if exists aid_pledges_status_check;
alter table public.aid_pledges add constraint aid_pledges_status_check
  check (status in ('pledged', 'in_transit', 'delivered', 'cancelled', 'rejected'));

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'aid_pledges'
  ) then
    alter publication supabase_realtime add table public.aid_pledges;
  end if;
end $$;

-- An approved, active dispatcher or team lead.
create or replace function private.pledge_reviewer()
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

revoke all on function private.pledge_reviewer() from public, anon;
grant execute on function private.pledge_reviewer() to authenticated;

-- Older policies let any dispatcher or team lead in, approved or not.
drop policy if exists "aid_pledges_approver_select" on public.aid_pledges;
drop policy if exists "aid_pledges_approver_update" on public.aid_pledges;
drop policy if exists "Dispatchers and team leads can view aid pledges" on public.aid_pledges;
drop policy if exists "Dispatchers and team leads can view offered pledges" on public.aid_pledges;
drop policy if exists "Dispatchers and team leads can review offered pledges" on public.aid_pledges;

create policy "Dispatchers and team leads can view aid pledges"
  on public.aid_pledges for select to authenticated
  using (private.pledge_reviewer());

create policy "Dispatchers and team leads can review offered pledges"
  on public.aid_pledges for update to authenticated
  using (status = 'pledged' and private.pledge_reviewer())
  with check (
    private.pledge_reviewer()
    and reviewed_by = auth.uid()
    and (
      status = 'in_transit'
      or (status = 'rejected' and length(btrim(coalesce(rejection_reason, ''))) > 0)
    )
  );

-- Shelter managers can update their own pledges, so without this a manager
-- could approve their own pledge. Database functions are not affected.
create or replace function private.guard_pledge_review()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  review_columns text[] := array[
    'status', 'rejection_reason', 'reviewed_by', 'reviewed_at', 'updated_at'];
begin
  if current_user <> 'authenticated' then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.status <> 'pledged' or new.reviewed_by is not null then
      raise exception 'A new pledge must be Offered.' using errcode = '42501';
    end if;
    return new;
  end if;

  if (new.status is distinct from old.status
        and (new.status in ('in_transit', 'rejected') or old.status = 'rejected'))
     or new.rejection_reason is distinct from old.rejection_reason
     or new.reviewed_by is distinct from old.reviewed_by
  then
    if not private.pledge_reviewer() then
      raise exception 'Only a dispatcher or team lead can review a pledge.'
        using errcode = '42501';
    end if;
    if (to_jsonb(new) - review_columns) is distinct from (to_jsonb(old) - review_columns) then
      raise exception 'A review cannot change the pledge itself.'
        using errcode = '42501';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists guard_pledge_review on public.aid_pledges;
create trigger guard_pledge_review
  before insert or update on public.aid_pledges
  for each row execute function private.guard_pledge_review();
