-- RQF-422: delivery steps move forward only (server-side guard).
-- Additive only: one trigger function and one trigger on public.convoy_steps.
-- No table, column, data, RLS or grant changes.
--
-- Rules (per convoy, by step_order):
--   1. A done step (arrived or skipped) cannot go back to pending or change.
--   2. A step can only be marked done when every earlier step is done
--      (no skipping ahead).
--   3. A new row cannot be inserted as done ahead of a pending earlier step.
-- The time of each change is convoy_steps.updated_at (existing
-- set_updated_at trigger, server clock).
BEGIN;

CREATE OR REPLACE FUNCTION private.convoy_step_forward_only()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
      RETURN NEW;
    END IF;

    IF OLD.status IN ('arrived', 'skipped') THEN
      RAISE EXCEPTION
        'Step % is already done. Steps cannot go back.', OLD.step_order
        USING ERRCODE = 'check_violation';
    END IF;
  END IF;

  IF NEW.status IN ('arrived', 'skipped') AND EXISTS (
    SELECT 1
    FROM public.convoy_steps s
    WHERE s.convoy_id = NEW.convoy_id
      AND s.step_order < NEW.step_order
      AND s.status = 'pending'
  ) THEN
    RAISE EXCEPTION
      'Finish the earlier steps first. Steps cannot be skipped.'
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END
$$;

REVOKE ALL ON FUNCTION private.convoy_step_forward_only()
FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS rqf422_forward_only ON public.convoy_steps;

CREATE TRIGGER rqf422_forward_only
BEFORE INSERT OR UPDATE OF status ON public.convoy_steps
FOR EACH ROW
EXECUTE FUNCTION private.convoy_step_forward_only();

COMMIT;