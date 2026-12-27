-- RQF-418: change a stock quantity and write the stock movement in ONE step.
-- Run once in the Supabase SQL Editor. Safe to run again.
--
-- Why a function: if the app updated stock_items and then inserted the
-- stock_movements row as two calls, a failure in between would change the
-- quantity with no movement saved, and two managers tapping together could
-- overwrite each other. Here the row is locked, the quantity and the movement
-- are saved in the same transaction, and a negative quantity is refused.
--
-- The function runs as the caller (security invoker), so the existing row
-- level security still decides which shelter's stock a manager can change.

create or replace function public.adjust_stock_quantity(
  p_item_id uuid,
  p_delta numeric default null,
  p_new_quantity numeric default null,
  p_reason text default null
)
returns numeric
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_item public.stock_items%rowtype;
  v_new numeric;
  v_delta numeric;
  v_reason text;
begin
  if (p_delta is null) = (p_new_quantity is null) then
    raise exception 'Send either a change or a new quantity.'
      using errcode = '22023';
  end if;

  select * into v_item
  from public.stock_items
  where id = p_item_id
  for update;

  if not found then
    raise exception 'Stock item not found.' using errcode = 'P0002';
  end if;

  v_new := coalesce(p_new_quantity, v_item.quantity + p_delta);
  if v_new < 0 then
    raise exception 'Quantity cannot be negative.' using errcode = '22003';
  end if;

  v_delta := v_new - v_item.quantity;
  if v_delta = 0 then
    return v_item.quantity;
  end if;

  v_reason := coalesce(
    p_reason,
    case when v_delta > 0 then 'received' else 'issued' end
  );
  if v_reason not in ('received', 'issued', 'adjustment') then
    raise exception 'Unknown stock movement reason.' using errcode = '22023';
  end if;

  update public.stock_items
  set quantity = v_new,
      updated_at = now()
  where id = p_item_id;

  insert into public.stock_movements (
    organisation_id, shelter_id, stock_item_id, delta, reason, created_by
  ) values (
    v_item.organisation_id, v_item.shelter_id, v_item.id,
    v_delta, v_reason, auth.uid()
  );

  return v_new;
end;
$$;

revoke all on function public.adjust_stock_quantity(uuid, numeric, numeric, text)
  from public, anon;
grant execute on function public.adjust_stock_quantity(uuid, numeric, numeric, text)
  to authenticated;
