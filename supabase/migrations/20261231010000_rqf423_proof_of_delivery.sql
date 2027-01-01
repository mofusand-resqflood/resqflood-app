-- RQF-423: proof of delivery with photo, receiving officer and signature.
-- Safe to run twice.

alter table public.deliveries
  add column if not exists photo_url text,
  add column if not exists receiving_officer_name text,
  add column if not exists signature_url text,
  add column if not exists notes text;

alter table public.convoys drop constraint if exists convoys_status_check;
alter table public.convoys add constraint convoys_status_check check (
  status in ('planned', 'en_route', 'arrived', 'delivered', 'cancelled'));

-- Any signed-in user could read, add and change every delivery. The
-- "tenant_*" policies (manager of that shelter) stay.
drop policy if exists "Allow authenticated insert deliveries" on public.deliveries;
drop policy if exists "Allow authenticated select deliveries" on public.deliveries;
drop policy if exists "Allow authenticated update deliveries" on public.deliveries;

-- Photos and signatures are private: only the manager of that convoy's
-- shelter can add or read them. The first folder is the convoy id.
insert into storage.buckets (id, name, public)
values ('proof-of-delivery', 'proof-of-delivery', false)
on conflict (id) do update set public = false;

drop policy if exists "Allow authenticated uploads to proof-of-delivery bsyl9d_0" on storage.objects;
drop policy if exists "Allow authenticated uploads to proof-of-delivery bsyl9d_1" on storage.objects;
drop policy if exists "Allow authenticated uploads to proof-of-delivery bsyl9d_2" on storage.objects;
drop policy if exists "Authenticated users can upload proof of delivery" on storage.objects;
drop policy if exists "Public can view proof of delivery" on storage.objects;

drop policy if exists pod_files_insert on storage.objects;
create policy pod_files_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'proof-of-delivery'
    and exists (
      select 1 from public.convoys c
      where c.id::text = (storage.foldername(objects.name))[1]
        and private.manager_scope(c.organisation_id, c.shelter_id)));

drop policy if exists pod_files_read on storage.objects;
create policy pod_files_read on storage.objects
  for select to authenticated
  using (
    bucket_id = 'proof-of-delivery'
    and exists (
      select 1 from public.convoys c
      where c.id::text = (storage.foldername(objects.name))[1]
        and private.manager_scope(c.organisation_id, c.shelter_id)));

-- A proof can only be saved through complete_delivery, so the photo and
-- signature cannot be skipped.
drop policy if exists pod_manager_insert on public.proof_of_delivery;
revoke insert on public.proof_of_delivery from anon, authenticated;

create or replace function public.complete_delivery(
  p_convoy_id uuid,
  p_received_by text,
  p_photo_path text,
  p_signature_path text,
  p_aid_pledge_id uuid default null,
  p_notes text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_convoy public.convoys%rowtype;
  v_name text := btrim(coalesce(p_received_by, ''));
  v_notes text := nullif(btrim(coalesce(p_notes, '')), '');
  v_quantity numeric;
  v_labels text[] := array[
    'Loaded', 'Departed Depot', 'In Transit', 'Arrived at PPS', 'Delivered'];
begin
  -- The row lock makes a second tap wait, then fail below.
  select * into v_convoy from public.convoys
  where id = p_convoy_id for update;

  if not found
     or not private.manager_scope(v_convoy.organisation_id, v_convoy.shelter_id)
  then
    raise exception 'You are not authorised to complete this delivery.'
      using errcode = '42501';
  end if;
  if v_convoy.status = 'delivered' or exists (
    select 1 from public.proof_of_delivery where convoy_id = p_convoy_id
  ) then
    raise exception 'This delivery has already been completed.';
  end if;
  if v_convoy.status = 'cancelled' then
    raise exception 'This delivery was cancelled.';
  end if;
  if not exists (
    select 1 from public.convoy_unloading_checklists
    where convoy_id = p_convoy_id and is_complete
  ) then
    raise exception 'Confirm the unloading checklist first.';
  end if;
  if v_name = '' then
    raise exception 'Please enter the receiving officer name.';
  end if;
  if (
    select count(*) from storage.objects o
    where o.bucket_id = 'proof-of-delivery'
      and o.name in (p_photo_path, p_signature_path)
      and o.name like p_convoy_id::text || '/%'
  ) <> 2 then
    raise exception 'A handover photo and a signature are required.';
  end if;

  if p_aid_pledge_id is null then
    if exists (
      select 1 from public.aid_pledges
      where organisation_id = v_convoy.organisation_id
        and shelter_id = v_convoy.shelter_id
        and status in ('pledged', 'in_transit')
    ) then
      raise exception 'Please choose the pledge that was delivered.';
    end if;
  else
    perform 1 from public.aid_pledges
    where id = p_aid_pledge_id
      and organisation_id = v_convoy.organisation_id
      and shelter_id = v_convoy.shelter_id
      and status in ('pledged', 'in_transit')
    for update;
    if not found then
      raise exception 'This pledge is no longer open.';
    end if;
  end if;

  select coalesce(sum(coalesce(
           received_quantity,
           expected_quantity - coalesce(damaged_quantity, 0)
             - coalesce(missing_quantity, 0))), 0)
    into v_quantity
  from public.convoy_cargo where convoy_id = p_convoy_id;
  if v_quantity <= 0 then
    raise exception 'No received items are recorded for this convoy.';
  end if;

  insert into public.proof_of_delivery
    (convoy_id, received_by, notes, signature, submitted_by)
  values (p_convoy_id, v_name, v_notes, p_signature_path, auth.uid());

  -- RQF-429 marks the pledge "delivered" from this row.
  insert into public.deliveries
    (organisation_id, shelter_id, convoy_id, aid_pledge_id, quantity, status,
     received_at, photo_url, receiving_officer_name, signature_url, notes,
     created_by)
  values
    (v_convoy.organisation_id, v_convoy.shelter_id, p_convoy_id,
     p_aid_pledge_id, v_quantity, 'received', now(), p_photo_path, v_name,
     p_signature_path, v_notes, auth.uid());

  -- Finish the delivery steps in order (they cannot be skipped).
  for i in 1..5 loop
    insert into public.convoy_steps
      (organisation_id, shelter_id, convoy_id, step_order, label, status,
       created_by)
    values
      (v_convoy.organisation_id, v_convoy.shelter_id, p_convoy_id, i,
       v_labels[i], 'pending', auth.uid())
    on conflict (convoy_id, step_order) do nothing;

    update public.convoy_steps set status = 'arrived'
    where convoy_id = p_convoy_id and step_order = i and status = 'pending';
  end loop;

  update public.convoys set status = 'delivered' where id = p_convoy_id;
end;
$$;

revoke all on function public.complete_delivery(uuid, text, text, text, uuid, text)
  from public, anon;
grant execute on function public.complete_delivery(uuid, text, text, text, uuid, text)
  to authenticated;
