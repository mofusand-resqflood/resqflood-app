-- RQF-403. Forward migration after 010.
BEGIN;

CREATE TABLE public.organisations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code text NOT NULL UNIQUE CHECK (length(btrim(code)) > 0),
  name text NOT NULL CHECK (length(btrim(name)) > 0),
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.shelters
  ADD COLUMN organisation_id uuid REFERENCES public.organisations(id),
  ADD COLUMN zone text,
  ADD COLUMN occupied integer
    GENERATED ALWAYS AS (current_occupancy) STORED,
  ADD CONSTRAINT shelters_id_organisation_key
    UNIQUE (id, organisation_id),
  ADD CONSTRAINT shelters_no_self_redirect
    CHECK (redirect_to IS DISTINCT FROM id);

-- Preserve the existing closed status and current_occupancy write API.
-- occupied is read-only, so the two counts cannot disagree.
ALTER TABLE public.shelter_managers
  ADD COLUMN organisation_id uuid REFERENCES public.organisations(id),
  ADD COLUMN shelter_id uuid,
  ADD COLUMN is_active boolean NOT NULL DEFAULT true,
  ADD CONSTRAINT manager_shelter_organisation_fk
    FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id);

-- Text labels/zones are not proof of tenancy.
CREATE TABLE private.legacy_manager_approvals AS
SELECT *
FROM public.shelter_managers
WHERE approval_status = 'approved';

REVOKE ALL ON private.legacy_manager_approvals
FROM PUBLIC, anon, authenticated;

UPDATE public.shelter_managers
SET
  approval_status = 'pending',
  rejection_reason =
    'An administrator must assign an organisation and shelter.',
  reviewed_by = NULL,
  reviewed_at = NULL
WHERE approval_status = 'approved';

ALTER TABLE public.shelter_managers
  ADD CONSTRAINT approved_manager_has_scope CHECK (
    approval_status <> 'approved'
    OR (
      organisation_id IS NOT NULL
      AND shelter_id IS NOT NULL
    )
  );

CREATE TABLE public.households (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  shelter_id uuid NOT NULL,
  anonymous_code uuid NOT NULL DEFAULT gen_random_uuid(),
  people_count integer NOT NULL CHECK (people_count BETWEEN 1 AND 10000),
  food_needed integer NOT NULL DEFAULT 0 CHECK (food_needed >= 0),
  water_needed integer NOT NULL DEFAULT 0 CHECK (water_needed >= 0),
  medical_needed integer NOT NULL DEFAULT 0 CHECK (medical_needed >= 0),
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id),
  UNIQUE (id, organisation_id, shelter_id),
  UNIQUE (organisation_id, shelter_id, anonymous_code),
  CHECK (
    food_needed <= people_count
    AND water_needed <= people_count
    AND medical_needed <= people_count
  )
);

-- No victim name, phone, resident/profile FK, address or free-text payload.
CREATE TABLE public.checkins (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  shelter_id uuid NOT NULL,
  household_id uuid NOT NULL,
  checked_in_at timestamptz NOT NULL DEFAULT now(),
  checked_out_at timestamptz,
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id),
  FOREIGN KEY (household_id, organisation_id, shelter_id)
    REFERENCES public.households(id, organisation_id, shelter_id),
  CHECK (
    checked_out_at IS NULL
    OR checked_out_at >= checked_in_at
  )
);

CREATE UNIQUE INDEX checkins_one_active_household
ON public.checkins(household_id)
WHERE checked_out_at IS NULL;

CREATE TABLE public.aid_pledges (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  shelter_id uuid NOT NULL,
  item_name text NOT NULL,
  quantity numeric(14,3) NOT NULL CHECK (quantity > 0),
  unit text NOT NULL DEFAULT 'unit',
  status text NOT NULL DEFAULT 'pledged'
    CHECK (
      status IN (
        'pledged',
        'in_transit',
        'delivered',
        'cancelled'
      )
    ),
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id),
  UNIQUE (id, organisation_id, shelter_id)
);

CREATE TABLE public.stock_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  shelter_id uuid NOT NULL,
  sku text NOT NULL,
  name text NOT NULL,
  unit text NOT NULL DEFAULT 'unit',
  quantity numeric(14,3) NOT NULL DEFAULT 0 CHECK (quantity >= 0),
  low_threshold numeric(14,3) NOT NULL DEFAULT 0 CHECK (low_threshold >= 0),
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id),
  UNIQUE (id, organisation_id, shelter_id),
  UNIQUE (organisation_id, shelter_id, sku)
);

