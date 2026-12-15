-- RQF-309: Store the "Who needs help?" chips with the SOS request.
--
-- submit_resident_sos previously ignored payload->'victim_categories', so the
-- column public.requests.victim_categories always stayed empty.
-- This replaces the function with the same logic plus the categories.
-- Only the five known values are stored; anything else is dropped, so an
-- old or unexpected queued request can never block the SOS queue.

CREATE OR REPLACE FUNCTION public.submit_resident_sos(
  p_id uuid,
  p_expected_resident_id uuid,
  p_payload jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  actor uuid := auth.uid();
  previous public.sos_submission_receipts;
  request_owner uuid;
  photo text;
  latitude_value double precision;
  longitude_value double precision;
  people integer;
  victim_values text[];
BEGIN
  IF actor IS NULL THEN
    RAISE EXCEPTION 'Sign in first'
      USING errcode = '42501';
  END IF;

  IF p_expected_resident_id IS NULL
     OR p_expected_resident_id <> actor THEN
    RAISE EXCEPTION 'Original resident account required'
      USING errcode = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.profiles p
    WHERE p.id = actor
      AND (
        p.role = 'resident'
        OR (
          p.role = 'shelter_manager'
          AND p.is_active IS TRUE
        )
      )
  ) THEN
    RAISE EXCEPTION 'Resident profile required'
      USING errcode = '42501';
  END IF;

  IF p_id IS NULL
     OR p_payload IS NULL
     OR jsonb_typeof(p_payload) <> 'object' THEN
    RAISE EXCEPTION 'Invalid submission'
      USING errcode = '22023';
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended(p_id::text, 0)
  );

  SELECT *
  INTO previous
  FROM public.sos_submission_receipts
  WHERE id = p_id;

  IF FOUND THEN
    IF previous.resident_id <> actor THEN
      RAISE EXCEPTION 'Not authorized'
        USING errcode = '42501';
    END IF;

    IF previous.payload <> p_payload THEN
      RAISE EXCEPTION 'Case ID reused with different contents'
        USING errcode = '22023';
    END IF;
  END IF;

  IF length(trim(coalesce(p_payload->>'help_type', '')))
       NOT BETWEEN 1 AND 160
     OR length(coalesce(p_payload->>'description', '')) > 12000 THEN
    RAISE EXCEPTION 'Invalid request text'
      USING errcode = '22023';
  END IF;

  people := (p_payload->>'people_count')::integer;

  IF people IS NULL OR people NOT BETWEEN 1 AND 10000 THEN
    RAISE EXCEPTION 'Invalid people count'
      USING errcode = '22023';
  END IF;

  latitude_value := (p_payload->>'latitude')::double precision;
  longitude_value := (p_payload->>'longitude')::double precision;

  IF (latitude_value IS NULL) <> (longitude_value IS NULL) THEN
    RAISE EXCEPTION 'GPS coordinates must be supplied together'
      USING errcode = '22023';
  END IF;

  IF latitude_value IS NOT NULL AND (
    NOT (latitude_value BETWEEN -90 AND 90)
    OR NOT (longitude_value BETWEEN -180 AND 180)
  ) THEN
    RAISE EXCEPTION 'Invalid GPS coordinates'
      USING errcode = '22023';
  END IF;

  photo := nullif(p_payload->>'photo_path', '');

  IF photo IS NOT NULL THEN
    IF photo <> actor::text || '/' || p_id::text || '/photo.jpg' THEN
      RAISE EXCEPTION 'Invalid photo path'
        USING errcode = '22023';
    END IF;

    IF NOT EXISTS (
      SELECT 1
      FROM storage.objects o
      WHERE o.bucket_id = 'incident-photos'
        AND o.name = photo
        AND o.metadata->>'mimetype' = 'image/jpeg'
        AND (o.metadata->>'size')::bigint
              BETWEEN 1 AND 5242880
    ) THEN
      RAISE EXCEPTION 'Photo upload is missing or invalid'
        USING errcode = '22023';
    END IF;
  END IF;

  -- RQF-309: keep only the five known victim categories.
  SELECT coalesce(array_agg(DISTINCT v ORDER BY v), ARRAY[]::text[])
  INTO victim_values
  FROM jsonb_array_elements_text(
    CASE
      WHEN jsonb_typeof(p_payload->'victim_categories') = 'array'
        THEN p_payload->'victim_categories'
      ELSE '[]'::jsonb
    END
  ) AS t(v)
  WHERE v IN ('elderly', 'child', 'disabled', 'pregnant', 'pets');

  -- A receipt without its request requires review.
  IF previous.id IS NOT NULL THEN
    SELECT resident_id
    INTO request_owner
    FROM public.requests
    WHERE id = p_id
    FOR KEY SHARE;

    IF NOT FOUND THEN
      RAISE EXCEPTION
        'SOS receipt exists but request is missing; review required'
        USING errcode = '55000';
    END IF;

    IF request_owner IS DISTINCT FROM actor THEN
      RAISE EXCEPTION 'Request belongs to another resident'
        USING errcode = '42501';
    END IF;

    RETURN jsonb_build_object(
      'result', 'already_applied',
      'id', p_id
    );
  END IF;

  INSERT INTO public.requests (
    id,
    resident_id,
    status,
    help_type,
    description,
    people_count,
    victim_categories,
    latitude,
    longitude,
    photo_path,
    created_at,
    updated_at
  )
  VALUES (
    p_id,
    actor,
    'pending',
    trim(p_payload->>'help_type'),
    coalesce(p_payload->>'description', ''),
    people,
    victim_values,
    latitude_value,
    longitude_value,
    photo,
    now(),
    now()
  )
  ON CONFLICT (id) DO NOTHING;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SOS request exists without a matching receipt; review required'
      USING errcode = '55000';
  END IF;

  SELECT resident_id
  INTO request_owner
  FROM public.requests
  WHERE id = p_id;

  IF request_owner IS DISTINCT FROM actor THEN
    RAISE EXCEPTION 'Request belongs to another resident'
      USING errcode = '42501';
  END IF;

  INSERT INTO public.sos_submission_receipts (
    id,
    resident_id,
    payload
  )
  VALUES (
    p_id,
    actor,
    p_payload
  );

  RETURN jsonb_build_object(
    'result', 'applied',
    'id', p_id
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.submit_resident_sos(uuid, uuid, jsonb)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.submit_resident_sos(uuid, uuid, jsonb)
TO authenticated;