-- RQF-355: Server-side responder PIN attempt tracking and lockout.

ALTER TABLE public.responder_members
  ADD COLUMN IF NOT EXISTS failed_pin_attempts integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS pin_locked_until timestamptz;

ALTER TABLE public.responder_members
  DROP CONSTRAINT IF EXISTS responder_members_failed_pin_attempts_check;

ALTER TABLE public.responder_members
  ADD CONSTRAINT responder_members_failed_pin_attempts_check
  CHECK (failed_pin_attempts BETWEEN 0 AND 5);

-- Atomically record one failed PIN attempt.
-- Concurrent requests cannot bypass the five-attempt limit.
CREATE OR REPLACE FUNCTION public.record_member_pin_failure(
  p_member_id uuid
)
RETURNS TABLE (
  failed_attempts integer,
  locked_until timestamptz,
  is_locked boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_failed integer;
  v_locked timestamptz;
BEGIN
  UPDATE public.responder_members AS rm
  SET
    failed_pin_attempts = CASE
      WHEN rm.pin_locked_until IS NOT NULL
           AND rm.pin_locked_until <= now()
        THEN 1
      ELSE LEAST(rm.failed_pin_attempts + 1, 5)
    END,
    pin_locked_until = CASE
      WHEN (
        CASE
          WHEN rm.pin_locked_until IS NOT NULL
               AND rm.pin_locked_until <= now()
            THEN 1
          ELSE LEAST(rm.failed_pin_attempts + 1, 5)
        END
      ) >= 5
        THEN now() + interval '15 minutes'
      ELSE NULL
    END
  WHERE rm.id = p_member_id
    AND rm.is_active = true
    AND (
      rm.pin_locked_until IS NULL
      OR rm.pin_locked_until <= now()
    )
  RETURNING rm.failed_pin_attempts, rm.pin_locked_until
  INTO v_failed, v_locked;

  IF FOUND THEN
    RETURN QUERY
    SELECT v_failed, v_locked, (v_locked IS NOT NULL AND v_locked > now());
    RETURN;
  END IF;

  -- If already locked, return the existing lock without extending it.
  RETURN QUERY
  SELECT
    rm.failed_pin_attempts,
    rm.pin_locked_until,
    (rm.pin_locked_until IS NOT NULL AND rm.pin_locked_until > now())
  FROM public.responder_members AS rm
  WHERE rm.id = p_member_id;
END;
$$;

-- Reset attempts after successful PIN verification.
CREATE OR REPLACE FUNCTION public.reset_member_pin_attempts(
  p_member_id uuid
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  UPDATE public.responder_members
  SET
    failed_pin_attempts = 0,
    pin_locked_until = NULL
  WHERE id = p_member_id
    AND is_active = true;

  RETURN FOUND;
END;
$$;

-- Only the Edge Function's service-role client may call these functions.
REVOKE ALL ON FUNCTION public.record_member_pin_failure(uuid)
  FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.reset_member_pin_attempts(uuid)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.record_member_pin_failure(uuid)
  TO service_role;

GRANT EXECUTE ON FUNCTION public.reset_member_pin_attempts(uuid)
  TO service_role;