CREATE TABLE public.stock_movements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  shelter_id uuid NOT NULL,
  stock_item_id uuid NOT NULL,
  delta numeric(14,3) NOT NULL CHECK (delta <> 0),
  reason text NOT NULL CHECK (
    reason IN ('received', 'issued', 'adjustment')
  ),
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id),
  FOREIGN KEY (stock_item_id, organisation_id, shelter_id)
    REFERENCES public.stock_items(id, organisation_id, shelter_id)
);

CREATE TABLE public.restock_orders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  shelter_id uuid NOT NULL,
  stock_item_id uuid NOT NULL,
  quantity numeric(14,3) NOT NULL CHECK (quantity > 0),
  status text NOT NULL DEFAULT 'requested'
    CHECK (
      status IN (
        'requested',
        'ordered',
        'received',
        'cancelled'
      )
    ),
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id),
  FOREIGN KEY (stock_item_id, organisation_id, shelter_id)
    REFERENCES public.stock_items(id, organisation_id, shelter_id)
);

CREATE TABLE public.convoys (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  shelter_id uuid NOT NULL,
  code text NOT NULL,
  vehicle_count integer NOT NULL DEFAULT 1 CHECK (vehicle_count > 0),
  status text NOT NULL DEFAULT 'planned'
    CHECK (
      status IN (
        'planned',
        'en_route',
        'arrived',
        'cancelled'
      )
    ),
  departure_at timestamptz,
  arrival_at timestamptz,
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id),
  UNIQUE (id, organisation_id, shelter_id),
  UNIQUE (organisation_id, shelter_id, code),
  CHECK (
    arrival_at IS NULL
    OR departure_at IS NULL
    OR arrival_at >= departure_at
  )
);

CREATE TABLE public.convoy_steps (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  shelter_id uuid NOT NULL,
  convoy_id uuid NOT NULL,
  step_order integer NOT NULL CHECK (step_order > 0),
  label text NOT NULL,
  latitude double precision CHECK (latitude BETWEEN -90 AND 90),
  longitude double precision CHECK (longitude BETWEEN -180 AND 180),
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'arrived', 'skipped')),
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id),
  FOREIGN KEY (convoy_id, organisation_id, shelter_id)
    REFERENCES public.convoys(id, organisation_id, shelter_id),
  UNIQUE (convoy_id, step_order),
  CHECK ((latitude IS NULL) = (longitude IS NULL))
);

CREATE TABLE public.arrival_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  shelter_id uuid NOT NULL,
  household_id uuid,
  convoy_id uuid,
  people_count integer NOT NULL CHECK (people_count > 0),
  source text NOT NULL
    CHECK (source IN ('walk_in', 'responder', 'convoy')),
  arrived_at timestamptz NOT NULL DEFAULT now(),
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id),
  FOREIGN KEY (household_id, organisation_id, shelter_id)
    REFERENCES public.households(id, organisation_id, shelter_id),
  FOREIGN KEY (convoy_id, organisation_id, shelter_id)
    REFERENCES public.convoys(id, organisation_id, shelter_id)
);

CREATE TABLE public.deliveries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  shelter_id uuid NOT NULL,
  convoy_id uuid,
  aid_pledge_id uuid,
  stock_item_id uuid,
  quantity numeric(14,3) NOT NULL CHECK (quantity > 0),
  status text NOT NULL DEFAULT 'planned'
    CHECK (
      status IN (
        'planned',
        'dispatched',
        'received',
        'cancelled'
      )
    ),
  received_at timestamptz,
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id),
  FOREIGN KEY (convoy_id, organisation_id, shelter_id)
    REFERENCES public.convoys(id, organisation_id, shelter_id),
  FOREIGN KEY (aid_pledge_id, organisation_id, shelter_id)
    REFERENCES public.aid_pledges(id, organisation_id, shelter_id),
  FOREIGN KEY (stock_item_id, organisation_id, shelter_id)
    REFERENCES public.stock_items(id, organisation_id, shelter_id)
);

