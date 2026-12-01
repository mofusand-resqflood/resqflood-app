
-- RQF-352. Forward migration after 009; do not rewrite 005 or 007.
BEGIN;

CREATE TABLE public.stations (
  id text PRIMARY KEY CHECK (length(btrim(id)) > 0),
  name text NOT NULL CHECK (length(btrim(name)) > 0),
  zone text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO public.stations(id, name)
SELECT DISTINCT station_id, station_id
FROM public.responder_members;

-- Refuse to guess the owner of legacy GPS rows without a membership.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM public.team_locations l
    LEFT JOIN public.responder_members r ON r.id = l.responder_id
    WHERE r.id IS NULL
  ) THEN
    RAISE EXCEPTION
      'Unregistered legacy GPS owners: provision their responder_members records before migration 010';
  END IF;
END
$$;

UPDATE public.team_locations l
SET station_id = r.station_id
FROM public.responder_members r
WHERE r.id = l.responder_id;

CREATE TABLE public.teams (
  id text PRIMARY KEY CHECK (length(btrim(id)) > 0),
  station_id text NOT NULL REFERENCES public.stations(id),
  name text NOT NULL,
  zone text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (id, station_id)
);

INSERT INTO public.teams(id, station_id, name)
SELECT team_id, station_id, team_id
FROM public.team_locations;

INSERT INTO public.teams(id, station_id, name)
SELECT
  'TEAM-' || id::text,
  station_id,
  'Personal team ' || member_id
FROM public.responder_members
ON CONFLICT (id) DO NOTHING;

ALTER TABLE public.responder_members
  ADD CONSTRAINT responder_members_id_station_key
    UNIQUE (id, station_id),
  ADD CONSTRAINT responder_members_station_fk
    FOREIGN KEY (station_id) REFERENCES public.stations(id);

-- Operational extension of existing credentials, not a second login system.
CREATE TABLE public.members (
  id uuid PRIMARY KEY
    REFERENCES public.responder_members(id) ON DELETE CASCADE,
  station_id text NOT NULL,
  team_id text NOT NULL,
  sectors text[] NOT NULL DEFAULT '{}',
  duty_role text NOT NULL DEFAULT 'field'
    CHECK (duty_role IN ('field', 'dispatcher', 'team_lead')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (id, station_id)
    REFERENCES public.responder_members(id, station_id)
    DEFERRABLE INITIALLY IMMEDIATE,
  FOREIGN KEY (team_id, station_id)
    REFERENCES public.teams(id, station_id)
);

INSERT INTO public.members(id, station_id, team_id)
SELECT
  r.id,
  r.station_id,
  coalesce(
    (
      SELECT l.team_id
      FROM public.team_locations l
      WHERE l.responder_id = r.id
      ORDER BY l.updated_at DESC, l.team_id
      LIMIT 1
    ),
    'TEAM-' || r.id::text
  )
FROM public.responder_members r;

CREATE FUNCTION private.provision_member_scope()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.teams(id, station_id, name)
  VALUES (
    'TEAM-' || NEW.id::text,
    NEW.station_id,
    'Personal team ' || NEW.member_id
  );

  INSERT INTO public.members(id, station_id, team_id)
  VALUES (
    NEW.id,
    NEW.station_id,
    'TEAM-' || NEW.id::text
  );

  RETURN NEW;
END
$$;

REVOKE ALL ON FUNCTION private.provision_member_scope()
FROM PUBLIC, anon, authenticated;

CREATE TRIGGER provision_member_scope
AFTER INSERT ON public.responder_members
FOR EACH ROW
EXECUTE FUNCTION private.provision_member_scope();

ALTER TABLE public.requests
  ADD COLUMN station_id text REFERENCES public.stations(id),
  ADD COLUMN zone text,
  ADD COLUMN assigned_team text REFERENCES public.teams(id),
  ADD COLUMN ai_depth_min numeric(7,3)
    CHECK (
      ai_depth_min >= 0
      AND ai_depth_min <> 'NaN'::numeric
    ),
  ADD COLUMN ai_depth_max numeric(7,3)
    CHECK (
      ai_depth_max >= 0
      AND ai_depth_max <> 'NaN'::numeric
    ),
  ADD COLUMN source text NOT NULL DEFAULT 'app'
    CHECK (source IN ('app', 'sms', 'offline_sync')),
  ADD CONSTRAINT requests_ai_depth_range
    CHECK (ai_depth_min <= ai_depth_max);

-- priority and assigned_responder_id already exist.
-- Unknown routing stays NULL and is not visible to responders until
-- trusted routing/admin code assigns station_id and/or zone.
UPDATE public.requests q
SET station_id = r.station_id
FROM public.responder_members r
WHERE q.assigned_responder_id = r.id;

CREATE TABLE public.case_updates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL REFERENCES public.requests(id),
  author_id uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  status text CHECK (
    status IN (
      'pending',
      'acknowledged',
      'assigned',
      'on_the_way',
      'on_scene',
      'transporting',
      'rescued',
      'closed',
      'cancelled'
    )
  ),
  note text NOT NULL DEFAULT '' CHECK (length(note) <= 4000),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.equipment_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  station_id text NOT NULL REFERENCES public.stations(id),
  zone text,
  team_id text,
  name text NOT NULL,
  quantity integer NOT NULL DEFAULT 0 CHECK (quantity >= 0),
  status text NOT NULL DEFAULT 'available'
    CHECK (
      status IN (
        'available',
        'in_use',
        'maintenance',
        'retired'
      )
    ),
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (team_id, station_id)
    REFERENCES public.teams(id, station_id)
);

