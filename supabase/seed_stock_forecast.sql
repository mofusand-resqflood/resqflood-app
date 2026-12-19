-- ResQFlood | Shelter Manager | Stock forecast seed (RQF-419)
-- Allowed stock_movements.reason values: received, issued, adjustment.
-- Creates burn-rate movements for 5 stock items so each has < 12h left.

-- 1. Grants / RLS for forecast + restock order
grant select, insert on public.stock_movements to authenticated, anon;
grant select, insert on public.restock_orders to authenticated, anon;
grant select on public.stock_items to authenticated, anon;

alter table public.stock_movements enable row level security;

drop policy if exists "Allow read stock_movements" on public.stock_movements;
create policy "Allow read stock_movements"
on public.stock_movements for select
to authenticated, anon
using (true);

drop policy if exists "Allow insert stock_movements" on public.stock_movements;
create policy "Allow insert stock_movements"
on public.stock_movements for insert
to authenticated, anon
with check (true);

alter table public.restock_orders enable row level security;

drop policy if exists "Allow read restock_orders" on public.restock_orders;
create policy "Allow read restock_orders"
on public.restock_orders for select
to authenticated, anon
using (true);

drop policy if exists "Allow insert restock_orders" on public.restock_orders;
create policy "Allow insert restock_orders"
on public.restock_orders for insert
to authenticated, anon
with check (true);

-- 2. Ensure restock_orders has required columns
alter table public.restock_orders
  add column if not exists organisation_id uuid,
  add column if not exists shelter_id uuid,
  add column if not exists stock_item_id uuid,
  add column if not exists item_name text,
  add column if not exists quantity numeric,
  add column if not exists unit text default 'pcs',
  add column if not exists urgency text default 'emergency',
  add column if not exists supplier_contact text,
  add column if not exists notes text,
  add column if not exists status text default 'dispatched',
  add column if not exists supplier_notified boolean default false,
  add column if not exists command_notified boolean default false,
  add column if not exists notification_method text default 'placeholder',
  add column if not exists created_by uuid,
  add column if not exists created_at timestamptz default now();

-- 3. Seed 5 burn-rate movements
-- Window is 24h. hours_left = quantity / (consumed / 24).
-- Issuing 3x current quantity gives burn = 3q/24 = q/8 => 8 hours left (<12h).
do $$
declare
  actor uuid;
  rec record;
begin
  -- created_by is NOT NULL on stock_movements
  select id into actor
  from public.profiles
  order by created_at asc
  limit 1;

  if actor is null then
    select id into actor
    from auth.users
    order by created_at asc
    limit 1;
  end if;

  if actor is null then
    raise notice 'No profile/auth user available for created_by; skipping seed.';
    return;
  end if;

  for rec in
    select
      si.id,
      si.quantity,
      si.shelter_id,
      coalesce(si.organisation_id, sh.organisation_id) as org_id
    from public.stock_items si
    left join public.shelters sh on sh.id = si.shelter_id
    where si.quantity > 0
    order by si.name
    limit 5
  loop
    if rec.org_id is null then
      continue;
    end if;

    -- Keep seed stable if re-run: remove previous issued rows for this item in 24h
    delete from public.stock_movements
    where stock_item_id = rec.id
      and reason = 'issued'
      and created_at >= now() - interval '24 hours';

    insert into public.stock_movements (
      id,
      stock_item_id,
      organisation_id,
      shelter_id,
      delta,
      reason,
      created_by,
      created_at
    )
    values (
      gen_random_uuid(),
      rec.id,
      rec.org_id,
      rec.shelter_id,
      -greatest(rec.quantity::numeric * 3, 3),
      'issued',
      actor,
      now() - interval '1 hour'
    );
  end loop;
end $$;