CREATE TABLE public.chat_channels (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  shelter_id uuid NOT NULL,
  name text NOT NULL,
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id),
  UNIQUE (id, organisation_id, shelter_id),
  UNIQUE (organisation_id, shelter_id, name)
);

CREATE TABLE public.chat_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  shelter_id uuid NOT NULL,
  channel_id uuid NOT NULL,
  body text NOT NULL CHECK (
    length(btrim(body)) BETWEEN 1 AND 4000
  ),
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id),
  FOREIGN KEY (channel_id, organisation_id, shelter_id)
    REFERENCES public.chat_channels(id, organisation_id, shelter_id)
);

CREATE TABLE public.volunteers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  shelter_id uuid NOT NULL,
  display_name text NOT NULL,
  skills text[] NOT NULL DEFAULT '{}',
  is_active boolean NOT NULL DEFAULT true,
  created_by uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id)
);

CREATE TABLE public.equipment (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  shelter_id uuid NOT NULL,
  asset_code text NOT NULL,
  name text NOT NULL,
  quantity integer NOT NULL DEFAULT 1 CHECK (quantity >= 0),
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
  FOREIGN KEY (shelter_id, organisation_id)
    REFERENCES public.shelters(id, organisation_id),
  UNIQUE (organisation_id, shelter_id, asset_code)
);

CREATE FUNCTION private.manager_scope(
  p_org uuid,
  p_shelter uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.shelter_managers m
    JOIN public.profiles p ON p.id = m.id
    JOIN public.organisations o ON o.id = m.organisation_id
    JOIN public.shelters s
      ON s.id = m.shelter_id
      AND s.organisation_id = o.id
    WHERE m.id = auth.uid()
      AND p.role = 'shelter_manager'
      AND m.approval_status = 'approved'
      AND m.is_active
      AND o.is_active
      AND m.organisation_id = p_org
      AND m.shelter_id = p_shelter
  );
$$;

CREATE OR REPLACE FUNCTION private.is_approved_shelter_manager()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.shelter_managers m
    WHERE m.id = auth.uid()
      AND private.manager_scope(
        m.organisation_id,
        m.shelter_id
      )
  );
$$;

CREATE FUNCTION private.operational_account()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT
    private.is_resident()
    OR private.active_responder()
    OR private.is_approved_shelter_manager();
$$;

REVOKE ALL ON FUNCTION
  private.manager_scope(uuid, uuid),
  private.is_approved_shelter_manager(),
  private.operational_account()
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION
  private.manager_scope(uuid, uuid),
  private.is_approved_shelter_manager(),
  private.operational_account()
TO authenticated;

DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'organisations',
    'shelter_managers',
    'households',
    'checkins',
    'arrival_logs',
    'aid_pledges',
    'stock_items',
    'stock_movements',
    'restock_orders',
    'convoys',
    'convoy_steps',
    'deliveries',
    'chat_channels',
    'chat_messages',
    'volunteers',
    'equipment'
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

    IF t NOT IN ('organisations', 'shelter_managers') THEN
      EXECUTE format(
        'GRANT INSERT ON public.%I TO authenticated',
        t
      );

      EXECUTE format(
        'CREATE POLICY tenant_read ON public.%I
         FOR SELECT TO authenticated
         USING (
           private.manager_scope(organisation_id,shelter_id)
         )',
        t
      );

      EXECUTE format(
        'CREATE POLICY tenant_insert ON public.%I
         FOR INSERT TO authenticated
         WITH CHECK (
           created_by = auth.uid()
           AND private.manager_scope(organisation_id,shelter_id)
         )',
        t
      );

      -- Arrival and stock movement logs are append-only.
      IF t NOT IN ('arrival_logs', 'stock_movements') THEN
        EXECUTE format(
          'GRANT UPDATE, DELETE ON public.%I TO authenticated',
          t
        );

        EXECUTE format(
          'CREATE POLICY tenant_update ON public.%I
           FOR UPDATE TO authenticated
           USING (
             private.manager_scope(organisation_id,shelter_id)
             AND (
               %L <> ''chat_messages''
               OR created_by = auth.uid()
             )
           )
           WITH CHECK (
             private.manager_scope(organisation_id,shelter_id)
           )',
          t,
          t
        );

        EXECUTE format(
          'CREATE POLICY tenant_delete ON public.%I
           FOR DELETE TO authenticated
           USING (
             private.manager_scope(organisation_id,shelter_id)
             AND (
               %L <> ''chat_messages''
               OR created_by = auth.uid()
             )
           )',
          t,
          t
        );

        EXECUTE format(
          'CREATE TRIGGER immutable_tenant
           BEFORE UPDATE ON public.%I
           FOR EACH ROW
           EXECUTE FUNCTION private.immutable_columns(
             ''id'',
             ''organisation_id'',
             ''shelter_id'',
             ''created_by'',
             ''created_at'',
             ''household_id'',
             ''stock_item_id'',
             ''convoy_id'',
             ''aid_pledge_id'',
             ''channel_id'',
             ''anonymous_code''
           )',
          t
        );

        EXECUTE format(
          'CREATE TRIGGER set_updated_at
           BEFORE UPDATE ON public.%I
           FOR EACH ROW
           EXECUTE FUNCTION private.set_updated_at()',
          t
        );
      END IF;

      EXECUTE format(
        'CREATE INDEX ON public.%I(organisation_id,shelter_id)',
        t
      );
    END IF;
  END LOOP;
