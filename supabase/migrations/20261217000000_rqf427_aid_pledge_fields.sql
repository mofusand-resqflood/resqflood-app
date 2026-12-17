-- RQF-427: store the structured pledge fields instead of packing them into item_name.
-- All columns are nullable or defaulted, so existing rows and older app versions keep working.
ALTER TABLE public.aid_pledges
  ADD COLUMN IF NOT EXISTS aid_type text,
  ADD COLUMN IF NOT EXISTS category text,
  ADD COLUMN IF NOT EXISTS target_area text,
  ADD COLUMN IF NOT EXISTS destination_pps text,
  ADD COLUMN IF NOT EXISTS delivery_time timestamptz,
  ADD COLUMN IF NOT EXISTS convoy_requirements text[] NOT NULL DEFAULT '{}',
  ADD COLUMN IF NOT EXISTS notes text NOT NULL DEFAULT '';
 
NOTIFY pgrst, 'reload schema';
 