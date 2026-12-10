-- RQF-355: Atomically complete a successful PIN login only when unlocked.

CREATE OR REPLACE FUNCTION public.complete_member_pin_login(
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
    AND is_active = true
    AND (
      pin_locked_until IS NULL
      OR pin_locked_until <= now()
    );

  RETURN FOUND;
END;
$$;

REVOKE ALL ON FUNCTION public.complete_member_pin_login(uuid)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.complete_member_pin_login(uuid)
  TO service_role;
