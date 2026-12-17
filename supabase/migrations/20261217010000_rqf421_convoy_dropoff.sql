-- RQF-421: drop-off and team information for a convoy.
-- The destination comes from the convoy's own shelter, so it can never show
-- a different shelter's name. Radio channel, vehicles and cargo are filled in by the coordinator.
ALTER TABLE public.convoys
  ADD COLUMN IF NOT EXISTS destination_pps text,
  ADD COLUMN IF NOT EXISTS destination_address text,
  ADD COLUMN IF NOT EXISTS radio_channel text,
  ADD COLUMN IF NOT EXISTS vehicles text[] NOT NULL DEFAULT '{}',
  ADD COLUMN IF NOT EXISTS cargo_items text[] NOT NULL DEFAULT '{}';
 
-- Fill the destination for existing convoys from their shelter.
UPDATE public.convoys AS c
SET destination_pps = s.name,
    destination_address = s.address
FROM public.shelters AS s
WHERE s.id = c.shelter_id
  AND c.destination_pps IS NULL;
 
-- New convoys get the destination from their shelter automatically.
CREATE OR REPLACE FUNCTION private.convoy_fill_destination()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NEW.destination_pps IS NULL THEN
    SELECT s.name, s.address
      INTO NEW.destination_pps, NEW.destination_address
    FROM public.shelters AS s
    WHERE s.id = NEW.shelter_id;
  END IF;
  RETURN NEW;
END;
$$;
 
DROP TRIGGER IF EXISTS convoys_fill_destination ON public.convoys;
CREATE TRIGGER convoys_fill_destination
  BEFORE INSERT ON public.convoys
  FOR EACH ROW EXECUTE FUNCTION private.convoy_fill_destination();
 
NOTIFY pgrst, 'reload schema';
 