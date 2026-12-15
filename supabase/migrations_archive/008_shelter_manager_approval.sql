-- ResQFlood | Shelter Manager | Approval workflow, authorised zones, organisation, and RLS lockdown
-- Supports RQF-407: Unapproved shelter managers see Waiting for approval and can read no operational data.

CREATE TABLE IF NOT EXISTS public.shelter_managers (
  id uuid PRIMARY KEY REFERENCES public.profiles (id) ON DELETE CASCADE,

  approval_status text NOT NULL DEFAULT 'pending'
    CHECK (approval_status IN ('pending', 'approved', 'rejected')),

  organisation text NOT NULL DEFAULT '',
  authorised_zones text[] NOT NULL DEFAULT ARRAY[]::text[],
  rejection_reason text,

  reviewed_by uuid REFERENCES public.profiles (id) ON DELETE SET NULL,
  reviewed_at timestamptz,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS shelter_managers_approval_status_idx
  ON public.shelter_managers (approval_status);

DROP TRIGGER IF EXISTS shelter_managers_set_updated_at ON public.shelter_managers;
CREATE TRIGGER shelter_managers_set_updated_at
BEFORE UPDATE ON public.shelter_managers
FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

-- Helper function used by RLS policies to verify an approved shelter manager
CREATE OR REPLACE FUNCTION private.is_approved_shelter_manager()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.profiles p
    JOIN public.shelter_managers sm ON sm.id = p.id
    WHERE p.id = (SELECT auth.uid())
      AND p.role = 'shelter_manager'
      AND sm.approval_status = 'approved'
  );
$$;

REVOKE ALL ON FUNCTION private.is_approved_shelter_manager() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.is_approved_shelter_manager() TO authenticated;

-- Lock down privileges: only the server-side service_role (approve_manager Edge Function)
-- can insert, approve, reject, or set organisation / authorised_zones.
REVOKE ALL PRIVILEGES ON TABLE public.shelter_managers FROM PUBLIC, anon, authenticated;

ALTER TABLE public.shelter_managers ENABLE ROW LEVEL SECURITY;

-- Authenticated shelter managers can read only their own approval status record.
GRANT SELECT (
  id,
  approval_status,
  organisation,
  authorised_zones,
  rejection_reason,
  reviewed_at,
  created_at,
  updated_at
)
ON public.shelter_managers TO authenticated;

DROP POLICY IF EXISTS shelter_managers_select_own ON public.shelter_managers;
CREATE POLICY shelter_managers_select_own
ON public.shelter_managers
FOR SELECT
TO authenticated
USING (id = (SELECT auth.uid()));

-- Ensure unapproved shelter managers cannot read operational tables (requests, announcements, blocked_roads, shelters).
DROP POLICY IF EXISTS shelters_select_authenticated ON public.shelters;
CREATE POLICY shelters_select_authenticated
ON public.shelters
FOR SELECT
TO authenticated
USING (
  (SELECT auth.uid()) IS NOT NULL
  AND (
    EXISTS (
      SELECT 1
      FROM public.profiles p
      WHERE p.id = (SELECT auth.uid())
        AND p.role <> 'shelter_manager'
    )
    OR private.is_approved_shelter_manager()
  )
);

DROP POLICY IF EXISTS announcements_select_published ON public.announcements;
CREATE POLICY announcements_select_published
ON public.announcements
FOR SELECT
TO authenticated
USING (
  is_published = true
  AND (published_at IS NULL OR published_at <= now())
  AND (expires_at IS NULL OR expires_at > now())
  AND (
    EXISTS (
      SELECT 1
      FROM public.profiles p
      WHERE p.id = (SELECT auth.uid())
        AND p.role <> 'shelter_manager'
    )
    OR private.is_approved_shelter_manager()
  )
);

DROP POLICY IF EXISTS blocked_roads_select_verified_or_own ON public.blocked_roads;
CREATE POLICY blocked_roads_select_verified_or_own
ON public.blocked_roads
FOR SELECT
TO authenticated
USING (
  (status = 'verified' OR reporter_id = (SELECT auth.uid()))
  AND (
    EXISTS (
      SELECT 1
      FROM public.profiles p
      WHERE p.id = (SELECT auth.uid())
        AND p.role <> 'shelter_manager'
    )
    OR private.is_approved_shelter_manager()
  )
);