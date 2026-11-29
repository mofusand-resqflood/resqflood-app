-- ResQFlood | First Responder | Foundation: Responder members, RLS and Realtime
-- Supports RQF-354: Admin-only member pre-registration, hashed 6-digit PINs, and deactivation.

CREATE TABLE IF NOT EXISTS public.responder_members (
  id uuid PRIMARY KEY REFERENCES public.profiles (id) ON DELETE CASCADE,

  station_id text NOT NULL CHECK (char_length(trim(station_id)) > 0),
  member_id text NOT NULL CHECK (char_length(trim(member_id)) > 0),

  role text NOT NULL DEFAULT 'first_responder'
    CHECK (role IN ('first_responder', 'admin')),

  pin_salt text NOT NULL,
  pin_hash text NOT NULL,

  is_active boolean NOT NULL DEFAULT true,
  deactivated_at timestamptz,
  created_by uuid REFERENCES public.profiles (id) ON DELETE SET NULL,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  UNIQUE (station_id, member_id)
);

CREATE INDEX IF NOT EXISTS responder_members_station_active_idx
  ON public.responder_members (station_id, is_active);

DROP TRIGGER IF EXISTS responder_members_set_updated_at ON public.responder_members;
CREATE TRIGGER responder_members_set_updated_at
BEFORE UPDATE ON public.responder_members
FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

-- Lock down privileges: only the server-side service_role (Edge Function) can insert/update/delete.
REVOKE ALL PRIVILEGES ON TABLE public.responder_members FROM PUBLIC, anon, authenticated;

ALTER TABLE public.responder_members ENABLE ROW LEVEL SECURITY;

-- Authenticated responders can read only non-sensitive columns of their own record.
-- pin_salt and pin_hash are deliberately excluded from client SELECT privileges.
GRANT SELECT (
  id,
  station_id,
  member_id,
  role,
  is_active,
  deactivated_at,
  created_at,
  updated_at
)
ON public.responder_members TO authenticated;

DROP POLICY IF EXISTS responder_members_select_own ON public.responder_members;
CREATE POLICY responder_members_select_own
ON public.responder_members
FOR SELECT
TO authenticated
USING (id = (SELECT auth.uid()));