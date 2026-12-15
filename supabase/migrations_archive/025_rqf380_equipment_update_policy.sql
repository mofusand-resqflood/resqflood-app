-- RQF-380: equipment updates stay inside the team lead's own unit.
-- Before: any team lead or dispatcher could update any unit's equipment, and
-- the profile did not need to be active or approved.
-- After: dispatchers can update any unit; a team lead only a unit they lead
-- (teams.team_lead_id). The profile must be active and approved.
-- Run once in the Supabase SQL editor. Safe to run again.
 
drop policy if exists "Allow team lead update equipment" on public.equipment;
drop policy if exists equipment_update_own_unit on public.equipment;
 
create policy equipment_update_own_unit
  on public.equipment
  for update
  to authenticated
  using (
    exists (
      select 1
      from public.profiles p
      where p.id = auth.uid()
        and p.is_active is true
        and p.approval_status = 'approved'
        and (
          p.role = 'dispatcher'
          or (
            p.role = 'team_lead'
            and exists (
              select 1
              from public.teams t
              where t.id = equipment.team_id
                and t.team_lead_id = p.id
            )
          )
        )
    )
  )
  with check (
    exists (
      select 1
      from public.profiles p
      where p.id = auth.uid()
        and p.is_active is true
        and p.approval_status = 'approved'
        and (
          p.role = 'dispatcher'
          or (
            p.role = 'team_lead'
            and exists (
              select 1
              from public.teams t
              where t.id = equipment.team_id
                and t.team_lead_id = p.id
            )
          )
        )
    )
  );
 