CREATE TABLE public.road_status (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  station_id text NOT NULL REFERENCES public.stations(id),
  zone text,
  road_name text NOT NULL,
  latitude double precision CHECK (latitude BETWEEN -90 AND 90),
  longitude double precision CHECK (longitude BETWEEN -180 AND 180),
  status text NOT NULL
    CHECK (status IN ('open', 'caution', 'blocked')),
  note text NOT NULL DEFAULT '',
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK ((latitude IS NULL) = (longitude IS NULL))
);

CREATE TABLE public.live_alerts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  station_id text NOT NULL REFERENCES public.stations(id),
  zone text,
  title text NOT NULL,
  body text NOT NULL,
  severity text NOT NULL DEFAULT 'info'
    CHECK (severity IN ('info', 'warning', 'critical')),
  expires_at timestamptz,
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.panic_alerts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  station_id text NOT NULL REFERENCES public.stations(id),
  zone text,
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  latitude double precision NOT NULL
    CHECK (latitude BETWEEN -90 AND 90),
  longitude double precision NOT NULL
    CHECK (longitude BETWEEN -180 AND 180),
  status text NOT NULL DEFAULT 'open'
    CHECK (status IN ('open', 'acknowledged', 'resolved')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.shift_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  station_id text NOT NULL REFERENCES public.stations(id),
  zone text,
  member_id uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.members(id),
  starts_at timestamptz NOT NULL DEFAULT now(),
  ends_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (ends_at IS NULL OR ends_at >= starts_at)
);

ALTER TABLE public.team_locations
  ADD CONSTRAINT team_locations_team_station_fk
    FOREIGN KEY (team_id, station_id)
    REFERENCES public.teams(id, station_id),
  ADD CONSTRAINT team_locations_member_fk
    FOREIGN KEY (responder_id)
    REFERENCES public.members(id);

CREATE INDEX members_station_team_idx
  ON public.members(station_id, team_id);

CREATE INDEX members_sectors_idx
  ON public.members USING gin(sectors);

CREATE INDEX requests_scope_idx
  ON public.requests(station_id, zone);

CREATE INDEX requests_assigned_team_idx
  ON public.requests(assigned_team);

CREATE INDEX case_updates_request_idx
  ON public.case_updates(request_id, created_at);

CREATE FUNCTION private.is_resident()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.profiles
    WHERE id = auth.uid()
      AND role = 'resident'
  );
$$;

CREATE FUNCTION private.active_responder()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.members m
    JOIN public.responder_members r ON r.id = m.id
    JOIN public.profiles p ON p.id = m.id
    JOIN public.stations s ON s.id = m.station_id
    JOIN public.teams t ON t.id = m.team_id
    WHERE m.id = auth.uid()
      AND r.is_active
      AND s.is_active
      AND t.is_active
      AND p.role = 'first_responder'
  );
