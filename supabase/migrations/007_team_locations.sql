-- ResQFlood | First Responder | Live Team GPS Broadcasting (RQF-363)
-- Stores each responder team's latest GPS coordinates, mission status, and duty state.

CREATE TABLE IF NOT EXISTS public.team_locations (
  team_id text PRIMARY KEY CHECK (char_length(trim(team_id)) > 0),
  station_id text NOT NULL DEFAULT '' CHECK (char_length(trim(station_id)) > 0 OR station_id = ''),
  responder_id uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles (id) ON DELETE CASCADE,
  request_id uuid REFERENCES public.requests (id) ON DELETE SET NULL,

  mission_status text NOT NULL DEFAULT 'idle'
    CHECK (
      mission_status IN (
        'idle',
        'en_route',
        'on_scene',
        'transporting',
        'completed',
        'off_duty'
      )
    ),
  is_on_duty boolean NOT NULL DEFAULT true,
  is_broadcasting boolean NOT NULL DEFAULT false,

  latitude double precision NOT NULL CHECK (latitude BETWEEN -90 AND 90),
  longitude double precision NOT NULL CHECK (longitude BETWEEN -180 AND 180),
  accuracy_m double precision CHECK (accuracy_m IS NULL OR accuracy_m >= 0),
  heading double precision CHECK (heading IS NULL OR (heading >= 0 AND heading <= 360)),
  speed_mps double precision CHECK (speed_mps IS NULL OR speed_mps >= 0),

  recorded_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS team_locations_broadcasting_idx
  ON public.team_locations (is_broadcasting, updated_at DESC);

CREATE INDEX IF NOT EXISTS team_locations_request_idx
  ON public.team_locations (request_id)
  WHERE request_id IS NOT NULL;

DROP TRIGGER IF EXISTS team_locations_set_updated_at ON public.team_locations;
CREATE TRIGGER team_locations_set_updated_at
BEFORE UPDATE ON public.team_locations
FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.team_locations ENABLE ROW LEVEL SECURITY;

-- Authenticated responders & coordinators can read active team locations.
DROP POLICY IF EXISTS team_locations_select_authenticated ON public.team_locations;
CREATE POLICY team_locations_select_authenticated
ON public.team_locations
FOR SELECT
TO authenticated
USING (true);

-- Responders can insert/upsert their own team's location row.
DROP POLICY IF EXISTS team_locations_insert_own ON public.team_locations;
CREATE POLICY team_locations_insert_own
ON public.team_locations
FOR INSERT
TO authenticated
WITH CHECK (
  responder_id = (SELECT auth.uid())
  AND EXISTS (
    SELECT 1
    FROM public.profiles p
    WHERE p.id = (SELECT auth.uid())
      AND p.role = 'first_responder'
  )
);

-- Responders can update their own team's location row.
DROP POLICY IF EXISTS team_locations_update_own ON public.team_locations;
CREATE POLICY team_locations_update_own
ON public.team_locations
FOR UPDATE
TO authenticated
USING (responder_id = (SELECT auth.uid()))
WITH CHECK (responder_id = (SELECT auth.uid()));