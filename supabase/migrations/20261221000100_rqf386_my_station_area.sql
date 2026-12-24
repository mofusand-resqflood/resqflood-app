-- RQF-386: the responder's station position, for the offline sector map.
-- public.stations has row level security on and no read policy, so the app
-- cannot read it directly. This function returns only the caller's own
-- station (from their profile, else the Station ID they sign in with, else
-- their team), and only when the
-- caller is an approved, active responder. Nothing else in stations is shown.

CREATE OR REPLACE FUNCTION public.get_my_station_area()
RETURNS TABLE (
  station_id uuid,
  station_name text,
  station_code text,
  latitude double precision,
  longitude double precision
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT s.id, s.name, s.code, s.latitude, s.longitude
  FROM public.stations AS s
  WHERE private.active_responder()
    AND s.id = COALESCE(
      (SELECT p.station_id
         FROM public.profiles AS p
        WHERE p.id = auth.uid()),
      (SELECT s2.id
         FROM public.responder_members AS rm
         JOIN public.stations AS s2
           ON upper(trim(s2.code)) = upper(trim(rm.station_id))
        WHERE rm.id = auth.uid()
          AND rm.is_active IS TRUE
        LIMIT 1),
      (SELECT t.station_id
         FROM public.team_memberships AS tm
         JOIN public.teams AS t ON t.id = tm.team_id
        WHERE tm.profile_id = auth.uid()
          AND t.station_id IS NOT NULL
        ORDER BY tm.created_at
        LIMIT 1)
    );
$$;

REVOKE ALL ON FUNCTION public.get_my_station_area() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_my_station_area() FROM anon;
GRANT EXECUTE ON FUNCTION public.get_my_station_area() TO authenticated;