END
$$;

DROP POLICY IF EXISTS shelter_managers_select_own
ON public.shelter_managers;

CREATE POLICY managers_read_approved_self
ON public.shelter_managers
FOR SELECT TO authenticated
USING (
  id = auth.uid()
  AND private.manager_scope(organisation_id, shelter_id)
);

CREATE POLICY organisations_read_own
ON public.organisations
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1
    FROM public.shelter_managers m
    WHERE m.id = auth.uid()
      AND m.organisation_id = organisations.id
      AND private.manager_scope(
        m.organisation_id,
        m.shelter_id
      )
  )
);

CREATE TRIGGER organisations_updated
BEFORE UPDATE ON public.organisations
FOR EACH ROW
EXECUTE FUNCTION private.set_updated_at();

-- Rebuild shared policies so pending managers cannot use resident rules.
DROP POLICY profiles_select_own ON public.profiles;

CREATE POLICY profiles_select_own
ON public.profiles
FOR SELECT TO authenticated
USING (
  id = auth.uid()
  AND private.operational_account()
);

DROP POLICY profiles_update_own ON public.profiles;

CREATE POLICY profiles_update_own
ON public.profiles
FOR UPDATE TO authenticated
USING (
  id = auth.uid()
  AND private.operational_account()
)
WITH CHECK (
  id = auth.uid()
  AND private.operational_account()
);

DROP POLICY shelters_select_authenticated ON public.shelters;

CREATE POLICY shelters_read
ON public.shelters
FOR SELECT TO authenticated
USING (
  private.is_resident()
  OR private.active_responder()
  OR private.manager_scope(organisation_id, id)
);

GRANT ALL ON public.shelters TO service_role;

GRANT UPDATE (
  name,
  address,
  latitude,
  longitude,
  capacity,
  current_occupancy,
  status,
  redirect_to,
  contact_phone
)
ON public.shelters TO authenticated;

CREATE POLICY shelters_update_own
ON public.shelters
FOR UPDATE TO authenticated
USING (private.manager_scope(organisation_id, id))
WITH CHECK (private.manager_scope(organisation_id, id));

CREATE TRIGGER immutable_shelter
BEFORE UPDATE ON public.shelters
FOR EACH ROW
EXECUTE FUNCTION private.immutable_columns(
  'id',
  'organisation_id',
  'zone',
  'created_at'
);

-- These official resident feeds have no tenant ownership columns.
-- Preserve resident/responder access, but do not expose them as manager data.
DROP POLICY announcements_select_published ON public.announcements;

CREATE POLICY announcements_select_published
ON public.announcements
FOR SELECT TO authenticated
USING (
  (
    private.is_resident()
    OR private.active_responder()
  )
  AND is_published
  AND (
    published_at IS NULL
    OR published_at <= now()
  )
  AND (
    expires_at IS NULL
    OR expires_at > now()
  )
);

DROP POLICY blocked_roads_select_verified_or_own
ON public.blocked_roads;

CREATE POLICY blocked_roads_select_verified_or_own
ON public.blocked_roads
FOR SELECT TO authenticated
USING (
  (
    private.is_resident()
    OR private.active_responder()
  )
  AND (
    status = 'verified'
    OR reporter_id = auth.uid()
  )
);