$$;

CREATE FUNCTION private.active_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT private.active_responder()
    AND EXISTS (
      SELECT 1
      FROM public.responder_members
      WHERE id = auth.uid()
        AND role = 'admin'
    );
$$;

CREATE FUNCTION private.responder_scope(
  p_station text,
  p_zone text
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT private.active_responder()
    AND EXISTS (
      SELECT 1
      FROM public.members m
      WHERE m.id = auth.uid()
        AND (
          m.station_id = p_station
          OR p_zone = ANY(m.sectors)
        )
    );
$$;

CREATE FUNCTION private.can_dispatch(
  p_station text,
  p_zone text
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT private.responder_scope(p_station, p_zone)
    AND EXISTS (
      SELECT 1
      FROM public.members
      WHERE id = auth.uid()
        AND duty_role IN ('dispatcher', 'team_lead')
    );
$$;

CREATE FUNCTION private.case_assigned(p_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.requests q
    JOIN public.members m ON m.id = auth.uid()
    WHERE q.id = p_id
      AND private.responder_scope(q.station_id, q.zone)
      AND (
        q.assigned_responder_id = m.id
        OR q.assigned_team = m.team_id
      )
  );
$$;

CREATE FUNCTION private.can_work_case(p_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT private.case_assigned(p_id)
    OR EXISTS (
      SELECT 1
      FROM public.requests q
      WHERE q.id = p_id
        AND private.can_dispatch(q.station_id, q.zone)
    );
$$;

CREATE FUNCTION private.case_visible(p_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.requests q
    WHERE q.id = p_id
      AND private.responder_scope(q.station_id, q.zone)
  );
$$;

CREATE FUNCTION private.valid_assignment(
  p_station text,
  p_zone text,
  p_team text,
  p_member uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT
    (
      p_team IS NULL
      OR EXISTS (
        SELECT 1
        FROM public.teams t
        WHERE t.id = p_team
          AND t.is_active
          AND (
            t.station_id = p_station
            OR t.zone = p_zone
          )
      )
    )
    AND (
      p_member IS NULL
      OR EXISTS (
        SELECT 1
        FROM public.members m
        JOIN public.responder_members r ON r.id = m.id
        JOIN public.profiles p ON p.id = m.id
        JOIN public.stations s ON s.id = m.station_id
        JOIN public.teams t ON t.id = m.team_id
        WHERE m.id = p_member
          AND r.is_active
          AND s.is_active
          AND t.is_active
          AND p.role = 'first_responder'
          AND (
            m.station_id = p_station
            OR p_zone = ANY(m.sectors)
          )
          AND (
            p_team IS NULL
            OR m.team_id = p_team
          )
      )
    );
$$;

CREATE FUNCTION private.location_writable(
  p_team text,
  p_station text,
  p_member uuid,
  p_request uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT private.active_responder()
    AND p_member = auth.uid()
    AND EXISTS (
      SELECT 1
      FROM public.members m
      WHERE m.id = auth.uid()
        AND m.team_id = p_team
        AND m.station_id = p_station
        AND (
          p_request IS NULL
          OR private.case_assigned(p_request)
        )
    );
$$;

-- Privileged backend functions must perform their own authorization.
-- Ordinary authenticated table writes are checked here.
CREATE FUNCTION private.immutable_columns()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  k text;
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    FOREACH k IN ARRAY TG_ARGV LOOP
      IF (to_jsonb(NEW)->k)
        IS DISTINCT FROM (to_jsonb(OLD)->k) THEN
        RAISE EXCEPTION 'Column % is immutable', k
          USING ERRCODE = '42501';
      END IF;
    END LOOP;
  END IF;

  RETURN NEW;
END
$$;

CREATE FUNCTION private.guard_request_write()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF current_user NOT IN ('authenticated', 'anon') THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NOT private.is_resident()
      OR NEW.resident_id <> auth.uid()
      OR NEW.status <> 'pending'
      OR NEW.station_id IS NOT NULL
      OR NEW.zone IS NOT NULL
      OR NEW.assigned_team IS NOT NULL
      OR NEW.assigned_responder_id IS NOT NULL
      OR NEW.priority IS NOT NULL
      OR NEW.ai_depth_min IS NOT NULL
      OR NEW.ai_depth_max IS NOT NULL
      OR NEW.source NOT IN ('app', 'offline_sync') THEN
      RAISE EXCEPTION 'Invalid resident submission'
        USING ERRCODE = '42501';
    END IF;

  ELSIF private.is_resident() THEN
    IF OLD.resident_id <> auth.uid()
      OR NEW.status NOT IN ('cancelled', 'closed')
      OR OLD.status IN ('rescued', 'closed', 'cancelled')
      OR (
        to_jsonb(NEW) - ARRAY['status', 'updated_at']
      ) IS DISTINCT FROM (
        to_jsonb(OLD) - ARRAY['status', 'updated_at']
      ) THEN
      RAISE EXCEPTION
        'Residents may only cancel/close their own active request'
        USING ERRCODE = '42501';
    END IF;

  ELSE
    IF NOT private.can_work_case(OLD.id) THEN
      RAISE EXCEPTION 'Case is not assigned or dispatchable'
        USING ERRCODE = '42501';
    END IF;

    IF (
      to_jsonb(NEW) - ARRAY[
        'status',
        'last_known_eta_minutes',
        'assigned_team',
        'assigned_responder_id',
        'priority',
        'updated_at'
      ]
    ) IS DISTINCT FROM (
      to_jsonb(OLD) - ARRAY[
        'status',
        'last_known_eta_minutes',
        'assigned_team',
        'assigned_responder_id',
        'priority',
        'updated_at'
      ]
    ) THEN
      RAISE EXCEPTION 'Protected case fields cannot be changed'
        USING ERRCODE = '42501';
    END IF;

    IF NOT private.case_assigned(OLD.id)
      AND (
        NEW.last_known_eta_minutes
          IS DISTINCT FROM OLD.last_known_eta_minutes
        OR (
          NEW.status IS DISTINCT FROM OLD.status
          AND NEW.status NOT IN (
            'pending',
            'acknowledged',
            'assigned'
          )
        )
      ) THEN
      RAISE EXCEPTION
        'Mission updates require an assigned member/team'
        USING ERRCODE = '42501';
    END IF;

    IF ROW(
      NEW.assigned_team,
      NEW.assigned_responder_id,
      NEW.priority
    ) IS DISTINCT FROM ROW(
      OLD.assigned_team,
      OLD.assigned_responder_id,
      OLD.priority
    ) THEN
      IF NOT private.can_dispatch(OLD.station_id, OLD.zone) THEN
        RAISE EXCEPTION 'Dispatcher/team lead required'
          USING ERRCODE = '42501';
      END IF;

      IF NOT private.valid_assignment(
        NEW.station_id,
        NEW.zone,
        NEW.assigned_team,
        NEW.assigned_responder_id
      ) THEN
        RAISE EXCEPTION 'Assignment is outside case scope'
          USING ERRCODE = '42501';
      END IF;
    END IF;
  END IF;

  RETURN NEW;
END
$$;

CREATE TRIGGER guard_request_write
BEFORE INSERT OR UPDATE ON public.requests
FOR EACH ROW
EXECUTE FUNCTION private.guard_request_write();

DO $$
DECLARE
  f record;
BEGIN
  FOR f IN
    SELECT p.oid::regprocedure AS signature
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'private'
      AND p.proname IN (
        'is_resident',
        'active_responder',
        'active_admin',
        'responder_scope',
        'can_dispatch',
        'case_assigned',
        'can_work_case',
        'case_visible',
        'valid_assignment',
        'location_writable',
        'immutable_columns',
        'guard_request_write'
      )
  LOOP
    EXECUTE format(
      'REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated',
      f.signature
    );

    EXECUTE format(
      'GRANT EXECUTE ON FUNCTION %s TO authenticated',
      f.signature
    );
  END LOOP;
END
$$;

-- Replace old permissive policies instead of OR-ing new rules with them.
DO $$
DECLARE
  p record;
  t text;
BEGIN
  FOR p IN
    SELECT tablename, policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = ANY(ARRAY[
        'requests',
        'responder_members',
        'stations',
        'members',
        'teams',
        'case_updates',
        'equipment_items',
        'road_status',
        'live_alerts',
        'panic_alerts',
        'shift_logs',
        'team_locations'
      ])
  LOOP
    EXECUTE format(
      'DROP POLICY %I ON public.%I',
      p.policyname,
      p.tablename
    );
  END LOOP;

  FOREACH t IN ARRAY ARRAY[
    'stations',
    'members',
    'teams',
    'case_updates',
    'equipment_items',
    'road_status',
    'live_alerts',
    'panic_alerts',
    'shift_logs',
    'team_locations'
  ]
  LOOP
    EXECUTE format(
      'ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',
      t
    );

    EXECUTE format(
      'REVOKE ALL ON public.%I FROM PUBLIC, anon, authenticated',
      t
    );

    EXECUTE format(
      'GRANT SELECT ON public.%I TO authenticated',
      t
    );

    EXECUTE format(
      'GRANT ALL ON public.%I TO service_role',
      t
    );
  END LOOP;
END
$$;

GRANT USAGE ON SCHEMA private TO service_role;

GRANT ALL ON
  public.profiles,
  public.requests,
  public.responder_members
TO service_role;

CREATE POLICY credentials_read_own
ON public.responder_members
FOR SELECT TO authenticated
USING (
  id = auth.uid()
  AND private.active_responder()
);

CREATE POLICY stations_read_scope
ON public.stations
FOR SELECT TO authenticated
USING (private.responder_scope(id, zone));

CREATE POLICY teams_read_scope
ON public.teams
FOR SELECT TO authenticated
USING (private.responder_scope(station_id, zone));

CREATE POLICY members_read_scope
ON public.members
FOR SELECT TO authenticated
USING (private.responder_scope(station_id, NULL));

GRANT INSERT (source)
ON public.requests TO authenticated;

GRANT UPDATE (
  status,
  last_known_eta_minutes,
  assigned_team,
  assigned_responder_id,
  priority
)
ON public.requests TO authenticated;

CREATE POLICY requests_resident_read
ON public.requests
FOR SELECT TO authenticated
USING (
  private.is_resident()
  AND resident_id = auth.uid()
);

CREATE POLICY requests_resident_insert
ON public.requests
FOR INSERT TO authenticated
WITH CHECK (
  private.is_resident()
  AND resident_id = auth.uid()
  AND status = 'pending'
);

CREATE POLICY requests_resident_cancel
ON public.requests
FOR UPDATE TO authenticated
USING (
  private.is_resident()
  AND resident_id = auth.uid()
  AND status NOT IN ('rescued', 'closed', 'cancelled')
)
WITH CHECK (
  private.is_resident()
  AND resident_id = auth.uid()
  AND status IN ('cancelled', 'closed')
);

CREATE POLICY requests_responder_read
ON public.requests
FOR SELECT TO authenticated
USING (private.responder_scope(station_id, zone));

CREATE POLICY requests_responder_update
ON public.requests
FOR UPDATE TO authenticated
USING (private.can_work_case(id))
WITH CHECK (private.responder_scope(station_id, zone));

GRANT INSERT ON public.case_updates TO authenticated;

CREATE POLICY updates_read
ON public.case_updates
FOR SELECT TO authenticated
USING (private.case_visible(request_id));

CREATE POLICY updates_insert
ON public.case_updates
FOR INSERT TO authenticated
WITH CHECK (
  author_id = auth.uid()
  AND (
    private.case_assigned(request_id)
    OR (
      private.can_work_case(request_id)
      AND (
        status IS NULL
        OR status IN ('pending', 'acknowledged', 'assigned')
      )
    )
  )
);

DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'equipment_items',
    'road_status',
    'live_alerts',
    'panic_alerts'
  ]
  LOOP
    EXECUTE format(
      'GRANT INSERT, UPDATE ON public.%I TO authenticated',
      t
    );

    EXECUTE format(
      'CREATE POLICY read_scope ON public.%I
       FOR SELECT TO authenticated
       USING (private.responder_scope(station_id,zone))',
      t
    );

    EXECUTE format(
      'CREATE POLICY insert_scope ON public.%I
       FOR INSERT TO authenticated
       WITH CHECK (
         created_by = auth.uid()
         AND private.%I(station_id,zone)
       )',
      t,
      CASE
        WHEN t IN ('equipment_items', 'live_alerts')
          THEN 'can_dispatch'
        ELSE 'responder_scope'
      END
    );

    EXECUTE format(
      'CREATE POLICY update_scope ON public.%I
       FOR UPDATE TO authenticated
       USING (
         private.responder_scope(station_id,zone)
         AND (
           private.can_dispatch(station_id,zone)
           OR (
             %L = ''road_status''
             AND created_by = auth.uid()
           )
         )
       )
       WITH CHECK (
         private.responder_scope(station_id,zone)
       )',
      t,
      t
    );

    EXECUTE format(
      'CREATE TRIGGER immutable_scope
       BEFORE UPDATE ON public.%I
       FOR EACH ROW EXECUTE FUNCTION private.immutable_columns(
         ''id'',
         ''station_id'',
         ''zone'',
         ''created_by'',
         ''created_at''
       )',
      t
    );
  END LOOP;
END
$$;

GRANT INSERT, UPDATE ON public.shift_logs TO authenticated;

CREATE POLICY shifts_read
ON public.shift_logs
FOR SELECT TO authenticated
USING (private.responder_scope(station_id, zone));

CREATE POLICY shifts_insert
ON public.shift_logs
FOR INSERT TO authenticated
WITH CHECK (
  member_id = auth.uid()
  AND private.active_responder()
  AND EXISTS (
    SELECT 1
    FROM public.members m
    WHERE m.id = auth.uid()
      AND m.station_id = shift_logs.station_id
  )
);

CREATE POLICY shifts_update
ON public.shift_logs
FOR UPDATE TO authenticated
USING (
  member_id = auth.uid()
  AND private.responder_scope(station_id, zone)
)
WITH CHECK (
  member_id = auth.uid()
  AND private.responder_scope(station_id, zone)
);

CREATE TRIGGER immutable_shift
BEFORE UPDATE ON public.shift_logs
FOR EACH ROW
EXECUTE FUNCTION private.immutable_columns(
  'id',
  'station_id',
  'zone',
  'member_id',
  'starts_at',
  'created_at'
);

GRANT INSERT, UPDATE ON public.team_locations TO authenticated;

CREATE POLICY locations_read
ON public.team_locations
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1
    FROM public.teams t
    WHERE t.id = team_locations.team_id
      AND private.responder_scope(t.station_id, t.zone)
  )
);

CREATE POLICY locations_insert
ON public.team_locations
FOR INSERT TO authenticated
WITH CHECK (
  private.location_writable(
    team_id,
    station_id,
    responder_id,
    request_id
  )
);

CREATE POLICY locations_update
ON public.team_locations
FOR UPDATE
TO authenticated
USING (
  private.location_writable(
    team_id,
    station_id,
    responder_id,
    request_id
  )
)
WITH CHECK (
  private.location_writable(
    team_id,
    station_id,
    responder_id,
    request_id
  )
);

CREATE TRIGGER immutable_location
BEFORE UPDATE ON public.team_locations
FOR EACH ROW
EXECUTE FUNCTION private.immutable_columns(
  'team_id',
  'station_id',
  'responder_id'
);

DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'stations',
    'teams',
    'members',
    'equipment_items',
    'road_status',
    'live_alerts',
    'panic_alerts',
    'shift_logs'
  ]
  LOOP
    EXECUTE format(
      'CREATE TRIGGER set_updated_at
       BEFORE UPDATE ON public.%I
       FOR EACH ROW
       EXECUTE FUNCTION private.set_updated_at()',
      t
    );

    IF t IN (
      'equipment_items',
      'road_status',
      'live_alerts',
      'panic_alerts',
      'shift_logs'
    ) THEN
      EXECUTE format(
        'CREATE INDEX ON public.%I(station_id,zone)',
        t
      );
    END IF;
  END LOOP;

  FOREACH t IN ARRAY ARRAY[
    'requests',
    'case_updates',
    'live_alerts',
    'team_locations',
    'panic_alerts'
  ]
  LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime'
        AND schemaname = 'public'
        AND tablename = t
    ) THEN
      EXECUTE format(
        'ALTER PUBLICATION supabase_realtime ADD TABLE public.%I',
        t
      );
    END IF;
  END LOOP;
END
$$;

COMMIT;
