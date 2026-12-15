-- RQF-317: Resident confirms they are safe or have arrived at a PPS.
-- Status change, responder release and team release happen in one transaction.

CREATE TABLE IF NOT EXISTS public.resident_shelter_passes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL REFERENCES public.requests(id) ON DELETE CASCADE,
  resident_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  pass_token uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
  created_at timestamptz NOT NULL DEFAULT now(),
  revoked_at timestamptz
);

ALTER TABLE public.resident_shelter_passes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS resident_shelter_passes_read_own
ON public.resident_shelter_passes;

CREATE POLICY resident_shelter_passes_read_own
ON public.resident_shelter_passes
FOR SELECT TO authenticated
USING (resident_id = auth.uid());

-- Remove the older policy that could bypass resident role checks.
DROP POLICY IF EXISTS requests_cancel_own
ON public.requests;

-- Residents may directly cancel their own active requests only.
-- PPS closure must use the RPC so a pass is generated.
DROP POLICY IF EXISTS requests_resident_cancel
ON public.requests;

CREATE POLICY requests_resident_cancel
ON public.requests
FOR UPDATE TO authenticated
USING (
  private.is_resident()
  AND resident_id = auth.uid()
  AND status NOT IN ('rescued', 'closed', 'cancelled')
)
WITH CHECK (
  private.is_resident()
  AND resident_id = auth.uid()
  AND status = 'cancelled'
);

CREATE OR REPLACE FUNCTION public.resident_close_request(
  p_request_id uuid,
  p_destination text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, private
AS $$
DECLARE
  v_resident_id uuid := auth.uid();
  v_new_status text;
  v_pass_token uuid;
  v_team_id uuid;
  v_updated_id uuid;
BEGIN
  IF v_resident_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF p_destination IS NULL
     OR p_destination NOT IN ('home', 'pps') THEN
    RAISE EXCEPTION 'Invalid destination';
  END IF;

  IF NOT private.is_resident() THEN
    RAISE EXCEPTION 'Resident access required';
  END IF;

  v_new_status := CASE
    WHEN p_destination = 'home' THEN 'cancelled'
    ELSE 'closed'
  END;

  -- Lock the request and remember its team before clearing it.
  SELECT assigned_team_id
  INTO v_team_id
  FROM public.requests
  WHERE id = p_request_id
    AND resident_id = v_resident_id
    AND status IN (
      'pending',
      'acknowledged',
      'assigned',
      'on_the_way',
      'on_scene',
      'transporting'
    )
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'Request not found, not owned by resident, or no longer active';
  END IF;

  UPDATE public.requests
  SET
    status = v_new_status,
    assigned_team_id = NULL,
    assigned_responder_id = NULL,
    updated_at = now()
  WHERE id = p_request_id
  RETURNING id INTO v_updated_id;

  -- Release the team so dispatch can assign it again,
  -- unless it is still working on another active request.
  IF v_team_id IS NOT NULL THEN
    UPDATE public.teams t
    SET status = 'available'
    WHERE t.id = v_team_id
      AND t.status = 'deployed'
      AND NOT EXISTS (
        SELECT 1
        FROM public.requests r
        WHERE r.assigned_team_id = v_team_id
          AND r.id <> p_request_id
          AND r.status IN (
            'assigned',
            'on_the_way',
            'on_scene',
            'transporting'
          )
      );
  END IF;

  IF p_destination = 'pps' THEN
    INSERT INTO public.resident_shelter_passes (
      request_id,
      resident_id
    )
    VALUES (
      v_updated_id,
      v_resident_id
    )
    RETURNING pass_token INTO v_pass_token;
  END IF;

  RETURN jsonb_build_object(
    'request_id', v_updated_id,
    'status', v_new_status,
    'pass_token', v_pass_token
  );
END;
$$;

REVOKE ALL ON FUNCTION public.resident_close_request(uuid, text)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.resident_close_request(uuid, text)
TO authenticated;

GRANT SELECT ON public.resident_shelter_passes TO authenticated;