DROP POLICY blocked_roads_insert_own_pending
ON public.blocked_roads;

CREATE POLICY blocked_roads_insert_own_pending
ON public.blocked_roads
FOR INSERT TO authenticated
WITH CHECK (
  private.is_resident()
  AND reporter_id = auth.uid()
  AND status = 'pending'
);

-- Storage must not be a back door for pending managers.
DROP POLICY "resident uploads own incident photo"
ON storage.objects;

DROP POLICY "resident reads own incident photo"
ON storage.objects;

CREATE POLICY "resident uploads own incident photo"
ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  private.is_resident()
  AND bucket_id = 'incident-photos'
  AND (storage.foldername(name))[1] = auth.uid()::text
);

CREATE POLICY "resident reads own incident photo"
ON storage.objects
FOR SELECT TO authenticated
USING (
  private.is_resident()
  AND bucket_id = 'incident-photos'
  AND (storage.foldername(name))[1] = auth.uid()::text
);

CREATE FUNCTION private.responder_photo_visible(p_name text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.requests q
    WHERE q.photo_path = p_name
      AND private.responder_scope(q.station_id, q.zone)
  );
$$;

REVOKE ALL ON FUNCTION private.responder_photo_visible(text)
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION private.responder_photo_visible(text)
TO authenticated;

CREATE POLICY "responders read scoped case photos"
ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'incident-photos'
  AND private.responder_photo_visible(name)
);

-- PostgreSQL 15+: invoker RLS, explicit aggregates, no victim identifiers.
CREATE VIEW public.area_needs
WITH (
  security_invoker = true,
  security_barrier = true
)
AS
SELECT
  s.organisation_id,
  s.id AS shelter_id,
  s.zone,
  count(h.id)::bigint AS household_count,
  coalesce(sum(h.people_count), 0)::bigint AS people_count,
  coalesce(sum(h.food_needed), 0)::bigint AS food_needed,
  coalesce(sum(h.water_needed), 0)::bigint AS water_needed,
  coalesce(sum(h.medical_needed), 0)::bigint AS medical_needed
FROM public.shelters s
LEFT JOIN public.checkins c
  ON c.shelter_id = s.id
  AND c.organisation_id = s.organisation_id
  AND c.checked_out_at IS NULL
LEFT JOIN public.households h
  ON h.id = c.household_id
  AND h.organisation_id = c.organisation_id
  AND h.shelter_id = c.shelter_id
WHERE private.manager_scope(s.organisation_id, s.id)
GROUP BY s.organisation_id, s.id, s.zone;

REVOKE ALL ON public.area_needs
FROM PUBLIC, anon, authenticated;

GRANT SELECT ON public.area_needs
TO authenticated, service_role;

-- This self-scoped RPC is readable before approval.
-- It accepts no arbitrary user ID and exposes no operational records.
CREATE FUNCTION public.my_account_status()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'id', p.id,
    'role', p.role,
    'phone', p.phone,
    'is_active',
      CASE
        WHEN p.role = 'first_responder'
          THEN private.active_responder()
        WHEN p.role = 'shelter_manager'
          THEN coalesce(m.is_active, true)
        ELSE true
      END,
    'approval_status',
      CASE
        WHEN private.is_approved_shelter_manager()
          THEN 'approved'
        WHEN m.approval_status = 'rejected'
          THEN 'rejected'
        ELSE 'pending'
      END,
    'organisation', m.organisation,
    'organisation_id', m.organisation_id,
    'shelter_id', m.shelter_id,
    'authorised_zones', coalesce(m.authorised_zones, '{}'::text[]),
    'rejection_reason', m.rejection_reason
  )
  FROM public.profiles p
  LEFT JOIN public.shelter_managers m ON m.id = p.id
  WHERE p.id = auth.uid();
$$;

CREATE FUNCTION public.apply_shelter_manager()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  actor uuid := auth.uid();
  profile_role text;
