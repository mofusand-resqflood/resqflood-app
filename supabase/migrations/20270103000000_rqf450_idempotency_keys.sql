-- RQF-450: idempotency keys for check-in, check-out and proof of delivery.
-- Run once in the Supabase SQL Editor. Safe to run again.
--
-- It adds one private table, one private function and three public functions.
-- The existing functions without a key are not changed, so older app versions
-- keep working. No existing row is changed or deleted.
--
-- The phone makes a random key for every tap and sends the same key when it
-- tries again. The first call does the work and saves its answer with the
-- key. A second call with the same key gets that answer and changes nothing.
-- The key is saved in the same transaction as the work: when the work is
-- refused, the key is not saved either and can be used again.

-- 1. Used keys. Only the functions below can read or write them.
CREATE TABLE IF NOT EXISTS private.idempotency_keys (
  user_id uuid NOT NULL,
  key uuid NOT NULL,
  action text NOT NULL,
  response jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, key)
);

ALTER TABLE private.idempotency_keys ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.idempotency_keys FROM PUBLIC, anon, authenticated;

-- 2. Returns true when the key is new. Returns false when the same action was
--    already done with it. Two calls at the same moment wait for each other.
CREATE OR REPLACE FUNCTION private.claim_idempotency_key(
  p_key uuid,
  p_action text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_action text;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'You are not authorised. Please sign in again'
      USING ERRCODE = '42501';
  END IF;
  IF p_key IS NULL THEN
    RAISE EXCEPTION 'An idempotency key is required';
  END IF;

  -- Old keys of this user are not needed any more.
  DELETE FROM private.idempotency_keys k
  WHERE k.user_id = auth.uid()
    AND k.created_at < now() - interval '30 days';

  INSERT INTO private.idempotency_keys (user_id, key, action)
  VALUES (auth.uid(), p_key, p_action)
  ON CONFLICT (user_id, key) DO NOTHING;
  IF FOUND THEN
    RETURN true;
  END IF;

  SELECT k.action INTO v_action
  FROM private.idempotency_keys k
  WHERE k.user_id = auth.uid() AND k.key = p_key;

  IF v_action IS DISTINCT FROM p_action THEN
    RAISE EXCEPTION 'This idempotency key was used for another action';
  END IF;
  RETURN false;
END;
$$;

REVOKE ALL ON FUNCTION private.claim_idempotency_key(uuid, text)
  FROM PUBLIC, anon, authenticated;

-- 3. Check in with a key. The RQF-431 function does the work.
CREATE OR REPLACE FUNCTION public.check_in_household(
  p_code text,
  p_idempotency_key uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_response jsonb;
BEGIN
  IF private.claim_idempotency_key(
    p_idempotency_key, 'check_in:' || upper(btrim(p_code))
  ) THEN
    v_response := public.check_in_household(p_code);
    UPDATE private.idempotency_keys k
    SET response = v_response
    WHERE k.user_id = auth.uid() AND k.key = p_idempotency_key;
    RETURN v_response;
  END IF;

  RETURN (
    SELECT k.response FROM private.idempotency_keys k
    WHERE k.user_id = auth.uid() AND k.key = p_idempotency_key
  );
END;
$$;

-- 4. Check out with a key. Works the same way.
CREATE OR REPLACE FUNCTION public.check_out_household(
  p_code text,
  p_idempotency_key uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_response jsonb;
BEGIN
  IF private.claim_idempotency_key(
    p_idempotency_key, 'check_out:' || upper(btrim(p_code))
  ) THEN
    v_response := public.check_out_household(p_code);
    UPDATE private.idempotency_keys k
    SET response = v_response
    WHERE k.user_id = auth.uid() AND k.key = p_idempotency_key;
    RETURN v_response;
  END IF;

  RETURN (
    SELECT k.response FROM private.idempotency_keys k
    WHERE k.user_id = auth.uid() AND k.key = p_idempotency_key
  );
END;
$$;

-- 5. Proof of delivery with a key. The RQF-423 function does the work.
CREATE OR REPLACE FUNCTION public.complete_delivery(
  p_convoy_id uuid,
  p_received_by text,
  p_photo_path text,
  p_signature_path text,
  p_aid_pledge_id uuid,
  p_notes text,
  p_idempotency_key uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF private.claim_idempotency_key(
    p_idempotency_key, 'complete_delivery:' || p_convoy_id::text
  ) THEN
    PERFORM public.complete_delivery(
      p_convoy_id, p_received_by, p_photo_path, p_signature_path,
      p_aid_pledge_id, p_notes
    );
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.check_in_household(text, uuid)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.check_out_household(text, uuid)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.complete_delivery(
  uuid, text, text, text, uuid, text, uuid
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.check_in_household(text, uuid)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.check_out_household(text, uuid)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.complete_delivery(
  uuid, text, text, text, uuid, text, uuid
) TO authenticated;

NOTIFY pgrst, 'reload schema';
