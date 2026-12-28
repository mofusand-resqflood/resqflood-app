-- RQF-423: Proof of delivery fields, 'delivered' convoy status, and storage bucket

ALTER TABLE public.deliveries
  ADD COLUMN IF NOT EXISTS photo_url text,
  ADD COLUMN IF NOT EXISTS receiving_officer_name text,
  ADD COLUMN IF NOT EXISTS signature_url text,
  ADD COLUMN IF NOT EXISTS notes text;

-- Allow 'delivered' on convoys.status
ALTER TABLE public.convoys
  DROP CONSTRAINT IF EXISTS convoys_status_check;

ALTER TABLE public.convoys
  ADD CONSTRAINT convoys_status_check
  CHECK (status = ANY (ARRAY['planned'::text, 'en_route'::text, 'arrived'::text, 'delivered'::text, 'cancelled'::text]));

-- Storage bucket for handover photos and digital signatures
INSERT INTO storage.buckets (id, name, public)
VALUES ('proof-of-delivery', 'proof-of-delivery', true)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "Authenticated users can upload proof of delivery" ON storage.objects;
CREATE POLICY "Authenticated users can upload proof of delivery"
  ON storage.objects FOR INSERT
  TO authenticated
  WITH CHECK (bucket_id = 'proof-of-delivery');

DROP POLICY IF EXISTS "Public can view proof of delivery" ON storage.objects;
CREATE POLICY "Public can view proof of delivery"
  ON storage.objects FOR SELECT
  TO authenticated
  USING (bucket_id = 'proof-of-delivery');