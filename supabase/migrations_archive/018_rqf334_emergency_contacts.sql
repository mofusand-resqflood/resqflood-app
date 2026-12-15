-- RQF-334: Residents manage their own emergency contacts.
--
-- Creates public.emergency_contacts with Row Level Security.
-- A resident can only read, add, edit and delete their OWN contacts.
-- Responders and shelter managers get no access in this story.
-- It does not change any existing table. Safe to run again.

BEGIN;

-- 1. Table -----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.emergency_contacts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  resident_id uuid NOT NULL DEFAULT auth.uid()
    REFERENCES public.profiles (id) ON DELETE CASCADE,

  name text NOT NULL
    CHECK (char_length(btrim(name)) BETWEEN 1 AND 80),

  -- Digits only, optional leading +, 7 to 15 digits (the app removes
  -- spaces and dashes before saving).
  phone text NOT NULL
    CHECK (phone ~ '^\+?[0-9]{7,15}$'),

  relationship text NOT NULL DEFAULT ''
    CHECK (char_length(relationship) <= 40),

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  -- The same number cannot be saved twice for one resident.
  CONSTRAINT emergency_contacts_resident_phone_key
    UNIQUE (resident_id, phone)
);

CREATE INDEX IF NOT EXISTS emergency_contacts_resident_idx
  ON public.emergency_contacts (resident_id, created_at);

-- 2. updated_at trigger (reuses private.set_updated_at from migration 001) --
DROP TRIGGER IF EXISTS emergency_contacts_set_updated_at
  ON public.emergency_contacts;

CREATE TRIGGER emergency_contacts_set_updated_at
BEFORE UPDATE ON public.emergency_contacts
FOR EACH ROW
EXECUTE FUNCTION private.set_updated_at();

-- 3. Privileges -------------------------------------------------------------
REVOKE ALL PRIVILEGES ON TABLE public.emergency_contacts
FROM PUBLIC, anon, authenticated;

GRANT SELECT, DELETE ON public.emergency_contacts TO authenticated;

GRANT INSERT (resident_id, name, phone, relationship)
ON public.emergency_contacts TO authenticated;

-- resident_id is not updatable, so a contact cannot be moved to another user.
GRANT UPDATE (name, phone, relationship)
ON public.emergency_contacts TO authenticated;

-- 4. Row Level Security -----------------------------------------------------
ALTER TABLE public.emergency_contacts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS emergency_contacts_select_own
  ON public.emergency_contacts;
DROP POLICY IF EXISTS emergency_contacts_insert_own
  ON public.emergency_contacts;
DROP POLICY IF EXISTS emergency_contacts_update_own
  ON public.emergency_contacts;
DROP POLICY IF EXISTS emergency_contacts_delete_own
  ON public.emergency_contacts;

CREATE POLICY emergency_contacts_select_own
ON public.emergency_contacts
FOR SELECT
TO authenticated
USING (resident_id = (SELECT auth.uid()));

CREATE POLICY emergency_contacts_insert_own
ON public.emergency_contacts
FOR INSERT
TO authenticated
WITH CHECK (
  resident_id = (SELECT auth.uid())
  AND (SELECT private.is_resident())
);

CREATE POLICY emergency_contacts_update_own
ON public.emergency_contacts
FOR UPDATE
TO authenticated
USING (resident_id = (SELECT auth.uid()))
WITH CHECK (resident_id = (SELECT auth.uid()));

CREATE POLICY emergency_contacts_delete_own
ON public.emergency_contacts
FOR DELETE
TO authenticated
USING (resident_id = (SELECT auth.uid()));

COMMIT;