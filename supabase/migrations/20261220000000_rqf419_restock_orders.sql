-- RQF-419: emergency restock orders.
--
-- Part 1 adds the columns the app writes. On the hosted project they already
-- exist, so this part changes nothing there. On a fresh database it is needed.
--
-- Part 2 closes open access. A seed file used in this story had created
-- policies "using (true)" for the anon role, so anyone, even without signing
-- in, could read and insert stock movements and restock orders (supplier
-- contacts included) and read stock items. Managers keep their normal access
-- through the tenant_* policies that check private.manager_scope.

-- Part 1: columns
alter table public.restock_orders
  add column if not exists item_name text,
  add column if not exists unit text default 'pcs',
  add column if not exists urgency text default 'emergency',
  add column if not exists supplier_contact text,
  add column if not exists notes text,
  add column if not exists supplier_notified boolean default false,
  add column if not exists command_notified boolean default false,
  add column if not exists notification_method text default 'pending';

-- Part 2: close open access
drop policy if exists "Allow read restock_orders" on public.restock_orders;
drop policy if exists "Allow insert restock_orders" on public.restock_orders;
drop policy if exists "Allow read stock_movements" on public.stock_movements;
drop policy if exists "Allow insert stock_movements" on public.stock_movements;
drop policy if exists "Allow read stock_items" on public.stock_items;

revoke all on public.restock_orders from anon;
revoke all on public.stock_movements from anon;
revoke all on public.stock_items from anon;
