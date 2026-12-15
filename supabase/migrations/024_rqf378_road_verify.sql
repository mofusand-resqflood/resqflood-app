-- RQF-378: responders can see every road report, verify it, and upload a
-- road photo. Run this once in the Supabase SQL editor (or as a migration).
-- It does not change or delete any existing row.
--
-- Why it is needed:
--   * blocked_roads has no UPDATE policy, so a plain update from the app is
--     silently ignored and a road can never become "verified".
--   * Responders can only read verified roads or their own, so they cannot see
--     a resident's pending report to verify it.
--   * The incident-photos bucket only lets residents upload.
 
-- 1. Active responders can read pending and verified road reports.
--    (Residents still see only verified roads, or their own.)
drop policy if exists blocked_roads_select_responder on public.blocked_roads;
 
create policy blocked_roads_select_responder
  on public.blocked_roads
  for select
  to authenticated
  using ((select private.active_responder()));
 
-- 2. Verify is one small function. Responders never get a general UPDATE
--    right: the function can only set status to verified.
create or replace function public.verify_blocked_road(p_road_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not private.active_responder() then
    raise exception 'Only approved responders can verify a road.'
      using errcode = '42501';
  end if;
 
  if not exists (select 1 from public.blocked_roads where id = p_road_id) then
    raise exception 'Road report not found.' using errcode = 'P0002';
  end if;
 
  update public.blocked_roads
     set status = 'verified',
         verified_by = auth.uid(),
         verified_at = now()
   where id = p_road_id
     and status <> 'verified';
end;
$$;
 
revoke all on function public.verify_blocked_road(uuid) from public, anon;
grant execute on function public.verify_blocked_road(uuid) to authenticated;
 
-- 3. Active responders can upload a road photo into their own folder.
--    Skip this block if your team does not want responder photos yet. The app
--    still sends the report and tells the responder the photo was not saved.
drop policy if exists "responders upload own road photo" on storage.objects;
 
create policy "responders upload own road photo"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'incident-photos'
    and (select private.active_responder())
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
 