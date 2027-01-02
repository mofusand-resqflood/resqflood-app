-- RQF-434: a shelter manager diverts new arrivals to another shelter and
-- command is notified. Safe to run twice.

create or replace function public.redirect_arrivals(p_to_shelter uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_own public.shelters%rowtype;
  v_target public.shelters%rowtype;
begin
  -- The shelter always comes from the signed-in manager, never from the app.
  select s.* into v_own
  from public.shelter_managers m
  join public.shelters s on s.id = m.shelter_id
  where m.id = auth.uid()
    and private.manager_scope(m.organisation_id, m.shelter_id)
  for update of s;

  if not found then
    raise exception 'You are not authorised to manage this shelter.'
      using errcode = '42501';
  end if;

  select * into v_target from public.shelters where id = p_to_shelter;
  if not found
     or v_target.id = v_own.id
     or v_target.status not in ('open', 'nearly_full')
     or v_target.current_occupancy >= v_target.capacity
     or v_target.redirect_to is not null
  then
    raise exception 'That shelter cannot take arrivals now. Refresh and try again.';
  end if;

  if v_own.redirect_to = v_target.id then
    raise exception 'Arrivals already go to that shelter.';
  end if;

  update public.shelters set redirect_to = v_target.id where id = v_own.id;

  -- Command sees this in Live Alerts, like other shelter needs (RQF-431).
  insert into public.urgent_needs
    (organisation_id, shelter_id, shelter_name, need_type, details, created_by)
  values
    (v_own.organisation_id, v_own.id, v_own.name, 'transport',
     left('Arrivals diverted to ' || v_target.name ||
          '. Send new evacuees there.', 300),
     auth.uid());
end;
$$;

revoke all on function public.redirect_arrivals(uuid) from public, anon;
grant execute on function public.redirect_arrivals(uuid) to authenticated;