BEGIN
  IF actor IS NULL THEN
    RAISE EXCEPTION 'Sign in first'
      USING ERRCODE = '42501';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.responder_members
    WHERE id = actor
  ) THEN
    RAISE EXCEPTION 'Responder accounts cannot self-convert'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.profiles(id, role, phone)
  SELECT u.id, 'shelter_manager', u.phone
  FROM auth.users u
  WHERE u.id = actor
  ON CONFLICT (id) DO NOTHING;

  SELECT role INTO profile_role
  FROM public.profiles
  WHERE id = actor
  FOR UPDATE;

  IF profile_role IS NULL
    OR profile_role NOT IN ('resident', 'shelter_manager') THEN
    RAISE EXCEPTION 'Account cannot apply as a manager'
      USING ERRCODE = '42501';
  END IF;

  IF profile_role = 'resident' THEN
    UPDATE public.profiles
    SET role = 'shelter_manager'
    WHERE id = actor;
  END IF;

  INSERT INTO public.shelter_managers(id)
  VALUES (actor)
  ON CONFLICT (id) DO NOTHING;

  RETURN public.my_account_status();
END
$$;

CREATE FUNCTION public.review_shelter_manager(
  p_manager uuid,
  p_action text,
  p_organisation uuid DEFAULT NULL,
  p_shelter uuid DEFAULT NULL,
  p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  org_name text;
  shelter_zone text;
  result jsonb;
BEGIN
  IF NOT private.active_admin() THEN
    RAISE EXCEPTION 'Active administrator required'
      USING ERRCODE = '42501';
  END IF;

  IF p_action IS NULL
    OR p_action NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'Expected approve or reject'
      USING ERRCODE = '22023';
  END IF;

  PERFORM 1
  FROM public.profiles
  WHERE id = p_manager
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Manager account not found'
      USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.responder_members
    WHERE id = p_manager
  ) THEN
    RAISE EXCEPTION 'Cannot convert a responder account'
      USING ERRCODE = '22023';
  END IF;

  IF p_action = 'approve' THEN
    SELECT o.name, s.zone
    INTO org_name, shelter_zone
    FROM public.organisations o
    JOIN public.shelters s ON s.organisation_id = o.id
    WHERE o.id = p_organisation
      AND s.id = p_shelter
      AND o.is_active;

    IF NOT FOUND THEN
      RAISE EXCEPTION
        'Choose an active organisation and its shelter'
        USING ERRCODE = '22023';
    END IF;
  END IF;

  UPDATE public.profiles
  SET role = 'shelter_manager'
  WHERE id = p_manager;

  INSERT INTO public.shelter_managers AS m (
    id,
    approval_status,
    organisation,
    organisation_id,
    shelter_id,
    authorised_zones,
    rejection_reason,
    reviewed_by,
    reviewed_at,
    is_active
  )
  VALUES (
    p_manager,
    CASE
      WHEN p_action = 'approve' THEN 'approved'
      ELSE 'rejected'
    END,
    coalesce(org_name, ''),
    CASE
      WHEN p_action = 'approve' THEN p_organisation
    END,
    CASE
      WHEN p_action = 'approve' THEN p_shelter
    END,
    CASE
      WHEN shelter_zone IS NULL THEN '{}'::text[]
      ELSE ARRAY[shelter_zone]
    END,
    CASE
      WHEN p_action = 'reject' THEN nullif(btrim(p_reason), '')
    END,
    auth.uid(),
    now(),
    true
  )
  ON CONFLICT (id) DO UPDATE
  SET
    approval_status = EXCLUDED.approval_status,
    organisation = EXCLUDED.organisation,
    organisation_id = EXCLUDED.organisation_id,
    shelter_id = EXCLUDED.shelter_id,
    authorised_zones = EXCLUDED.authorised_zones,
    rejection_reason = EXCLUDED.rejection_reason,
    reviewed_by = EXCLUDED.reviewed_by,
    reviewed_at = EXCLUDED.reviewed_at,
    is_active = EXCLUDED.is_active;

  SELECT to_jsonb(m)
  INTO result
  FROM public.shelter_managers m
  WHERE id = p_manager;

  RETURN result;
END
$$;

REVOKE ALL ON FUNCTION
  public.my_account_status(),
  public.apply_shelter_manager(),
  public.review_shelter_manager(uuid, text, uuid, uuid, text)
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION
  public.my_account_status(),
  public.apply_shelter_manager(),
  public.review_shelter_manager(uuid, text, uuid, uuid, text)
TO authenticated;

DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'shelters',
    'aid_pledges',
    'convoys',
    'chat_messages',
    'stock_items'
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
