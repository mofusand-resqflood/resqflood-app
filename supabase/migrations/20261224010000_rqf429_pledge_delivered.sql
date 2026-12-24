-- RQF-429: a pledge becomes Delivered when its proof of delivery is saved.
--
-- Proof of delivery is saved as a row in public.deliveries with status
-- 'received' and the pledge in aid_pledge_id. This trigger then updates the
-- pledge, and Realtime sends the new status to the My Pledges screen.
-- A cancelled pledge stays cancelled.
CREATE OR REPLACE FUNCTION private.set_pledge_delivered()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  UPDATE public.aid_pledges
  SET status = 'delivered'
  WHERE id = NEW.aid_pledge_id
    AND status IN ('pledged', 'in_transit');
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS rqf429_set_pledge_delivered ON public.deliveries;
CREATE TRIGGER rqf429_set_pledge_delivered
  AFTER INSERT OR UPDATE OF status ON public.deliveries
  FOR EACH ROW
  WHEN (NEW.status = 'received' AND NEW.aid_pledge_id IS NOT NULL)
  EXECUTE FUNCTION private.set_pledge_delivered();
