-- ============================================================
-- RQF-360: Responder Profile, Team Membership and Duty Status
-- Migration: 023
-- ============================================================

-- 1. Add individual responder duty status.
ALTER TABLE public.responder_members
ADD COLUMN IF NOT EXISTS duty_status text NOT NULL DEFAULT 'off_duty';

ALTER TABLE public.responder_members
ALTER COLUMN duty_status SET DEFAULT 'off_duty';
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conrelid = 'public.responder_members'::regclass
          AND conname = 'responder_members_duty_status_check'
    ) THEN
        ALTER TABLE public.responder_members
        ADD CONSTRAINT responder_members_duty_status_check
        CHECK (duty_status IN ('on_duty', 'off_duty'));
    END IF;
END;
$$;

-- 2. Create primary team membership table.
CREATE TABLE IF NOT EXISTS public.team_memberships (
    profile_id uuid PRIMARY KEY
        REFERENCES public.profiles(id) ON DELETE CASCADE,
    team_id uuid NOT NULL
        REFERENCES public.teams(id) ON DELETE CASCADE,
    duty_status text NOT NULL DEFAULT 'off_duty'
        CHECK (duty_status IN ('on_duty', 'off_duty')),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.team_memberships ENABLE ROW LEVEL SECURITY;

-- 3. Team membership read policies.
DROP POLICY IF EXISTS team_memberships_select_own
ON public.team_memberships;

CREATE POLICY team_memberships_select_own
ON public.team_memberships
FOR SELECT
TO authenticated
USING (profile_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS team_memberships_select_dispatcher
ON public.team_memberships;

CREATE POLICY team_memberships_select_dispatcher
ON public.team_memberships
FOR SELECT
TO authenticated
USING (
    EXISTS (
        SELECT 1
        FROM public.profiles p
        WHERE p.id = (SELECT auth.uid())
          AND p.role = 'dispatcher'
          AND p.is_active IS TRUE
          AND p.approval_status = 'approved'
    )
);

-- 4. Get current user's duty status.
-- Team membership is the primary source.
-- Responder record is the fallback for unassigned responders.
CREATE OR REPLACE FUNCTION public.get_my_duty_status()
RETURNS text
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    v_role text;
    v_status text;
BEGIN
    SELECT p.role INTO v_role
    FROM public.profiles p
    WHERE p.id = auth.uid()
      AND p.is_active IS TRUE
      AND p.approval_status = 'approved';

    IF v_role IS NULL OR v_role NOT IN (
        'team_lead', 'first_responder', 'field_responder'
    ) THEN
        RAISE EXCEPTION 'Approved responder access required'
            USING ERRCODE = '42501';
    END IF;

    SELECT tm.duty_status INTO v_status
    FROM public.team_memberships tm
    WHERE tm.profile_id = auth.uid();

    IF v_status IS NOT NULL THEN
        RETURN v_status;
    END IF;

    IF v_role IN ('first_responder', 'field_responder') THEN
        SELECT rm.duty_status INTO v_status
        FROM public.responder_members rm
        WHERE rm.id = auth.uid()
          AND rm.is_active IS TRUE;
    END IF;

    IF v_status IS NULL THEN
        RAISE EXCEPTION 'Active team membership or responder record not found'
            USING ERRCODE = '42501';
    END IF;

    RETURN v_status;
END;
$function$;

-- 5. Update current user's duty status.
CREATE OR REPLACE FUNCTION public.set_my_duty_status(
    p_duty_status text
)
RETURNS text
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    v_role text;
    v_status text;
BEGIN
    IF p_duty_status IS NULL
       OR p_duty_status NOT IN ('on_duty', 'off_duty') THEN
        RAISE EXCEPTION 'Invalid duty status'
            USING ERRCODE = '22023';
    END IF;

    SELECT p.role INTO v_role
    FROM public.profiles p
    WHERE p.id = auth.uid()
      AND p.is_active IS TRUE
      AND p.approval_status = 'approved';

    IF v_role IS NULL OR v_role NOT IN (
        'team_lead', 'first_responder', 'field_responder'
    ) THEN
        RAISE EXCEPTION 'Approved responder access required'
            USING ERRCODE = '42501';
    END IF;

    -- Assigned personnel update their team membership.
    UPDATE public.team_memberships
    SET duty_status = p_duty_status,
        updated_at = now()
    WHERE profile_id = auth.uid()
    RETURNING duty_status INTO v_status;

    IF FOUND THEN
        RETURN v_status;
    END IF;

    -- Unassigned first responders use their responder record.
    IF v_role IN ('first_responder', 'field_responder') THEN
        UPDATE public.responder_members
        SET duty_status = p_duty_status,
            updated_at = now()
        WHERE id = auth.uid()
          AND is_active IS TRUE
        RETURNING duty_status INTO v_status;
    END IF;

    IF v_status IS NULL THEN
        RAISE EXCEPTION 'Active membership or responder record not found'
            USING ERRCODE = '42501';
    END IF;

    RETURN v_status;
END;
$function$;

-- 6. Get current user's team and station.
CREATE OR REPLACE FUNCTION public.get_my_team()
RETURNS TABLE(team_name text, station_name text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
    SELECT t.name, s.name
    FROM public.team_memberships tm
    JOIN public.profiles p ON p.id = tm.profile_id
    JOIN public.teams t ON t.id = tm.team_id
    JOIN public.stations s ON s.id = t.station_id
    WHERE tm.profile_id = auth.uid()
      AND p.is_active IS TRUE
      AND p.approval_status = 'approved';
$function$;

-- 7. Dispatcher team directory.
CREATE OR REPLACE FUNCTION public.get_dispatcher_team_directory()
RETURNS TABLE(
    member_id text,
    full_name text,
    team_name text,
    duty_status text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
    SELECT
        p.member_id,
        p.full_name,
        t.name,
        tm.duty_status
    FROM public.team_memberships tm
    JOIN public.profiles p ON p.id = tm.profile_id
    JOIN public.teams t ON t.id = tm.team_id
    WHERE auth.uid() IS NOT NULL
      AND EXISTS (
          SELECT 1
          FROM public.profiles d
          WHERE d.id = auth.uid()
            AND d.role = 'dispatcher'
            AND d.is_active IS TRUE
            AND d.approval_status = 'approved'
      )
    ORDER BY t.name, p.full_name;
$function$;

-- 8. Get available teams with at least one active,
-- approved, on-duty team member.
CREATE OR REPLACE FUNCTION public.get_available_duty_teams()
RETURNS TABLE(
    id uuid,
    name text,
    zone_name text,
    status text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
    SELECT t.id, t.name, t.zone_name, t.status
    FROM public.teams t
    WHERE t.status = 'available'
      AND auth.uid() IS NOT NULL
      AND EXISTS (
          SELECT 1
          FROM public.profiles p
          WHERE p.id = auth.uid()
            AND p.is_active IS TRUE
            AND p.approval_status = 'approved'
            AND p.role IN (
                'dispatcher',
                'team_lead',
                'first_responder',
                'field_responder'
            )
      )
      AND EXISTS (
          SELECT 1
          FROM public.team_memberships tm
          JOIN public.profiles p ON p.id = tm.profile_id
          WHERE tm.team_id = t.id
            AND tm.duty_status = 'on_duty'
            AND p.is_active IS TRUE
            AND p.approval_status = 'approved'
      );
$function$;

-- 9. Correct Beta team station assignments.
UPDATE public.teams
SET station_id = '55000000-0000-4000-8000-000000000002'
WHERE id IN (
    '77000000-0000-4000-8000-000000000002',
    '77000000-0000-4000-8000-000000000003'
);


-- 10. Assign approved personnel to their primary teams.
-- Initial duty status is Off Duty.
-- Existing duty status is preserved if the migration is reapplied.

INSERT INTO public.team_memberships (
    profile_id,
    team_id,
    duty_status
)
VALUES
    (
        '66000000-0000-4000-8000-000000000003'::uuid,
        '77000000-0000-4000-8000-000000000001'::uuid,
        'off_duty'
    ),
    (
        'c0000000-0000-4000-8000-000000000001'::uuid,
        '77000000-0000-4000-8000-000000000001'::uuid,
        'off_duty'
    ),
    (
        '66000000-0000-4000-8000-000000000004'::uuid,
        '77000000-0000-4000-8000-000000000003'::uuid,
        'off_duty'
    )
ON CONFLICT (profile_id)
DO UPDATE SET
    team_id = EXCLUDED.team_id,
    updated_at = now();


-- 11. Restrict RPC execution to authenticated users.
REVOKE ALL ON FUNCTION public.get_my_duty_status()
FROM PUBLIC, anon;

REVOKE ALL ON FUNCTION public.set_my_duty_status(text)
FROM PUBLIC, anon;

REVOKE ALL ON FUNCTION public.get_my_team()
FROM PUBLIC, anon;

REVOKE ALL ON FUNCTION public.get_dispatcher_team_directory()
FROM PUBLIC, anon;

REVOKE ALL ON FUNCTION public.get_available_duty_teams()
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.get_my_duty_status()
TO authenticated;

GRANT EXECUTE ON FUNCTION public.set_my_duty_status(text)
TO authenticated;

GRANT EXECUTE ON FUNCTION public.get_my_team()
TO authenticated;

GRANT EXECUTE ON FUNCTION public.get_dispatcher_team_directory()
TO authenticated;

GRANT EXECUTE ON FUNCTION public.get_available_duty_teams()
TO authenticated;
