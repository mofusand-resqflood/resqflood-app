-- RQF-446: one-tap tactical alerts from a responder to their station.
-- Run once in the Supabase SQL Editor. Safe to run again.
--
-- The app sends only the preset type, the GPS point and the time of the tap.
-- The database fills in the sender, team and station from the signed-in
-- account, so a phone cannot send an alert as another team or station.
-- Needs public.get_my_station_area() from RQF-386.

CREATE TABLE IF NOT EXISTS public.tactical_alerts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  client_id text NOT NULL CHECK (length(client_id) BETWEEN 8 AND 64),
  alert_type text NOT NULL CHECK (
    alert_type IN (
      'need_second_boat', 'road_cut_off', 'medical_escort_needed', 'lz_clear'
    )
  ),
  station_id uuid NOT NULL REFERENCES public.stations(id),
  team_id uuid REFERENCES public.teams(id) ON DELETE SET NULL,
  team_name text NOT NULL DEFAULT '',
  member_name text NOT NULL DEFAULT '',
  latitude double precision CHECK (latitude BETWEEN -90 AND 90),
  longitude double precision CHECK (longitude BETWEEN -180 AND 180),
  location_is_last_known boolean NOT NULL DEFAULT false,
  tapped_at timestamptz NOT NULL DEFAULT now(),
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK ((latitude IS NULL) = (longitude IS NULL)),
  -- A retry of the same tap is never saved twice.
  UNIQUE (created_by, client_id)
);

CREATE INDEX IF NOT EXISTS tactical_alerts_station_time_idx
  ON public.tactical_alerts (station_id, created_at DESC);

CREATE OR REPLACE FUNCTION private.tactical_alert_before_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.active_responder() THEN
    RAISE EXCEPTION 'Only approved responder accounts can send a tactical alert'
      USING ERRCODE = '42501';
  END IF;

  NEW.created_by := auth.uid();
  NEW.created_at := now();
  NEW.station_id := (SELECT a.station_id FROM public.get_my_station_area() AS a);

  IF NEW.station_id IS NULL THEN
    RAISE EXCEPTION 'No station is set on your account. Ask the admin to set your station.'
      USING ERRCODE = 'P0001';
  END IF;

  NEW.member_name := coalesce(
    (SELECT p.full_name FROM public.profiles AS p WHERE p.id = auth.uid()), ''
  );

  NEW.team_id := NULL;
  NEW.team_name := '';
  SELECT t.id, t.name
    INTO NEW.team_id, NEW.team_name
  FROM public.team_memberships AS tm
  JOIN public.teams AS t ON t.id = tm.team_id
  WHERE tm.profile_id = auth.uid();
  NEW.team_name := coalesce(NEW.team_name, '');

  -- Do not trust a phone clock that is in the future.
  IF NEW.tapped_at IS NULL OR NEW.tapped_at > now() + interval '5 minutes' THEN
    NEW.tapped_at := now();
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.tactical_alert_before_insert() FROM PUBLIC;

DROP TRIGGER IF EXISTS tactical_alert_before_insert ON public.tactical_alerts;
CREATE TRIGGER tactical_alert_before_insert
  BEFORE INSERT ON public.tactical_alerts
  FOR EACH ROW EXECUTE FUNCTION private.tactical_alert_before_insert();

ALTER TABLE public.tactical_alerts ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.tactical_alerts FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.tactical_alerts TO authenticated;
GRANT INSERT (
  client_id, alert_type, latitude, longitude, location_is_last_known, tapped_at
) ON TABLE public.tactical_alerts TO authenticated;
GRANT ALL ON TABLE public.tactical_alerts TO service_role;

-- Only approved, active responders of the same station can read an alert.
DROP POLICY IF EXISTS tactical_alerts_read_station ON public.tactical_alerts;
CREATE POLICY tactical_alerts_read_station
  ON public.tactical_alerts
  FOR SELECT TO authenticated
  USING (
    station_id = (SELECT a.station_id FROM public.get_my_station_area() AS a)
  );

DROP POLICY IF EXISTS tactical_alerts_insert_own ON public.tactical_alerts;
CREATE POLICY tactical_alerts_insert_own
  ON public.tactical_alerts
  FOR INSERT TO authenticated
  WITH CHECK (created_by = (SELECT auth.uid()));

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'tactical_alerts'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.tactical_alerts;
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
