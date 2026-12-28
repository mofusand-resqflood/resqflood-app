-- RQF-431: Flag Need sends "Broadcast Urgent Need" to Command.
-- Run once in the Supabase SQL Editor. Safe to run again.
--
-- One row per broadcast. Responders see it in Live Alerts through Realtime.
-- It has no household, resident or phone field.

CREATE TABLE IF NOT EXISTS public.urgent_needs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  shelter_id uuid NOT NULL,
  shelter_name text NOT NULL,
  need_type text NOT NULL CHECK (
    need_type IN ('food_water', 'medical', 'bedding', 'baby', 'transport', 'other')
  ),
  people_count integer CHECK (people_count BETWEEN 1 AND 10000),
  details text NOT NULL DEFAULT '' CHECK (length(details) <= 300),
  created_by uuid NOT NULL REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id)
);

CREATE INDEX IF NOT EXISTS urgent_needs_created_at_idx
  ON public.urgent_needs (created_at DESC);

ALTER TABLE public.urgent_needs ENABLE ROW LEVEL SECURITY;

-- Nobody writes to the table directly. Only the function below does.
REVOKE ALL ON TABLE public.urgent_needs FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.urgent_needs TO authenticated;
GRANT ALL ON TABLE public.urgent_needs TO service_role;

DROP POLICY IF EXISTS urgent_needs_read ON public.urgent_needs;
CREATE POLICY urgent_needs_read
  ON public.urgent_needs
  FOR SELECT TO authenticated
  USING (
    private.active_responder()
    OR private.manager_scope(organisation_id, shelter_id)
  );

CREATE OR REPLACE FUNCTION public.broadcast_urgent_need(
  p_need_type text,
  p_people_count integer DEFAULT NULL,
  p_details text DEFAULT ''
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_shelter record;
  v_id uuid;
BEGIN
  -- The shelter always comes from the signed-in manager, never from the app.
  SELECT s.id, s.organisation_id, s.name
    INTO v_shelter
  FROM public.shelter_managers sm
  JOIN public.shelters s ON s.id = sm.shelter_id
  WHERE sm.id = auth.uid()
    AND private.manager_scope(sm.organisation_id, sm.shelter_id);

  IF NOT FOUND THEN
    RAISE EXCEPTION 'You are not authorised to manage this shelter';
  END IF;

  INSERT INTO public.urgent_needs (
    organisation_id, shelter_id, shelter_name,
    need_type, people_count, details, created_by
  )
  VALUES (
    v_shelter.organisation_id, v_shelter.id, v_shelter.name,
    p_need_type, p_people_count, btrim(COALESCE(p_details, '')), auth.uid()
  )
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.broadcast_urgent_need(text, integer, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.broadcast_urgent_need(text, integer, text)
  TO authenticated;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'urgent_needs'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.urgent_needs;
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
