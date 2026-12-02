-- RQF-314: Immutable, idempotent resident SOS submission receipts.

create table if not exists public.sos_submission_receipts (
  id uuid primary key references public.requests(id) on delete cascade,
  resident_id uuid not null references public.profiles(id) on delete cascade,
  payload jsonb not null,
  created_at timestamptz not null default now()
);

alter table public.sos_submission_receipts enable row level security;

revoke all on public.sos_submission_receipts
from public, anon, authenticated;

create or replace function public.submit_resident_sos(
  p_id uuid,
  p_expected_resident_id uuid,
  p_payload jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor uuid := auth.uid();
  previous public.sos_submission_receipts;
  photo text;
  latitude_value double precision;
  longitude_value double precision;
  people integer;
begin
  if actor is null then
    raise exception 'Sign in first' using errcode = '42501';
  end if;

  if p_expected_resident_id is null
     or p_expected_resident_id <> actor then
    raise exception 'Original resident account required'
      using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.profiles p
    where p.id = actor
      and p.role = 'resident'
  ) then
    raise exception 'Resident profile required' using errcode = '42501';
  end if;

  if p_id is null
     or p_payload is null
     or jsonb_typeof(p_payload) <> 'object' then
    raise exception 'Invalid submission' using errcode = '22023';
  end if;

  -- Serialize retries of the same case, including concurrent first attempts.
  perform pg_advisory_xact_lock(hashtextextended(p_id::text, 0));

  select * into previous
  from public.sos_submission_receipts
  where id = p_id;

  if found then
    if previous.resident_id <> actor then
      raise exception 'Not authorized' using errcode = '42501';
    end if;

    if previous.payload <> p_payload then
      raise exception 'Case ID reused with different contents'
        using errcode = '22023';
    end if;

    return jsonb_build_object(
      'result', 'already_applied',
      'id', p_id
    );
  end if;

  if length(trim(coalesce(p_payload->>'help_type', '')))
       not between 1 and 160
     or length(coalesce(p_payload->>'description', '')) > 12000 then
    raise exception 'Invalid request text' using errcode = '22023';
  end if;

  people := (p_payload->>'people_count')::integer;

  if people is null or people not between 1 and 10000 then
    raise exception 'Invalid people count' using errcode = '22023';
  end if;

  latitude_value := (p_payload->>'latitude')::double precision;
  longitude_value := (p_payload->>'longitude')::double precision;

  if (latitude_value is null) <> (longitude_value is null) then
    raise exception 'GPS coordinates must be supplied together'
      using errcode = '22023';
  end if;

  if latitude_value is not null and (
    not (latitude_value between -90 and 90)
    or not (longitude_value between -180 and 180)
  ) then
    raise exception 'Invalid GPS coordinates' using errcode = '22023';
  end if;

  photo := nullif(p_payload->>'photo_path', '');

  if photo is not null then
    if photo <> actor::text || '/' || p_id::text || '/photo.jpg' then
      raise exception 'Invalid photo path' using errcode = '22023';
    end if;

    if not exists (
      select 1
      from storage.objects o
      where o.bucket_id = 'incident-photos'
        and o.name = photo
        and o.metadata->>'mimetype' = 'image/jpeg'
        and (o.metadata->>'size')::bigint between 1 and 5242880
    ) then
      raise exception 'Photo upload is missing or invalid'
        using errcode = '22023';
    end if;
  end if;

  insert into public.requests (
    id,
    resident_id,
    help_type,
    description,
    people_count,
    latitude,
    longitude,
    photo_path
  )
  values (
    p_id,
    actor,
    trim(p_payload->>'help_type'),
    coalesce(p_payload->>'description', ''),
    people,
    latitude_value,
    longitude_value,
    photo
  );

  insert into public.sos_submission_receipts (
    id, resident_id, payload
  )
  values (
    p_id, actor, p_payload
  );

  return jsonb_build_object(
    'result', 'applied',
    'id', p_id
  );
end;
$$;

revoke all on function public.submit_resident_sos(uuid, uuid, jsonb)
from public, anon;

grant execute on function public.submit_resident_sos(uuid, uuid, jsonb)
to authenticated;