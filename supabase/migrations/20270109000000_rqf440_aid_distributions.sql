-- RQF-440: aid handouts logged against an anonymous household ID.
-- The table may already exist. Its rows are kept.

create table if not exists public.aid_distributions (
  id uuid primary key default gen_random_uuid(),
  shelter_id uuid references public.shelters (id) on delete cascade,
  household_code text not null,
  stock_item_id uuid references public.stock_items (id) on delete set null,
  item_name text not null,
  quantity integer not null check (quantity > 0),
  notes text,
  distributed_by uuid references auth.users (id) on delete set null,
  distributed_at timestamptz not null default now()
);

create index if not exists idx_aid_distributions_household_code
  on public.aid_distributions (household_code, distributed_at desc);

alter table public.aid_distributions enable row level security;

-- Only approved shelter managers can read. Nobody writes to the table directly.
revoke all on public.aid_distributions from anon, authenticated;
grant select on public.aid_distributions to authenticated;

drop policy if exists "Authenticated users can read aid distributions"
  on public.aid_distributions;
drop policy if exists "Authenticated users can insert aid distributions"
  on public.aid_distributions;
drop policy if exists "Approved managers read aid distributions"
  on public.aid_distributions;

-- Every approved manager sees every shelter's handouts, so a household that
-- moves to another shelter is not given the same item twice.
create policy "Approved managers read aid distributions"
  on public.aid_distributions for select to authenticated
  using (private.is_approved_shelter_manager());

-- Takes the stock, saves the stock movement and logs the handout in one step.
create or replace function public.log_aid_distribution(
  p_household_code text,
  p_item_name text,
  p_quantity integer,
  p_stock_item_id uuid default null,
  p_notes text default null
)
returns public.aid_distributions
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_manager public.shelter_managers%rowtype;
  v_item public.stock_items%rowtype;
  v_row public.aid_distributions%rowtype;
  v_code text := upper(btrim(coalesce(p_household_code, '')));
  v_name text := btrim(coalesce(p_item_name, ''));
begin
  select * into v_manager from public.shelter_managers where id = auth.uid();
  if not found
     or not private.manager_scope(v_manager.organisation_id, v_manager.shelter_id)
  then
    raise exception 'You are not authorised to manage this shelter.'
      using errcode = '42501';
  end if;

  if not exists (select 1 from public.household_codes where code = v_code) then
    raise exception 'No household was found for %.', v_code using errcode = 'P0002';
  end if;

  if p_quantity is null or p_quantity <= 0 then
    raise exception 'Quantity must be 1 or more.' using errcode = '22023';
  end if;

  if p_stock_item_id is not null then
    select * into v_item from public.stock_items
    where id = p_stock_item_id
      and organisation_id = v_manager.organisation_id
      and shelter_id = v_manager.shelter_id
    for update;
    if not found then
      raise exception 'Stock item not found.' using errcode = 'P0002';
    end if;
    if v_item.quantity < p_quantity then
      raise exception 'Only % left in stock for %.', trim_scale(v_item.quantity), v_item.name
        using errcode = '22003';
    end if;
    v_name := v_item.name;

    update public.stock_items
    set quantity = quantity - p_quantity, updated_at = now()
    where id = v_item.id;

    insert into public.stock_movements
      (organisation_id, shelter_id, stock_item_id, delta, reason, created_by)
    values
      (v_item.organisation_id, v_item.shelter_id, v_item.id, -p_quantity, 'issued', auth.uid());
  end if;

  if v_name = '' then
    raise exception 'Enter an item name.' using errcode = '22023';
  end if;

  insert into public.aid_distributions
    (shelter_id, household_code, stock_item_id, item_name, quantity, notes, distributed_by)
  values
    (v_manager.shelter_id, v_code, p_stock_item_id, v_name, p_quantity,
     nullif(btrim(coalesce(p_notes, '')), ''), auth.uid())
  returning * into v_row;

  return v_row;
end;
$$;

revoke all on function public.log_aid_distribution(text, text, integer, uuid, text)
  from public, anon;
grant execute on function public.log_aid_distribution(text, text, integer, uuid, text)
  to authenticated;
