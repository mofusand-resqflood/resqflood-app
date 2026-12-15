


SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;


CREATE SCHEMA IF NOT EXISTS "private";


ALTER SCHEMA "private" OWNER TO "postgres";


COMMENT ON SCHEMA "public" IS 'standard public schema';



CREATE EXTENSION IF NOT EXISTS "pg_stat_statements" WITH SCHEMA "extensions";






CREATE EXTENSION IF NOT EXISTS "pgcrypto" WITH SCHEMA "extensions";






CREATE EXTENSION IF NOT EXISTS "supabase_vault" WITH SCHEMA "vault";






CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA "extensions";






CREATE OR REPLACE FUNCTION "private"."active_admin"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
    SELECT
        private.active_responder()
        AND EXISTS (
            SELECT 1
            FROM public.responder_members AS rm
            WHERE rm.id = auth.uid()
              AND rm.role = 'admin'
              AND rm.is_active IS TRUE
              AND rm.deactivated_at IS NULL
        );
$$;


ALTER FUNCTION "private"."active_admin"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."active_responder"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.profiles AS p
        WHERE p.id = auth.uid()
          AND p.is_active IS TRUE
          AND p.approval_status = 'approved'
          AND p.role IN (
              'dispatcher',
              'team_lead',
              'first_responder',
              'field_responder'
          )
    );
$$;


ALTER FUNCTION "private"."active_responder"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."can_read_team_directory"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.profiles AS p
    WHERE p.id = auth.uid()
      AND p.is_active IS TRUE
      AND p.approval_status = 'approved'
      AND p.role IN (
        'first_responder',
        'field_responder',
        'team_lead',
        'dispatcher'
      )
  );
$$;


ALTER FUNCTION "private"."can_read_team_directory"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."can_use_personal_sos"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.profiles AS p
    WHERE p.id = auth.uid()
      AND (
        p.role = 'resident'
        OR (
          p.role = 'shelter_manager'
          AND p.is_active IS TRUE
        )
      )
  );
$$;


ALTER FUNCTION "private"."can_use_personal_sos"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."can_view_legacy_case"("p_assigned_team_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.profiles AS p
    WHERE p.id = auth.uid()
      AND p.is_active IS TRUE
      AND p.approval_status = 'approved'
      AND (
        p.role = 'dispatcher'
        OR (
          p.role = 'team_lead'
          AND EXISTS (
            SELECT 1
            FROM public.teams AS t
            WHERE t.id = p_assigned_team_id
              AND t.station_id = p.station_id
          )
        )
      )
  );
$$;


ALTER FUNCTION "private"."can_view_legacy_case"("p_assigned_team_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."can_view_team_location"("p_team_id" "text", "p_request_id" "uuid", "p_is_broadcasting" boolean, "p_is_on_duty" boolean) RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.profiles AS p
        WHERE p.id = (SELECT auth.uid())
          AND p.is_active IS TRUE
          AND (
              (
                  p.role IN (
                      'first_responder',
                      'field_responder',
                      'team_lead',
                      'dispatcher'
                  )
                  AND p.approval_status = 'approved'
                  AND p_is_broadcasting IS TRUE
                  AND p_is_on_duty IS TRUE
                  AND p_request_id IS NOT NULL
                  AND private.responder_can_access_request(p_request_id)
              )
              OR
              (
                  p.role = 'resident'
                  AND p_is_broadcasting IS TRUE
                  AND p_is_on_duty IS TRUE
                  AND p_request_id IS NOT NULL
                  AND EXISTS (
                      SELECT 1
                      FROM public.requests AS r
                      WHERE r.id = p_request_id
                        AND r.resident_id = p.id
                        AND r.assigned_team_id::text = p_team_id
                        AND r.status IN (
                            'assigned',
                            'on_the_way',
                            'on_scene',
                            'transporting'
                        )
                  )
              )
          )
    );
$$;


ALTER FUNCTION "private"."can_view_team_location"("p_team_id" "text", "p_request_id" "uuid", "p_is_broadcasting" boolean, "p_is_on_duty" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."case_visible"("p_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.requests q
    WHERE q.id = p_id
      AND private.responder_scope(q.station_id, q.zone)
  );
$$;


ALTER FUNCTION "private"."case_visible"("p_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."convoy_step_forward_only"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
      RETURN NEW;
    END IF;

    IF OLD.status IN ('arrived', 'skipped') THEN
      RAISE EXCEPTION
        'Step % is already done. Steps cannot go back.', OLD.step_order
        USING ERRCODE = 'check_violation';
    END IF;
  END IF;

  IF NEW.status IN ('arrived', 'skipped') AND EXISTS (
    SELECT 1
    FROM public.convoy_steps s
    WHERE s.convoy_id = NEW.convoy_id
      AND s.step_order < NEW.step_order
      AND s.status = 'pending'
  ) THEN
    RAISE EXCEPTION
      'Finish the earlier steps first. Steps cannot be skipped.'
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END
$$;


ALTER FUNCTION "private"."convoy_step_forward_only"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."immutable_columns"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    AS $$
DECLARE
  i integer;
  c text;
BEGIN
  IF TG_NARGS > 0 THEN
    FOR i IN 0..TG_NARGS - 1 LOOP
      c := TG_ARGV[i];
      IF (to_jsonb(NEW) ->> c) IS DISTINCT FROM (to_jsonb(OLD) ->> c) THEN
        RAISE EXCEPTION 'Cannot update immutable column: %', c;
      END IF;
    END LOOP;
  END IF;
  RETURN NEW;
END;
$$;


ALTER FUNCTION "private"."immutable_columns"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."is_approved_shelter_manager"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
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


ALTER FUNCTION "private"."is_approved_shelter_manager"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."is_resident"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = auth.uid() AND role = 'resident'
  );
$$;


ALTER FUNCTION "private"."is_resident"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."manager_scope"("p_org" "uuid", "p_shelter" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.shelter_managers AS m
    JOIN public.profiles AS p
      ON p.id = m.id
    JOIN public.organisations AS o
      ON o.id = m.organisation_id
    JOIN public.shelters AS s
      ON s.id = m.shelter_id
      AND s.organisation_id = o.id
    WHERE m.id = auth.uid()
      AND p.role = 'shelter_manager'
      AND p.is_active IS TRUE
      AND m.approval_status = 'approved'
      AND m.is_active
      AND o.is_active
      AND m.organisation_id = p_org
      AND m.shelter_id = p_shelter
  );
$$;


ALTER FUNCTION "private"."manager_scope"("p_org" "uuid", "p_shelter" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."operational_account"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  SELECT
    private.can_use_personal_sos()
    OR private.active_responder()
    OR private.is_approved_shelter_manager();
$$;


ALTER FUNCTION "private"."operational_account"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."own_request_access_allowed"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.profiles AS p
    WHERE p.id = auth.uid()
      AND (
        p.role <> 'shelter_manager'
        OR p.is_active IS TRUE
      )
  );
$$;


ALTER FUNCTION "private"."own_request_access_allowed"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."panic_alert_before_insert"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
DECLARE
  me record;
BEGIN
  SELECT * INTO me FROM private.panic_sender_profile();

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Only approved responder accounts can send a panic alert'
      USING ERRCODE = '42501';
  END IF;

  IF me.station_id IS NULL THEN
    RAISE EXCEPTION 'No station is set on your account. Ask the admin to set your station.'
      USING ERRCODE = 'P0001';
  END IF;

  NEW.created_by := auth.uid();
  NEW.station_id := me.station_id;
  NEW.member_name := coalesce(me.full_name, '');
  NEW.member_code := me.member_id;
  NEW.member_role := me.role;
  NEW.status := 'open';
  NEW.cancelled_at := NULL;
  NEW.created_at := now();
  NEW.updated_at := now();

  -- Do not trust a phone clock that is in the future.
  IF NEW.triggered_at IS NULL OR NEW.triggered_at > now() + interval '5 minutes' THEN
    NEW.triggered_at := now();
  END IF;

  RETURN NEW;
END
$$;


ALTER FUNCTION "private"."panic_alert_before_insert"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."panic_alert_before_update"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
BEGIN
  IF auth.uid() IS NOT NULL THEN
    -- A cancel sent twice (offline retry) is fine: keep the first one.
    IF OLD.status = 'cancelled' AND NEW.status = 'cancelled'
      AND OLD.created_by = auth.uid() THEN
      RETURN OLD;
    END IF;

    IF OLD.created_by IS DISTINCT FROM auth.uid()
      OR NEW.status <> 'cancelled'
      OR OLD.status NOT IN ('open', 'acknowledged')
      OR (to_jsonb(NEW) - ARRAY['status', 'cancelled_at', 'updated_at'])
         IS DISTINCT FROM
         (to_jsonb(OLD) - ARRAY['status', 'cancelled_at', 'updated_at']) THEN
      RAISE EXCEPTION 'You can only cancel your own active panic alert'
        USING ERRCODE = '42501';
    END IF;
    NEW.cancelled_at := now();
  END IF;

  NEW.updated_at := now();
  RETURN NEW;
END
$$;


ALTER FUNCTION "private"."panic_alert_before_update"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."panic_alert_recipient"("p_station" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  SELECT EXISTS (
      SELECT 1
      FROM private.panic_sender_profile() AS me
      WHERE me.station_id = p_station
    )
    AND NOT EXISTS (
      SELECT 1
      FROM public.team_locations AS tl
      WHERE tl.responder_id = auth.uid()
        AND tl.is_on_duty IS FALSE
    );
$$;


ALTER FUNCTION "private"."panic_alert_recipient"("p_station" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."panic_sender_profile"() RETURNS TABLE("station_id" "uuid", "full_name" "text", "member_id" "text", "role" "text")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  SELECT p.station_id, p.full_name, p.member_id, p.role
  FROM public.profiles AS p
  WHERE p.id = auth.uid()
    AND p.is_active IS TRUE
    AND p.approval_status = 'approved'
    AND p.role IN ('dispatcher', 'team_lead', 'first_responder', 'field_responder');
$$;


ALTER FUNCTION "private"."panic_sender_profile"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."responder_can_access_request"("p_request_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.requests r
        JOIN public.profiles p
          ON p.id = auth.uid()
        WHERE r.id = p_request_id
          AND p.is_active IS TRUE
          AND p.approval_status = 'approved'
          AND (
              -- Dispatchers can view all requests.
              p.role = 'dispatcher'

              -- Team leads can view requests at their station
              -- or requests assigned to a team they lead.
              OR (
                  p.role = 'team_lead'
                  AND (
                      p.station_id = r.station_id
                      OR EXISTS (
                          SELECT 1
                          FROM public.teams t
                          WHERE t.id = r.assigned_team_id
                            AND t.team_lead_id = p.id
                      )
                  )
              )

              -- Individual responders only see requests
              -- assigned directly to their profile.
              OR (
                  p.role IN ('first_responder', 'field_responder')
                  AND r.assigned_responder_id = p.id
              )
          )
    );
$$;


ALTER FUNCTION "private"."responder_can_access_request"("p_request_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."responder_can_update_request"("p_request_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.requests r
        JOIN public.profiles p ON p.id = auth.uid()
        WHERE r.id = p_request_id
          AND r.status IN (
              'assigned',
              'on_the_way',
              'on_scene',
              'transporting'
          )
          AND p.is_active IS TRUE
          AND p.approval_status = 'approved'
          AND (
              (
                  p.role = 'team_lead'
                  AND r.assigned_team_id IS NOT NULL
                  AND EXISTS (
                      SELECT 1
                      FROM public.teams t
                      WHERE t.id = r.assigned_team_id
                        AND t.team_lead_id = p.id
                  )
              )
              OR (
                  p.role IN ('first_responder', 'field_responder')
                  AND r.assigned_responder_id = p.id
              )
          )
    );
$$;


ALTER FUNCTION "private"."responder_can_update_request"("p_request_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."responder_photo_visible"("p_name" "text") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.requests AS r
    WHERE r.photo_path = p_name
      AND private.responder_can_access_request(r.id)
  );
$$;


ALTER FUNCTION "private"."responder_photo_visible"("p_name" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."responder_scope"("p_station_id" "uuid", "p_zone" "text") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = auth.uid() AND role = 'first_responder'
  );
$$;


ALTER FUNCTION "private"."responder_scope"("p_station_id" "uuid", "p_zone" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."set_updated_at"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
BEGIN
  NEW.updated_at := pg_catalog.now();
  RETURN NEW;
END;
$$;


ALTER FUNCTION "private"."set_updated_at"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."apply_shelter_manager"() RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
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


ALTER FUNCTION "public"."apply_shelter_manager"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."assign_request_team"("p_request_id" "uuid", "p_team_id" "uuid") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
DECLARE
    v_user_id uuid;
    v_profile public.profiles%ROWTYPE;
    v_request public.requests%ROWTYPE;
    v_team public.teams%ROWTYPE;
BEGIN
    v_user_id := auth.uid();

    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required';
    END IF;

    SELECT *
    INTO v_profile
    FROM public.profiles
    WHERE id = v_user_id;

    IF NOT FOUND
       OR v_profile.is_active IS NOT TRUE
       OR v_profile.approval_status IS DISTINCT FROM 'approved'
       OR v_profile.role NOT IN ('dispatcher', 'team_lead')
    THEN
        RAISE EXCEPTION 'You are not authorised to assign rescue teams';
    END IF;

    -- Lock request to prevent concurrent assignment.
    SELECT *
    INTO v_request
    FROM public.requests
    WHERE id = p_request_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Rescue request not found';
    END IF;

    IF v_request.assigned_team_id IS NOT NULL THEN
        RAISE EXCEPTION 'This request already has an assigned team';
    END IF;

    IF v_request.status NOT IN ('pending', 'acknowledged') THEN
        RAISE EXCEPTION 'This request cannot be assigned in its current status';
    END IF;

    -- Lock team to prevent concurrent deployment.
    SELECT *
    INTO v_team
    FROM public.teams
    WHERE id = p_team_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Rescue team not found';
    END IF;

    IF v_team.status IS DISTINCT FROM 'available' THEN
        RAISE EXCEPTION 'This team is not available';
    END IF;

    IF v_team.station_id IS NULL THEN
        RAISE EXCEPTION 'The selected team has no assigned station';
    END IF;

    -- Team leads may only use their own station.
    IF v_profile.role = 'team_lead' THEN

        IF v_profile.station_id IS NULL
           OR v_team.station_id <> v_profile.station_id
        THEN
            RAISE EXCEPTION 'You can only assign teams from your own station';
        END IF;

        IF v_request.station_id IS NOT NULL
           AND v_request.station_id <> v_profile.station_id
        THEN
            RAISE EXCEPTION 'This request belongs to another station';
        END IF;

    END IF;

    -- Both updates are part of the same transaction.
    UPDATE public.teams
    SET status = 'deployed'
    WHERE id = p_team_id;

        UPDATE public.requests
        SET
            assigned_team_id = p_team_id,
            station_id = COALESCE(station_id, v_team.station_id),
            status = 'assigned',
            updated_at = now()
        WHERE id = p_request_id;

        -- Record the assignment milestone for the resident timeline.
        INSERT INTO public.case_updates (
            request_id,
            author_id,
            status,
            note
        )
        VALUES (
            p_request_id,
            v_user_id,
            'assigned',
            'Rescue team assigned.'
        );

        RETURN p_request_id;
END;
$$;


ALTER FUNCTION "public"."assign_request_team"("p_request_id" "uuid", "p_team_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."available_teams_for_case"("p_requires_boat" boolean DEFAULT false) RETURNS TABLE("team_id" "uuid", "team_name" "text", "available_gear" integer)
    LANGUAGE "sql" STABLE
    AS $$
  select
    t.id as team_id,
    t.name as team_name,
    coalesce(sum(e.quantity) filter (
      where e.is_available = true
        and e.quantity > 0
        and (not p_requires_boat or e.category = 'boat')
    ), 0)::int as available_gear
  from public.teams t
  left join public.equipment e on e.team_id = t.id
  where t.status = 'available'
  group by t.id, t.name
  having coalesce(sum(e.quantity) filter (
    where e.is_available = true
      and e.quantity > 0
      and (not p_requires_boat or e.category = 'boat')
  ), 0) > 0
  order by available_gear desc;
$$;


ALTER FUNCTION "public"."available_teams_for_case"("p_requires_boat" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."complete_member_pin_login"("p_member_id" "uuid") RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog', 'public'
    AS $$
BEGIN
  UPDATE public.responder_members
  SET
    failed_pin_attempts = 0,
    pin_locked_until = NULL
  WHERE id = p_member_id
    AND is_active = true
    AND (
      pin_locked_until IS NULL
      OR pin_locked_until <= now()
    );

  RETURN FOUND;
END;
$$;


ALTER FUNCTION "public"."complete_member_pin_login"("p_member_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_available_duty_teams"() RETURNS TABLE("id" "uuid", "name" "text", "zone_name" "text", "status" "text")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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
        AND p.role IN ('dispatcher', 'team_lead', 'first_responder', 'field_responder')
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
$$;


ALTER FUNCTION "public"."get_available_duty_teams"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_dispatcher_team_directory"() RETURNS TABLE("member_id" "text", "full_name" "text", "team_name" "text", "duty_status" "text")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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
$$;


ALTER FUNCTION "public"."get_dispatcher_team_directory"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_my_duty_status"() RETURNS "text"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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
$$;


ALTER FUNCTION "public"."get_my_duty_status"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_my_team"() RETURNS TABLE("team_name" "text", "station_name" "text")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  SELECT t.name, s.name
  FROM public.team_memberships tm
  JOIN public.profiles p ON p.id = tm.profile_id
  JOIN public.teams t ON t.id = tm.team_id
  JOIN public.stations s ON s.id = t.station_id
  WHERE tm.profile_id = auth.uid()
    AND p.is_active IS TRUE
    AND p.approval_status = 'approved';
$$;


ALTER FUNCTION "public"."get_my_team"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."my_account_status"() RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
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
          THEN p.is_active IS TRUE
            AND COALESCE(m.is_active, true)

        ELSE p.is_active IS TRUE
      END,

    'approval_status',
      CASE
        WHEN p.role = 'shelter_manager' THEN
          CASE
            WHEN private.is_approved_shelter_manager()
              THEN 'approved'
            WHEN m.approval_status = 'rejected'
              THEN 'rejected'
            ELSE 'pending'
          END

        ELSE COALESCE(p.approval_status, 'pending')
      END,

    'organisation', m.organisation,
    'organisation_id', m.organisation_id,
    'shelter_id', m.shelter_id,
    'authorised_zones',
      COALESCE(m.authorised_zones, '{}'::text[]),
    'rejection_reason', m.rejection_reason,

    'personal_sos_allowed',
      private.can_use_personal_sos()
  )
  FROM public.profiles AS p
  LEFT JOIN public.shelter_managers AS m
    ON m.id = p.id
  WHERE p.id = auth.uid();
$$;


ALTER FUNCTION "public"."my_account_status"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."record_member_pin_failure"("p_member_id" "uuid") RETURNS TABLE("failed_attempts" integer, "locked_until" timestamp with time zone, "is_locked" boolean)
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog', 'public'
    AS $$
DECLARE
  v_failed integer;
  v_locked timestamptz;
BEGIN
  UPDATE public.responder_members AS rm
  SET
    failed_pin_attempts = CASE
      WHEN rm.pin_locked_until IS NOT NULL
           AND rm.pin_locked_until <= now()
        THEN 1
      ELSE LEAST(rm.failed_pin_attempts + 1, 5)
    END,
    pin_locked_until = CASE
      WHEN (
        CASE
          WHEN rm.pin_locked_until IS NOT NULL
               AND rm.pin_locked_until <= now()
            THEN 1
          ELSE LEAST(rm.failed_pin_attempts + 1, 5)
        END
      ) >= 5
        THEN now() + interval '15 minutes'
      ELSE NULL
    END
  WHERE rm.id = p_member_id
    AND rm.is_active = true
    AND (
      rm.pin_locked_until IS NULL
      OR rm.pin_locked_until <= now()
    )
  RETURNING rm.failed_pin_attempts, rm.pin_locked_until
  INTO v_failed, v_locked;

  IF FOUND THEN
    RETURN QUERY
    SELECT v_failed, v_locked, (v_locked IS NOT NULL AND v_locked > now());
    RETURN;
  END IF;

  -- If already locked, return the existing lock without extending it.
  RETURN QUERY
  SELECT
    rm.failed_pin_attempts,
    rm.pin_locked_until,
    (rm.pin_locked_until IS NOT NULL AND rm.pin_locked_until > now())
  FROM public.responder_members AS rm
  WHERE rm.id = p_member_id;
END;
$$;


ALTER FUNCTION "public"."record_member_pin_failure"("p_member_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."reset_member_pin_attempts"("p_member_id" "uuid") RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog', 'public'
    AS $$
BEGIN
  UPDATE public.responder_members
  SET
    failed_pin_attempts = 0,
    pin_locked_until = NULL
  WHERE id = p_member_id
    AND is_active = true;

  RETURN FOUND;
END;
$$;


ALTER FUNCTION "public"."reset_member_pin_attempts"("p_member_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."resident_close_request"("p_request_id" "uuid", "p_destination" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'private'
    AS $$
DECLARE
  v_resident_id uuid := auth.uid();
  v_new_status text;
  v_pass_token uuid;
  v_team_id uuid;
  v_updated_id uuid;
BEGIN
  IF v_resident_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF p_destination IS NULL
     OR p_destination NOT IN ('home', 'pps') THEN
    RAISE EXCEPTION 'Invalid destination';
  END IF;

  IF NOT private.is_resident() THEN
    RAISE EXCEPTION 'Resident access required';
  END IF;

  v_new_status := CASE
    WHEN p_destination = 'home' THEN 'cancelled'
    ELSE 'closed'
  END;

  -- Lock the request and remember its team before clearing it.
  SELECT assigned_team_id
  INTO v_team_id
  FROM public.requests
  WHERE id = p_request_id
    AND resident_id = v_resident_id
    AND status IN (
      'pending',
      'acknowledged',
      'assigned',
      'on_the_way',
      'on_scene',
      'transporting'
    )
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'Request not found, not owned by resident, or no longer active';
  END IF;

  UPDATE public.requests
  SET
    status = v_new_status,
    assigned_team_id = NULL,
    assigned_responder_id = NULL,
    updated_at = now()
  WHERE id = p_request_id
  RETURNING id INTO v_updated_id;

  -- Release the team so dispatch can assign it again,
  -- unless it is still working on another active request.
  IF v_team_id IS NOT NULL THEN
    UPDATE public.teams t
    SET status = 'available'
    WHERE t.id = v_team_id
      AND t.status = 'deployed'
      AND NOT EXISTS (
        SELECT 1
        FROM public.requests r
        WHERE r.assigned_team_id = v_team_id
          AND r.id <> p_request_id
          AND r.status IN (
            'assigned',
            'on_the_way',
            'on_scene',
            'transporting'
          )
      );
  END IF;

  IF p_destination = 'pps' THEN
    INSERT INTO public.resident_shelter_passes (
      request_id,
      resident_id
    )
    VALUES (
      v_updated_id,
      v_resident_id
    )
    RETURNING pass_token INTO v_pass_token;
  END IF;

  RETURN jsonb_build_object(
    'request_id', v_updated_id,
    'status', v_new_status,
    'pass_token', v_pass_token
  );
END;
$$;


ALTER FUNCTION "public"."resident_close_request"("p_request_id" "uuid", "p_destination" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."review_shelter_manager"("p_manager" "uuid", "p_action" "text", "p_organisation" "uuid" DEFAULT NULL::"uuid", "p_shelter" "uuid" DEFAULT NULL::"uuid", "p_reason" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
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


ALTER FUNCTION "public"."review_shelter_manager"("p_manager" "uuid", "p_action" "text", "p_organisation" "uuid", "p_shelter" "uuid", "p_reason" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."rls_auto_enable"() RETURNS "event_trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
DECLARE
  cmd record;
  tbl name;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        SELECT c.relname INTO tbl FROM pg_catalog.pg_class c WHERE c.oid = cmd.objid;
        EXECUTE format('alter table if exists %I.%I enable row level security', cmd.schema_name, tbl);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$$;


ALTER FUNCTION "public"."rls_auto_enable"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."set_my_duty_status"("p_duty_status" "text") RETURNS "text"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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

    UPDATE public.team_memberships
    SET duty_status = p_duty_status,
        updated_at = now()
    WHERE profile_id = auth.uid()
    RETURNING duty_status INTO v_status;

    IF FOUND THEN
        RETURN v_status;
    END IF;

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
$$;


ALTER FUNCTION "public"."set_my_duty_status"("p_duty_status" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."submit_resident_sos"("p_id" "uuid", "p_expected_resident_id" "uuid", "p_payload" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
DECLARE
  actor uuid := auth.uid();
  previous public.sos_submission_receipts;
  request_owner uuid;
  photo text;
  latitude_value double precision;
  longitude_value double precision;
  people integer;
  victim_values text[];
BEGIN
  IF actor IS NULL THEN
    RAISE EXCEPTION 'Sign in first'
      USING errcode = '42501';
  END IF;

  IF p_expected_resident_id IS NULL
     OR p_expected_resident_id <> actor THEN
    RAISE EXCEPTION 'Original resident account required'
      USING errcode = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.profiles p
    WHERE p.id = actor
      AND (
        p.role = 'resident'
        OR (
          p.role = 'shelter_manager'
          AND p.is_active IS TRUE
        )
      )
  ) THEN
    RAISE EXCEPTION 'Resident profile required'
      USING errcode = '42501';
  END IF;

  IF p_id IS NULL
     OR p_payload IS NULL
     OR jsonb_typeof(p_payload) <> 'object' THEN
    RAISE EXCEPTION 'Invalid submission'
      USING errcode = '22023';
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended(p_id::text, 0)
  );

  SELECT *
  INTO previous
  FROM public.sos_submission_receipts
  WHERE id = p_id;

  IF FOUND THEN
    IF previous.resident_id <> actor THEN
      RAISE EXCEPTION 'Not authorized'
        USING errcode = '42501';
    END IF;

    IF previous.payload <> p_payload THEN
      RAISE EXCEPTION 'Case ID reused with different contents'
        USING errcode = '22023';
    END IF;
  END IF;

  IF length(trim(coalesce(p_payload->>'help_type', '')))
       NOT BETWEEN 1 AND 160
     OR length(coalesce(p_payload->>'description', '')) > 12000 THEN
    RAISE EXCEPTION 'Invalid request text'
      USING errcode = '22023';
  END IF;

  people := (p_payload->>'people_count')::integer;

  IF people IS NULL OR people NOT BETWEEN 1 AND 10000 THEN
    RAISE EXCEPTION 'Invalid people count'
      USING errcode = '22023';
  END IF;

  latitude_value := (p_payload->>'latitude')::double precision;
  longitude_value := (p_payload->>'longitude')::double precision;

  IF (latitude_value IS NULL) <> (longitude_value IS NULL) THEN
    RAISE EXCEPTION 'GPS coordinates must be supplied together'
      USING errcode = '22023';
  END IF;

  IF latitude_value IS NOT NULL AND (
    NOT (latitude_value BETWEEN -90 AND 90)
    OR NOT (longitude_value BETWEEN -180 AND 180)
  ) THEN
    RAISE EXCEPTION 'Invalid GPS coordinates'
      USING errcode = '22023';
  END IF;

  photo := nullif(p_payload->>'photo_path', '');

  IF photo IS NOT NULL THEN
    IF photo <> actor::text || '/' || p_id::text || '/photo.jpg' THEN
      RAISE EXCEPTION 'Invalid photo path'
        USING errcode = '22023';
    END IF;

    IF NOT EXISTS (
      SELECT 1
      FROM storage.objects o
      WHERE o.bucket_id = 'incident-photos'
        AND o.name = photo
        AND o.metadata->>'mimetype' = 'image/jpeg'
        AND (o.metadata->>'size')::bigint
              BETWEEN 1 AND 5242880
    ) THEN
      RAISE EXCEPTION 'Photo upload is missing or invalid'
        USING errcode = '22023';
    END IF;
  END IF;

  -- RQF-309: keep only the five known victim categories.
  SELECT coalesce(array_agg(DISTINCT v ORDER BY v), ARRAY[]::text[])
  INTO victim_values
  FROM jsonb_array_elements_text(
    CASE
      WHEN jsonb_typeof(p_payload->'victim_categories') = 'array'
        THEN p_payload->'victim_categories'
      ELSE '[]'::jsonb
    END
  ) AS t(v)
  WHERE v IN ('elderly', 'child', 'disabled', 'pregnant', 'pets');

  -- A receipt without its request requires review.
  IF previous.id IS NOT NULL THEN
    SELECT resident_id
    INTO request_owner
    FROM public.requests
    WHERE id = p_id
    FOR KEY SHARE;

    IF NOT FOUND THEN
      RAISE EXCEPTION
        'SOS receipt exists but request is missing; review required'
        USING errcode = '55000';
    END IF;

    IF request_owner IS DISTINCT FROM actor THEN
      RAISE EXCEPTION 'Request belongs to another resident'
        USING errcode = '42501';
    END IF;

    RETURN jsonb_build_object(
      'result', 'already_applied',
      'id', p_id
    );
  END IF;

  INSERT INTO public.requests (
    id,
    resident_id,
    status,
    help_type,
    description,
    people_count,
    victim_categories,
    latitude,
    longitude,
    photo_path,
    created_at,
    updated_at
  )
  VALUES (
    p_id,
    actor,
    'pending',
    trim(p_payload->>'help_type'),
    coalesce(p_payload->>'description', ''),
    people,
    victim_values,
    latitude_value,
    longitude_value,
    photo,
    now(),
    now()
  )
  ON CONFLICT (id) DO NOTHING;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SOS request exists without a matching receipt; review required'
      USING errcode = '55000';
  END IF;

  SELECT resident_id
  INTO request_owner
  FROM public.requests
  WHERE id = p_id;

  IF request_owner IS DISTINCT FROM actor THEN
    RAISE EXCEPTION 'Request belongs to another resident'
      USING errcode = '42501';
  END IF;

  INSERT INTO public.sos_submission_receipts (
    id,
    resident_id,
    payload
  )
  VALUES (
    p_id,
    actor,
    p_payload
  );

  RETURN jsonb_build_object(
    'result', 'applied',
    'id', p_id
  );
END;
$$;


ALTER FUNCTION "public"."submit_resident_sos"("p_id" "uuid", "p_expected_resident_id" "uuid", "p_payload" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."update_responder_request_status"("p_request_id" "uuid", "p_status" "text", "p_note" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
DECLARE
    v_request public.requests%ROWTYPE;
    v_note text;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required';
    END IF;

    IF p_status IS NULL OR p_status NOT IN (
        'on_the_way',
        'on_scene',
        'transporting',
        'rescued'
    ) THEN
        RAISE EXCEPTION 'Invalid mission status';
    END IF;

    IF NOT private.responder_can_update_request(p_request_id) THEN
        RAISE EXCEPTION 'You are not authorised to update this mission';
    END IF;

    SELECT *
    INTO v_request
    FROM public.requests
    WHERE id = p_request_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Rescue request not found';
    END IF;

    -- Enforce mission progress in sequence.
    IF NOT (
        (v_request.status = 'assigned' AND p_status = 'on_the_way')
        OR
        (v_request.status = 'on_the_way' AND p_status = 'on_scene')
        OR
        (v_request.status = 'on_scene' AND p_status = 'transporting')
        OR
        (v_request.status = 'transporting' AND p_status = 'rescued')
    ) THEN
        RAISE EXCEPTION 'Invalid mission progress transition: % to %',
            v_request.status, p_status;
    END IF;

    v_note := COALESCE(
        NULLIF(btrim(p_note), ''),
        CASE p_status
            WHEN 'on_the_way'
                THEN 'Rescue team is on the way.'
            WHEN 'on_scene'
                THEN 'Rescue team has arrived at the location.'
            WHEN 'transporting'
                THEN 'Resident is being transported.'
            WHEN 'rescued'
                THEN 'Rescue operation completed.'
        END
    );

    IF length(v_note) > 4000 THEN
        RAISE EXCEPTION 'Mission update note cannot exceed 4000 characters';
    END IF;

    UPDATE public.requests
    SET
        status = p_status,
        updated_at = now()
    WHERE id = p_request_id;

    INSERT INTO public.case_updates (
        request_id,
        author_id,
        status,
        note
    )
    VALUES (
        p_request_id,
        auth.uid(),
        p_status,
        v_note
    );
END;
$$;


ALTER FUNCTION "public"."update_responder_request_status"("p_request_id" "uuid", "p_status" "text", "p_note" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."verify_blocked_road"("p_road_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if not private.active_responder() then
    raise exception 'Only approved responders can verify a road.'
      using errcode = '42501';
  end if;
 
  if not exists (select 1 from public.blocked_roads where id = p_road_id) then
    raise exception 'Road report not found.' using errcode = 'P0002';
  end if;
 
  update public.blocked_roads
     set status = 'verified',
         verified_by = auth.uid(),
         verified_at = now()
   where id = p_road_id
     and status <> 'verified';
end;
$$;


ALTER FUNCTION "public"."verify_blocked_road"("p_road_id" "uuid") OWNER TO "postgres";

SET default_tablespace = '';

SET default_table_access_method = "heap";


CREATE TABLE IF NOT EXISTS "private"."legacy_manager_approvals" (
    "id" "uuid",
    "approval_status" "text",
    "organisation" "text",
    "authorised_zones" "text"[],
    "rejection_reason" "text",
    "reviewed_by" "uuid",
    "reviewed_at" timestamp with time zone,
    "created_at" timestamp with time zone,
    "updated_at" timestamp with time zone,
    "organisation_id" "uuid",
    "shelter_id" "uuid",
    "is_active" boolean
);


ALTER TABLE "private"."legacy_manager_approvals" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."aid_pledges" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organisation_id" "uuid" NOT NULL,
    "shelter_id" "uuid" NOT NULL,
    "item_name" "text" NOT NULL,
    "quantity" numeric(14,3) NOT NULL,
    "unit" "text" DEFAULT 'unit'::"text" NOT NULL,
    "status" "text" DEFAULT 'pledged'::"text" NOT NULL,
    "created_by" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "aid_pledges_quantity_check" CHECK (("quantity" > (0)::numeric)),
    CONSTRAINT "aid_pledges_status_check" CHECK (("status" = ANY (ARRAY['pledged'::"text", 'in_transit'::"text", 'delivered'::"text", 'cancelled'::"text"])))
);


ALTER TABLE "public"."aid_pledges" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."announcements" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "title" "text" NOT NULL,
    "body" "text" NOT NULL,
    "created_by" "uuid",
    "is_published" boolean DEFAULT false NOT NULL,
    "published_at" timestamp with time zone,
    "expires_at" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "announcements_check" CHECK ((("expires_at" IS NULL) OR ("published_at" IS NULL) OR ("expires_at" > "published_at")))
);


ALTER TABLE "public"."announcements" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."checkins" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organisation_id" "uuid" NOT NULL,
    "shelter_id" "uuid" NOT NULL,
    "household_id" "uuid" NOT NULL,
    "checked_in_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "checked_out_at" timestamp with time zone,
    "created_by" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "checkins_check" CHECK ((("checked_out_at" IS NULL) OR ("checked_out_at" >= "checked_in_at")))
);


ALTER TABLE "public"."checkins" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."households" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organisation_id" "uuid" NOT NULL,
    "shelter_id" "uuid" NOT NULL,
    "anonymous_code" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "people_count" integer NOT NULL,
    "food_needed" integer DEFAULT 0 NOT NULL,
    "water_needed" integer DEFAULT 0 NOT NULL,
    "medical_needed" integer DEFAULT 0 NOT NULL,
    "created_by" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "households_check" CHECK ((("food_needed" <= "people_count") AND ("water_needed" <= "people_count") AND ("medical_needed" <= "people_count"))),
    CONSTRAINT "households_food_needed_check" CHECK (("food_needed" >= 0)),
    CONSTRAINT "households_medical_needed_check" CHECK (("medical_needed" >= 0)),
    CONSTRAINT "households_people_count_check" CHECK ((("people_count" >= 1) AND ("people_count" <= 10000))),
    CONSTRAINT "households_water_needed_check" CHECK (("water_needed" >= 0))
);


ALTER TABLE "public"."households" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."shelters" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "name" "text" NOT NULL,
    "address" "text" DEFAULT ''::"text" NOT NULL,
    "latitude" double precision NOT NULL,
    "longitude" double precision NOT NULL,
    "capacity" integer DEFAULT 0 NOT NULL,
    "current_occupancy" integer DEFAULT 0 NOT NULL,
    "status" "text" DEFAULT 'open'::"text" NOT NULL,
    "redirect_to" "uuid",
    "contact_phone" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "org_id" "uuid",
    "organisation_id" "uuid",
    "zone" "text",
    "occupied" integer GENERATED ALWAYS AS ("current_occupancy") STORED,
    CONSTRAINT "shelters_capacity_check" CHECK (("capacity" >= 0)),
    CONSTRAINT "shelters_current_occupancy_check" CHECK (("current_occupancy" >= 0)),
    CONSTRAINT "shelters_latitude_check" CHECK ((("latitude" >= ('-90'::integer)::double precision) AND ("latitude" <= (90)::double precision))),
    CONSTRAINT "shelters_longitude_check" CHECK ((("longitude" >= ('-180'::integer)::double precision) AND ("longitude" <= (180)::double precision))),
    CONSTRAINT "shelters_no_self_redirect" CHECK (("redirect_to" IS DISTINCT FROM "id")),
    CONSTRAINT "shelters_status_check" CHECK (("status" = ANY (ARRAY['open'::"text", 'nearly_full'::"text", 'full'::"text", 'closed'::"text"])))
);


ALTER TABLE "public"."shelters" OWNER TO "postgres";


CREATE OR REPLACE VIEW "public"."area_needs" WITH ("security_invoker"='true', "security_barrier"='true') AS
 SELECT "s"."organisation_id",
    "s"."id" AS "shelter_id",
    "s"."zone",
    "count"("h"."id") AS "household_count",
    COALESCE("sum"("h"."people_count"), (0)::bigint) AS "people_count",
    COALESCE("sum"("h"."food_needed"), (0)::bigint) AS "food_needed",
    COALESCE("sum"("h"."water_needed"), (0)::bigint) AS "water_needed",
    COALESCE("sum"("h"."medical_needed"), (0)::bigint) AS "medical_needed"
   FROM (("public"."shelters" "s"
     LEFT JOIN "public"."checkins" "c" ON ((("c"."shelter_id" = "s"."id") AND ("c"."organisation_id" = "s"."organisation_id") AND ("c"."checked_out_at" IS NULL))))
     LEFT JOIN "public"."households" "h" ON ((("h"."id" = "c"."household_id") AND ("h"."organisation_id" = "c"."organisation_id") AND ("h"."shelter_id" = "c"."shelter_id"))))
  WHERE "private"."manager_scope"("s"."organisation_id", "s"."id")
  GROUP BY "s"."organisation_id", "s"."id", "s"."zone";


ALTER VIEW "public"."area_needs" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."arrival_logs" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organisation_id" "uuid" NOT NULL,
    "shelter_id" "uuid" NOT NULL,
    "household_id" "uuid",
    "convoy_id" "uuid",
    "people_count" integer NOT NULL,
    "source" "text" NOT NULL,
    "arrived_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "created_by" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "arrival_logs_people_count_check" CHECK (("people_count" > 0)),
    CONSTRAINT "arrival_logs_source_check" CHECK (("source" = ANY (ARRAY['walk_in'::"text", 'responder'::"text", 'convoy'::"text"])))
);


ALTER TABLE "public"."arrival_logs" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."blocked_roads" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "reporter_id" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "road_name" "text" NOT NULL,
    "note" "text" DEFAULT ''::"text" NOT NULL,
    "latitude" double precision NOT NULL,
    "longitude" double precision NOT NULL,
    "photo_path" "text",
    "status" "text" DEFAULT 'pending'::"text" NOT NULL,
    "verified_by" "uuid",
    "verified_at" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "photo_url" "text",
    "water_level" "text",
    "obstacle" "text",
    CONSTRAINT "blocked_roads_latitude_check" CHECK ((("latitude" >= ('-90'::integer)::double precision) AND ("latitude" <= (90)::double precision))),
    CONSTRAINT "blocked_roads_longitude_check" CHECK ((("longitude" >= ('-180'::integer)::double precision) AND ("longitude" <= (180)::double precision))),
    CONSTRAINT "blocked_roads_status_check" CHECK (("status" = ANY (ARRAY['pending'::"text", 'verified'::"text", 'rejected'::"text"])))
);


ALTER TABLE "public"."blocked_roads" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."case_updates" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "request_id" "uuid" NOT NULL,
    "author_id" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "status" "text",
    "note" "text" DEFAULT ''::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "case_updates_note_check" CHECK (("length"("note") <= 4000)),
    CONSTRAINT "case_updates_status_check" CHECK (("status" = ANY (ARRAY['pending'::"text", 'acknowledged'::"text", 'assigned'::"text", 'on_the_way'::"text", 'on_scene'::"text", 'transporting'::"text", 'rescued'::"text", 'closed'::"text", 'cancelled'::"text"])))
);


ALTER TABLE "public"."case_updates" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cases" (
    "id" "uuid" NOT NULL,
    "case_ref" "text" NOT NULL,
    "title" "text" NOT NULL,
    "priority" "text" NOT NULL,
    "status" "text" DEFAULT 'pending'::"text",
    "latitude" double precision,
    "longitude" double precision,
    "assigned_team_id" "uuid",
    "is_duplicate" boolean DEFAULT false,
    "is_offline_sync" boolean DEFAULT false,
    "created_at" timestamp with time zone DEFAULT "now"()
);


ALTER TABLE "public"."cases" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."chat_channels" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organisation_id" "uuid" NOT NULL,
    "shelter_id" "uuid" NOT NULL,
    "name" "text" NOT NULL,
    "created_by" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."chat_channels" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."chat_messages" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organisation_id" "uuid" NOT NULL,
    "shelter_id" "uuid" NOT NULL,
    "channel_id" "uuid" NOT NULL,
    "body" "text" NOT NULL,
    "created_by" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "chat_messages_body_check" CHECK ((("length"("btrim"("body")) >= 1) AND ("length"("btrim"("body")) <= 4000)))
);


ALTER TABLE "public"."chat_messages" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."convoy_steps" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organisation_id" "uuid" NOT NULL,
    "shelter_id" "uuid" NOT NULL,
    "convoy_id" "uuid" NOT NULL,
    "step_order" integer NOT NULL,
    "label" "text" NOT NULL,
    "latitude" double precision,
    "longitude" double precision,
    "status" "text" DEFAULT 'pending'::"text" NOT NULL,
    "created_by" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "convoy_steps_check" CHECK ((("latitude" IS NULL) = ("longitude" IS NULL))),
    CONSTRAINT "convoy_steps_latitude_check" CHECK ((("latitude" >= ('-90'::integer)::double precision) AND ("latitude" <= (90)::double precision))),
    CONSTRAINT "convoy_steps_longitude_check" CHECK ((("longitude" >= ('-180'::integer)::double precision) AND ("longitude" <= (180)::double precision))),
    CONSTRAINT "convoy_steps_status_check" CHECK (("status" = ANY (ARRAY['pending'::"text", 'arrived'::"text", 'skipped'::"text"]))),
    CONSTRAINT "convoy_steps_step_order_check" CHECK (("step_order" > 0))
);


ALTER TABLE "public"."convoy_steps" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."convoys" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organisation_id" "uuid" NOT NULL,
    "shelter_id" "uuid" NOT NULL,
    "code" "text" NOT NULL,
    "vehicle_count" integer DEFAULT 1 NOT NULL,
    "status" "text" DEFAULT 'planned'::"text" NOT NULL,
    "departure_at" timestamp with time zone,
    "arrival_at" timestamp with time zone,
    "created_by" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "driver_names" "text"[] DEFAULT '{}'::"text"[] NOT NULL,
    CONSTRAINT "convoys_check" CHECK ((("arrival_at" IS NULL) OR ("departure_at" IS NULL) OR ("arrival_at" >= "departure_at"))),
    CONSTRAINT "convoys_status_check" CHECK (("status" = ANY (ARRAY['planned'::"text", 'en_route'::"text", 'arrived'::"text", 'cancelled'::"text"]))),
    CONSTRAINT "convoys_vehicle_count_check" CHECK (("vehicle_count" > 0))
);


ALTER TABLE "public"."convoys" OWNER TO "postgres";


COMMENT ON COLUMN "public"."convoys"."driver_names" IS 'Display names of volunteer drivers on this convoy (no phone numbers).';



CREATE TABLE IF NOT EXISTS "public"."deliveries" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organisation_id" "uuid" NOT NULL,
    "shelter_id" "uuid" NOT NULL,
    "convoy_id" "uuid",
    "aid_pledge_id" "uuid",
    "stock_item_id" "uuid",
    "quantity" numeric(14,3) NOT NULL,
    "status" "text" DEFAULT 'planned'::"text" NOT NULL,
    "received_at" timestamp with time zone,
    "created_by" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "deliveries_quantity_check" CHECK (("quantity" > (0)::numeric)),
    CONSTRAINT "deliveries_status_check" CHECK (("status" = ANY (ARRAY['planned'::"text", 'dispatched'::"text", 'received'::"text", 'cancelled'::"text"])))
);


ALTER TABLE "public"."deliveries" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."emergency_contacts" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "resident_id" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "name" "text" NOT NULL,
    "phone" "text" NOT NULL,
    "relationship" "text" DEFAULT ''::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "emergency_contacts_name_check" CHECK ((("char_length"("btrim"("name")) >= 1) AND ("char_length"("btrim"("name")) <= 80))),
    CONSTRAINT "emergency_contacts_phone_check" CHECK (("phone" ~ '^\+?[0-9]{7,15}$'::"text")),
    CONSTRAINT "emergency_contacts_relationship_check" CHECK (("char_length"("relationship") <= 40))
);


ALTER TABLE "public"."emergency_contacts" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."equipment" (
    "id" "uuid" NOT NULL,
    "name" "text" NOT NULL,
    "team_id" "uuid",
    "status" "text" DEFAULT 'operational'::"text",
    "quantity" integer DEFAULT 1,
    "created_at" timestamp with time zone DEFAULT "now"(),
    "category" "text" DEFAULT 'general'::"text",
    "is_available" boolean DEFAULT true,
    "updated_at" timestamp with time zone DEFAULT "now"()
);


ALTER TABLE "public"."equipment" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."organisations" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "code" "text" NOT NULL,
    "name" "text" NOT NULL,
    "is_active" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "organisations_code_check" CHECK (("length"("btrim"("code")) > 0)),
    CONSTRAINT "organisations_name_check" CHECK (("length"("btrim"("name")) > 0))
);


ALTER TABLE "public"."organisations" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."panic_alerts" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "client_id" "text" NOT NULL,
    "station_id" "uuid" NOT NULL,
    "created_by" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "member_name" "text" DEFAULT ''::"text" NOT NULL,
    "member_code" "text",
    "member_role" "text",
    "latitude" double precision,
    "longitude" double precision,
    "accuracy_m" double precision,
    "location_is_last_known" boolean DEFAULT false NOT NULL,
    "status" "text" DEFAULT 'open'::"text" NOT NULL,
    "triggered_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "cancelled_at" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "panic_alerts_accuracy_m_check" CHECK ((("accuracy_m" IS NULL) OR ("accuracy_m" >= (0)::double precision))),
    CONSTRAINT "panic_alerts_client_id_check" CHECK ((("length"("client_id") >= 8) AND ("length"("client_id") <= 64))),
    CONSTRAINT "panic_alerts_lat_lng_pair" CHECK ((("latitude" IS NULL) = ("longitude" IS NULL))),
    CONSTRAINT "panic_alerts_latitude_check" CHECK ((("latitude" >= ('-90'::integer)::double precision) AND ("latitude" <= (90)::double precision))),
    CONSTRAINT "panic_alerts_longitude_check" CHECK ((("longitude" >= ('-180'::integer)::double precision) AND ("longitude" <= (180)::double precision))),
    CONSTRAINT "panic_alerts_status_check" CHECK (("status" = ANY (ARRAY['open'::"text", 'acknowledged'::"text", 'resolved'::"text", 'cancelled'::"text"])))
);


ALTER TABLE "public"."panic_alerts" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."profiles" (
    "id" "uuid" NOT NULL,
    "role" "text" DEFAULT 'resident'::"text" NOT NULL,
    "full_name" "text" DEFAULT ''::"text" NOT NULL,
    "phone" "text",
    "address" "text" DEFAULT ''::"text" NOT NULL,
    "language_code" "text" DEFAULT 'en'::"text" NOT NULL,
    "adults" integer DEFAULT 0 NOT NULL,
    "elderly" integer DEFAULT 0 NOT NULL,
    "children" integer DEFAULT 0 NOT NULL,
    "disabled" integer DEFAULT 0 NOT NULL,
    "medical_notes" "text" DEFAULT ''::"text" NOT NULL,
    "mobility_notes" "text" DEFAULT ''::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "station_id" "uuid",
    "member_id" "text",
    "pin" "text",
    "approval_status" "text" DEFAULT 'pending'::"text",
    "organisation_id" "uuid",
    "shelter_id" "uuid",
    "is_active" boolean DEFAULT true,
    CONSTRAINT "profiles_adults_check" CHECK (("adults" >= 0)),
    CONSTRAINT "profiles_children_check" CHECK (("children" >= 0)),
    CONSTRAINT "profiles_disabled_check" CHECK (("disabled" >= 0)),
    CONSTRAINT "profiles_elderly_check" CHECK (("elderly" >= 0)),
    CONSTRAINT "profiles_language_code_check" CHECK (("language_code" = ANY (ARRAY['en'::"text", 'ms'::"text"]))),
    CONSTRAINT "profiles_role_check" CHECK (("role" = ANY (ARRAY['resident'::"text", 'first_responder'::"text", 'shelter_manager'::"text", 'dispatcher'::"text", 'team_lead'::"text", 'field_responder'::"text"])))
);


ALTER TABLE "public"."profiles" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."requests" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "photo_path" "text",
    "station_id" "uuid",
    "zone" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "resident_id" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "status" "text" DEFAULT 'pending'::"text" NOT NULL,
    "description" "text" DEFAULT ''::"text" NOT NULL,
    "voice_transcript" "text",
    "help_type" "text",
    "victim_categories" "text"[] DEFAULT ARRAY[]::"text"[] NOT NULL,
    "people_count" integer DEFAULT 1 NOT NULL,
    "latitude" double precision,
    "longitude" double precision,
    "location_accuracy_m" double precision,
    "water_depth_category" "text",
    "water_depth_min_m" numeric(7,3),
    "water_depth_max_m" numeric(7,3),
    "priority" "text",
    "assigned_responder_id" "uuid",
    "last_known_eta_minutes" integer,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "assigned_team_id" "uuid",
    "source" "text" DEFAULT 'app'::"text" NOT NULL,
    CONSTRAINT "requests_eta_check" CHECK ((("last_known_eta_minutes" IS NULL) OR ("last_known_eta_minutes" >= 0))),
    CONSTRAINT "requests_latitude_check" CHECK ((("latitude" IS NULL) OR (("latitude" >= ('-90'::integer)::double precision) AND ("latitude" <= (90)::double precision)))),
    CONSTRAINT "requests_location_accuracy_m_check" CHECK ((("location_accuracy_m" IS NULL) OR ("location_accuracy_m" >= (0)::double precision))),
    CONSTRAINT "requests_longitude_check" CHECK ((("longitude" IS NULL) OR (("longitude" >= ('-180'::integer)::double precision) AND ("longitude" <= (180)::double precision)))),
    CONSTRAINT "requests_people_count_check" CHECK (("people_count" > 0)),
    CONSTRAINT "requests_priority_check" CHECK ((("priority" IS NULL) OR ("priority" = ANY (ARRAY['critical'::"text", 'high'::"text", 'normal'::"text"])))),
    CONSTRAINT "requests_source_check" CHECK (("source" = ANY (ARRAY['app'::"text", 'sms'::"text", 'offline_sync'::"text"]))),
    CONSTRAINT "requests_status_check" CHECK (("status" = ANY (ARRAY['pending'::"text", 'acknowledged'::"text", 'assigned'::"text", 'on_the_way'::"text", 'on_scene'::"text", 'transporting'::"text", 'rescued'::"text", 'closed'::"text", 'cancelled'::"text"]))),
    CONSTRAINT "requests_water_depth_range_check" CHECK ((("water_depth_min_m" IS NULL) OR ("water_depth_max_m" IS NULL) OR ("water_depth_min_m" <= "water_depth_max_m")))
);


ALTER TABLE "public"."requests" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."resident_shelter_passes" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "request_id" "uuid" NOT NULL,
    "resident_id" "uuid" NOT NULL,
    "pass_token" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "revoked_at" timestamp with time zone
);


ALTER TABLE "public"."resident_shelter_passes" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."responder_members" (
    "id" "uuid" NOT NULL,
    "station_id" "text" NOT NULL,
    "member_id" "text" NOT NULL,
    "role" "text" DEFAULT 'first_responder'::"text" NOT NULL,
    "pin_salt" "text" NOT NULL,
    "pin_hash" "text" NOT NULL,
    "is_active" boolean DEFAULT true NOT NULL,
    "deactivated_at" timestamp with time zone,
    "created_by" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "failed_pin_attempts" integer DEFAULT 0 NOT NULL,
    "pin_locked_until" timestamp with time zone,
    "duty_status" "text" DEFAULT 'off_duty'::"text" NOT NULL,
    CONSTRAINT "responder_members_duty_status_check" CHECK (("duty_status" = ANY (ARRAY['on_duty'::"text", 'off_duty'::"text"]))),
    CONSTRAINT "responder_members_failed_pin_attempts_check" CHECK ((("failed_pin_attempts" >= 0) AND ("failed_pin_attempts" <= 5))),
    CONSTRAINT "responder_members_member_id_check" CHECK (("char_length"(TRIM(BOTH FROM "member_id")) > 0)),
    CONSTRAINT "responder_members_role_check" CHECK (("role" = ANY (ARRAY['first_responder'::"text", 'admin'::"text"]))),
    CONSTRAINT "responder_members_station_id_check" CHECK (("char_length"(TRIM(BOTH FROM "station_id")) > 0))
);


ALTER TABLE "public"."responder_members" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."restock_orders" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organisation_id" "uuid" NOT NULL,
    "shelter_id" "uuid" NOT NULL,
    "stock_item_id" "uuid" NOT NULL,
    "quantity" numeric(14,3) NOT NULL,
    "status" "text" DEFAULT 'requested'::"text" NOT NULL,
    "created_by" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "restock_orders_quantity_check" CHECK (("quantity" > (0)::numeric)),
    CONSTRAINT "restock_orders_status_check" CHECK (("status" = ANY (ARRAY['requested'::"text", 'ordered'::"text", 'received'::"text", 'cancelled'::"text"])))
);


ALTER TABLE "public"."restock_orders" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."shelter_managers" (
    "id" "uuid" NOT NULL,
    "approval_status" "text" DEFAULT 'pending'::"text" NOT NULL,
    "organisation" "text" DEFAULT ''::"text" NOT NULL,
    "authorised_zones" "text"[] DEFAULT ARRAY[]::"text"[] NOT NULL,
    "rejection_reason" "text",
    "reviewed_by" "uuid",
    "reviewed_at" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "organisation_id" "uuid",
    "shelter_id" "uuid",
    "is_active" boolean DEFAULT true NOT NULL,
    CONSTRAINT "approved_manager_has_scope" CHECK ((("approval_status" <> 'approved'::"text") OR (("organisation_id" IS NOT NULL) AND ("shelter_id" IS NOT NULL)))),
    CONSTRAINT "shelter_managers_approval_status_check" CHECK (("approval_status" = ANY (ARRAY['pending'::"text", 'approved'::"text", 'rejected'::"text"])))
);


ALTER TABLE "public"."shelter_managers" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."sos_submission_receipts" (
    "id" "uuid" NOT NULL,
    "resident_id" "uuid" NOT NULL,
    "payload" "jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."sos_submission_receipts" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."stations" (
    "id" "uuid" NOT NULL,
    "name" "text" NOT NULL,
    "latitude" double precision,
    "longitude" double precision,
    "status" "text" DEFAULT 'active'::"text",
    "created_at" timestamp with time zone DEFAULT "now"(),
    "code" "text"
);


ALTER TABLE "public"."stations" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."stock_items" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organisation_id" "uuid" NOT NULL,
    "shelter_id" "uuid" NOT NULL,
    "sku" "text" NOT NULL,
    "name" "text" NOT NULL,
    "unit" "text" DEFAULT 'unit'::"text" NOT NULL,
    "quantity" numeric(14,3) DEFAULT 0 NOT NULL,
    "low_threshold" numeric(14,3) DEFAULT 0 NOT NULL,
    "created_by" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "category" "text" DEFAULT 'Other'::"text",
    "minimum_threshold" integer DEFAULT 0,
    CONSTRAINT "stock_items_low_threshold_check" CHECK (("low_threshold" >= (0)::numeric)),
    CONSTRAINT "stock_items_quantity_check" CHECK (("quantity" >= (0)::numeric))
);


ALTER TABLE "public"."stock_items" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."stock_movements" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organisation_id" "uuid" NOT NULL,
    "shelter_id" "uuid" NOT NULL,
    "stock_item_id" "uuid" NOT NULL,
    "delta" numeric(14,3) NOT NULL,
    "reason" "text" NOT NULL,
    "created_by" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "stock_movements_delta_check" CHECK (("delta" <> (0)::numeric)),
    CONSTRAINT "stock_movements_reason_check" CHECK (("reason" = ANY (ARRAY['received'::"text", 'issued'::"text", 'adjustment'::"text"])))
);


ALTER TABLE "public"."stock_movements" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."team_locations" (
    "team_id" "text" NOT NULL,
    "station_id" "text" DEFAULT ''::"text" NOT NULL,
    "responder_id" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "request_id" "uuid",
    "mission_status" "text" DEFAULT 'idle'::"text" NOT NULL,
    "is_on_duty" boolean DEFAULT true NOT NULL,
    "is_broadcasting" boolean DEFAULT false NOT NULL,
    "latitude" double precision NOT NULL,
    "longitude" double precision NOT NULL,
    "accuracy_m" double precision,
    "heading" double precision,
    "speed_mps" double precision,
    "recorded_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "team_locations_accuracy_m_check" CHECK ((("accuracy_m" IS NULL) OR ("accuracy_m" >= (0)::double precision))),
    CONSTRAINT "team_locations_heading_check" CHECK ((("heading" IS NULL) OR (("heading" >= (0)::double precision) AND ("heading" <= (360)::double precision)))),
    CONSTRAINT "team_locations_latitude_check" CHECK ((("latitude" >= ('-90'::integer)::double precision) AND ("latitude" <= (90)::double precision))),
    CONSTRAINT "team_locations_longitude_check" CHECK ((("longitude" >= ('-180'::integer)::double precision) AND ("longitude" <= (180)::double precision))),
    CONSTRAINT "team_locations_mission_status_check" CHECK (("mission_status" = ANY (ARRAY['idle'::"text", 'en_route'::"text", 'on_scene'::"text", 'transporting'::"text", 'completed'::"text", 'off_duty'::"text"]))),
    CONSTRAINT "team_locations_speed_mps_check" CHECK ((("speed_mps" IS NULL) OR ("speed_mps" >= (0)::double precision))),
    CONSTRAINT "team_locations_station_id_check" CHECK ((("char_length"(TRIM(BOTH FROM "station_id")) > 0) OR ("station_id" = ''::"text"))),
    CONSTRAINT "team_locations_team_id_check" CHECK (("char_length"(TRIM(BOTH FROM "team_id")) > 0))
);


ALTER TABLE "public"."team_locations" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."team_memberships" (
    "profile_id" "uuid" NOT NULL,
    "team_id" "uuid" NOT NULL,
    "duty_status" "text" DEFAULT 'off_duty'::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "team_memberships_duty_status_check" CHECK (("duty_status" = ANY (ARRAY['on_duty'::"text", 'off_duty'::"text"])))
);


ALTER TABLE "public"."team_memberships" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."teams" (
    "id" "uuid" NOT NULL,
    "name" "text" NOT NULL,
    "station_id" "uuid",
    "team_lead_id" "uuid",
    "zone_name" "text",
    "status" "text" DEFAULT 'available'::"text",
    "created_at" timestamp with time zone DEFAULT "now"()
);


ALTER TABLE "public"."teams" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."volunteers" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organisation_id" "uuid" NOT NULL,
    "shelter_id" "uuid" NOT NULL,
    "display_name" "text" NOT NULL,
    "skills" "text"[] DEFAULT '{}'::"text"[] NOT NULL,
    "is_active" boolean DEFAULT true NOT NULL,
    "created_by" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."volunteers" OWNER TO "postgres";


ALTER TABLE ONLY "public"."aid_pledges"
    ADD CONSTRAINT "aid_pledges_id_organisation_id_shelter_id_key" UNIQUE ("id", "organisation_id", "shelter_id");



ALTER TABLE ONLY "public"."aid_pledges"
    ADD CONSTRAINT "aid_pledges_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."announcements"
    ADD CONSTRAINT "announcements_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."arrival_logs"
    ADD CONSTRAINT "arrival_logs_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."blocked_roads"
    ADD CONSTRAINT "blocked_roads_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."case_updates"
    ADD CONSTRAINT "case_updates_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cases"
    ADD CONSTRAINT "cases_case_ref_key" UNIQUE ("case_ref");



ALTER TABLE ONLY "public"."cases"
    ADD CONSTRAINT "cases_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."chat_channels"
    ADD CONSTRAINT "chat_channels_id_organisation_id_shelter_id_key" UNIQUE ("id", "organisation_id", "shelter_id");



ALTER TABLE ONLY "public"."chat_channels"
    ADD CONSTRAINT "chat_channels_organisation_id_shelter_id_name_key" UNIQUE ("organisation_id", "shelter_id", "name");



ALTER TABLE ONLY "public"."chat_channels"
    ADD CONSTRAINT "chat_channels_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."chat_messages"
    ADD CONSTRAINT "chat_messages_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."checkins"
    ADD CONSTRAINT "checkins_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."convoy_steps"
    ADD CONSTRAINT "convoy_steps_convoy_id_step_order_key" UNIQUE ("convoy_id", "step_order");



ALTER TABLE ONLY "public"."convoy_steps"
    ADD CONSTRAINT "convoy_steps_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."convoys"
    ADD CONSTRAINT "convoys_id_organisation_id_shelter_id_key" UNIQUE ("id", "organisation_id", "shelter_id");



ALTER TABLE ONLY "public"."convoys"
    ADD CONSTRAINT "convoys_organisation_id_shelter_id_code_key" UNIQUE ("organisation_id", "shelter_id", "code");



ALTER TABLE ONLY "public"."convoys"
    ADD CONSTRAINT "convoys_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."deliveries"
    ADD CONSTRAINT "deliveries_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."emergency_contacts"
    ADD CONSTRAINT "emergency_contacts_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."emergency_contacts"
    ADD CONSTRAINT "emergency_contacts_resident_phone_key" UNIQUE ("resident_id", "phone");



ALTER TABLE ONLY "public"."equipment"
    ADD CONSTRAINT "equipment_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."households"
    ADD CONSTRAINT "households_id_organisation_id_shelter_id_key" UNIQUE ("id", "organisation_id", "shelter_id");



ALTER TABLE ONLY "public"."households"
    ADD CONSTRAINT "households_organisation_id_shelter_id_anonymous_code_key" UNIQUE ("organisation_id", "shelter_id", "anonymous_code");



ALTER TABLE ONLY "public"."households"
    ADD CONSTRAINT "households_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."organisations"
    ADD CONSTRAINT "organisations_code_key" UNIQUE ("code");



ALTER TABLE ONLY "public"."organisations"
    ADD CONSTRAINT "organisations_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."panic_alerts"
    ADD CONSTRAINT "panic_alerts_client_id_key" UNIQUE ("client_id");



ALTER TABLE ONLY "public"."panic_alerts"
    ADD CONSTRAINT "panic_alerts_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_member_id_key" UNIQUE ("member_id");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."requests"
    ADD CONSTRAINT "requests_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."resident_shelter_passes"
    ADD CONSTRAINT "resident_shelter_passes_pass_token_key" UNIQUE ("pass_token");



ALTER TABLE ONLY "public"."resident_shelter_passes"
    ADD CONSTRAINT "resident_shelter_passes_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."responder_members"
    ADD CONSTRAINT "responder_members_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."responder_members"
    ADD CONSTRAINT "responder_members_station_id_member_id_key" UNIQUE ("station_id", "member_id");



ALTER TABLE ONLY "public"."restock_orders"
    ADD CONSTRAINT "restock_orders_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."shelter_managers"
    ADD CONSTRAINT "shelter_managers_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."shelters"
    ADD CONSTRAINT "shelters_id_organisation_key" UNIQUE ("id", "organisation_id");



ALTER TABLE ONLY "public"."shelters"
    ADD CONSTRAINT "shelters_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."sos_submission_receipts"
    ADD CONSTRAINT "sos_submission_receipts_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."stations"
    ADD CONSTRAINT "stations_code_key" UNIQUE ("code");



ALTER TABLE ONLY "public"."stations"
    ADD CONSTRAINT "stations_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."stock_items"
    ADD CONSTRAINT "stock_items_id_organisation_id_shelter_id_key" UNIQUE ("id", "organisation_id", "shelter_id");



ALTER TABLE ONLY "public"."stock_items"
    ADD CONSTRAINT "stock_items_organisation_id_shelter_id_sku_key" UNIQUE ("organisation_id", "shelter_id", "sku");



ALTER TABLE ONLY "public"."stock_items"
    ADD CONSTRAINT "stock_items_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."stock_movements"
    ADD CONSTRAINT "stock_movements_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."team_locations"
    ADD CONSTRAINT "team_locations_pkey" PRIMARY KEY ("team_id");



ALTER TABLE ONLY "public"."team_memberships"
    ADD CONSTRAINT "team_memberships_pkey" PRIMARY KEY ("profile_id");



ALTER TABLE ONLY "public"."teams"
    ADD CONSTRAINT "teams_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."volunteers"
    ADD CONSTRAINT "volunteers_pkey" PRIMARY KEY ("id");



CREATE INDEX "aid_pledges_organisation_id_shelter_id_idx" ON "public"."aid_pledges" USING "btree" ("organisation_id", "shelter_id");



CREATE INDEX "announcements_published_expires_idx" ON "public"."announcements" USING "btree" ("is_published", "published_at", "expires_at");



CREATE INDEX "arrival_logs_organisation_id_shelter_id_idx" ON "public"."arrival_logs" USING "btree" ("organisation_id", "shelter_id");



CREATE INDEX "blocked_roads_status_created_at_idx" ON "public"."blocked_roads" USING "btree" ("status", "created_at" DESC);



CREATE INDEX "case_updates_request_idx" ON "public"."case_updates" USING "btree" ("request_id", "created_at");



CREATE INDEX "chat_channels_organisation_id_shelter_id_idx" ON "public"."chat_channels" USING "btree" ("organisation_id", "shelter_id");



CREATE INDEX "chat_messages_organisation_id_shelter_id_idx" ON "public"."chat_messages" USING "btree" ("organisation_id", "shelter_id");



CREATE UNIQUE INDEX "checkins_one_active_household" ON "public"."checkins" USING "btree" ("household_id") WHERE ("checked_out_at" IS NULL);



CREATE INDEX "checkins_organisation_id_shelter_id_idx" ON "public"."checkins" USING "btree" ("organisation_id", "shelter_id");



CREATE INDEX "convoy_steps_organisation_id_shelter_id_idx" ON "public"."convoy_steps" USING "btree" ("organisation_id", "shelter_id");



CREATE INDEX "convoys_organisation_id_shelter_id_idx" ON "public"."convoys" USING "btree" ("organisation_id", "shelter_id");



CREATE INDEX "deliveries_organisation_id_shelter_id_idx" ON "public"."deliveries" USING "btree" ("organisation_id", "shelter_id");



CREATE INDEX "emergency_contacts_resident_idx" ON "public"."emergency_contacts" USING "btree" ("resident_id", "created_at");



CREATE INDEX "households_organisation_id_shelter_id_idx" ON "public"."households" USING "btree" ("organisation_id", "shelter_id");



CREATE INDEX "idx_requests_source" ON "public"."requests" USING "btree" ("source");



CREATE INDEX "panic_alerts_created_by_idx" ON "public"."panic_alerts" USING "btree" ("created_by");



CREATE INDEX "panic_alerts_station_time_idx" ON "public"."panic_alerts" USING "btree" ("station_id", "triggered_at" DESC);



CREATE INDEX "requests_assigned_team_id_idx" ON "public"."requests" USING "btree" ("assigned_team_id");



CREATE INDEX "requests_scope_idx" ON "public"."requests" USING "btree" ("station_id", "zone");



CREATE INDEX "requests_station_status_created_idx" ON "public"."requests" USING "btree" ("station_id", "status", "created_at" DESC);



CREATE INDEX "responder_members_station_active_idx" ON "public"."responder_members" USING "btree" ("station_id", "is_active");



CREATE INDEX "restock_orders_organisation_id_shelter_id_idx" ON "public"."restock_orders" USING "btree" ("organisation_id", "shelter_id");



CREATE INDEX "shelter_managers_approval_status_idx" ON "public"."shelter_managers" USING "btree" ("approval_status");



CREATE INDEX "shelters_status_idx" ON "public"."shelters" USING "btree" ("status");



CREATE INDEX "stock_items_organisation_id_shelter_id_idx" ON "public"."stock_items" USING "btree" ("organisation_id", "shelter_id");



CREATE INDEX "stock_movements_organisation_id_shelter_id_idx" ON "public"."stock_movements" USING "btree" ("organisation_id", "shelter_id");



CREATE INDEX "team_locations_broadcasting_idx" ON "public"."team_locations" USING "btree" ("is_broadcasting", "updated_at" DESC);



CREATE INDEX "team_locations_request_idx" ON "public"."team_locations" USING "btree" ("request_id") WHERE ("request_id" IS NOT NULL);



CREATE INDEX "teams_team_lead_id_idx" ON "public"."teams" USING "btree" ("team_lead_id");



CREATE INDEX "volunteers_organisation_id_shelter_id_idx" ON "public"."volunteers" USING "btree" ("organisation_id", "shelter_id");



CREATE OR REPLACE TRIGGER "announcements_set_updated_at" BEFORE UPDATE ON "public"."announcements" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "blocked_roads_set_updated_at" BEFORE UPDATE ON "public"."blocked_roads" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "emergency_contacts_set_updated_at" BEFORE UPDATE ON "public"."emergency_contacts" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "immutable_shelter" BEFORE UPDATE ON "public"."shelters" FOR EACH ROW EXECUTE FUNCTION "private"."immutable_columns"('id', 'organisation_id', 'zone', 'created_at');



CREATE OR REPLACE TRIGGER "immutable_tenant" BEFORE UPDATE ON "public"."aid_pledges" FOR EACH ROW EXECUTE FUNCTION "private"."immutable_columns"('id', 'organisation_id', 'shelter_id', 'created_by', 'created_at', 'household_id', 'stock_item_id', 'convoy_id', 'aid_pledge_id', 'channel_id', 'anonymous_code');



CREATE OR REPLACE TRIGGER "immutable_tenant" BEFORE UPDATE ON "public"."chat_channels" FOR EACH ROW EXECUTE FUNCTION "private"."immutable_columns"('id', 'organisation_id', 'shelter_id', 'created_by', 'created_at', 'household_id', 'stock_item_id', 'convoy_id', 'aid_pledge_id', 'channel_id', 'anonymous_code');



CREATE OR REPLACE TRIGGER "immutable_tenant" BEFORE UPDATE ON "public"."chat_messages" FOR EACH ROW EXECUTE FUNCTION "private"."immutable_columns"('id', 'organisation_id', 'shelter_id', 'created_by', 'created_at', 'household_id', 'stock_item_id', 'convoy_id', 'aid_pledge_id', 'channel_id', 'anonymous_code');



CREATE OR REPLACE TRIGGER "immutable_tenant" BEFORE UPDATE ON "public"."checkins" FOR EACH ROW EXECUTE FUNCTION "private"."immutable_columns"('id', 'organisation_id', 'shelter_id', 'created_by', 'created_at', 'household_id', 'stock_item_id', 'convoy_id', 'aid_pledge_id', 'channel_id', 'anonymous_code');



CREATE OR REPLACE TRIGGER "immutable_tenant" BEFORE UPDATE ON "public"."convoy_steps" FOR EACH ROW EXECUTE FUNCTION "private"."immutable_columns"('id', 'organisation_id', 'shelter_id', 'created_by', 'created_at', 'household_id', 'stock_item_id', 'convoy_id', 'aid_pledge_id', 'channel_id', 'anonymous_code');



CREATE OR REPLACE TRIGGER "immutable_tenant" BEFORE UPDATE ON "public"."convoys" FOR EACH ROW EXECUTE FUNCTION "private"."immutable_columns"('id', 'organisation_id', 'shelter_id', 'created_by', 'created_at', 'household_id', 'stock_item_id', 'convoy_id', 'aid_pledge_id', 'channel_id', 'anonymous_code');



CREATE OR REPLACE TRIGGER "immutable_tenant" BEFORE UPDATE ON "public"."deliveries" FOR EACH ROW EXECUTE FUNCTION "private"."immutable_columns"('id', 'organisation_id', 'shelter_id', 'created_by', 'created_at', 'household_id', 'stock_item_id', 'convoy_id', 'aid_pledge_id', 'channel_id', 'anonymous_code');



CREATE OR REPLACE TRIGGER "immutable_tenant" BEFORE UPDATE ON "public"."households" FOR EACH ROW EXECUTE FUNCTION "private"."immutable_columns"('id', 'organisation_id', 'shelter_id', 'created_by', 'created_at', 'household_id', 'stock_item_id', 'convoy_id', 'aid_pledge_id', 'channel_id', 'anonymous_code');



CREATE OR REPLACE TRIGGER "immutable_tenant" BEFORE UPDATE ON "public"."restock_orders" FOR EACH ROW EXECUTE FUNCTION "private"."immutable_columns"('id', 'organisation_id', 'shelter_id', 'created_by', 'created_at', 'household_id', 'stock_item_id', 'convoy_id', 'aid_pledge_id', 'channel_id', 'anonymous_code');



CREATE OR REPLACE TRIGGER "immutable_tenant" BEFORE UPDATE ON "public"."stock_items" FOR EACH ROW EXECUTE FUNCTION "private"."immutable_columns"('id', 'organisation_id', 'shelter_id', 'created_by', 'created_at', 'household_id', 'stock_item_id', 'convoy_id', 'aid_pledge_id', 'channel_id', 'anonymous_code');



CREATE OR REPLACE TRIGGER "immutable_tenant" BEFORE UPDATE ON "public"."volunteers" FOR EACH ROW EXECUTE FUNCTION "private"."immutable_columns"('id', 'organisation_id', 'shelter_id', 'created_by', 'created_at', 'household_id', 'stock_item_id', 'convoy_id', 'aid_pledge_id', 'channel_id', 'anonymous_code');



CREATE OR REPLACE TRIGGER "organisations_updated" BEFORE UPDATE ON "public"."organisations" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "panic_alert_before_insert" BEFORE INSERT ON "public"."panic_alerts" FOR EACH ROW EXECUTE FUNCTION "private"."panic_alert_before_insert"();



CREATE OR REPLACE TRIGGER "panic_alert_before_update" BEFORE UPDATE ON "public"."panic_alerts" FOR EACH ROW EXECUTE FUNCTION "private"."panic_alert_before_update"();



CREATE OR REPLACE TRIGGER "profiles_set_updated_at" BEFORE UPDATE ON "public"."profiles" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "requests_set_updated_at" BEFORE UPDATE ON "public"."requests" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "responder_members_set_updated_at" BEFORE UPDATE ON "public"."responder_members" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "rqf422_forward_only" BEFORE INSERT OR UPDATE OF "status" ON "public"."convoy_steps" FOR EACH ROW EXECUTE FUNCTION "private"."convoy_step_forward_only"();



CREATE OR REPLACE TRIGGER "set_updated_at" BEFORE UPDATE ON "public"."aid_pledges" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "set_updated_at" BEFORE UPDATE ON "public"."chat_channels" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "set_updated_at" BEFORE UPDATE ON "public"."chat_messages" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "set_updated_at" BEFORE UPDATE ON "public"."checkins" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "set_updated_at" BEFORE UPDATE ON "public"."convoy_steps" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "set_updated_at" BEFORE UPDATE ON "public"."convoys" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "set_updated_at" BEFORE UPDATE ON "public"."deliveries" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "set_updated_at" BEFORE UPDATE ON "public"."households" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "set_updated_at" BEFORE UPDATE ON "public"."restock_orders" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "set_updated_at" BEFORE UPDATE ON "public"."stock_items" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "set_updated_at" BEFORE UPDATE ON "public"."volunteers" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "shelter_managers_set_updated_at" BEFORE UPDATE ON "public"."shelter_managers" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "shelters_set_updated_at" BEFORE UPDATE ON "public"."shelters" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "team_locations_set_updated_at" BEFORE UPDATE ON "public"."team_locations" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



ALTER TABLE ONLY "public"."aid_pledges"
    ADD CONSTRAINT "aid_pledges_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."aid_pledges"
    ADD CONSTRAINT "aid_pledges_shelter_id_organisation_id_fkey" FOREIGN KEY ("shelter_id", "organisation_id") REFERENCES "public"."shelters"("id", "organisation_id");



ALTER TABLE ONLY "public"."announcements"
    ADD CONSTRAINT "announcements_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."arrival_logs"
    ADD CONSTRAINT "arrival_logs_convoy_id_organisation_id_shelter_id_fkey" FOREIGN KEY ("convoy_id", "organisation_id", "shelter_id") REFERENCES "public"."convoys"("id", "organisation_id", "shelter_id");



ALTER TABLE ONLY "public"."arrival_logs"
    ADD CONSTRAINT "arrival_logs_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."arrival_logs"
    ADD CONSTRAINT "arrival_logs_household_id_organisation_id_shelter_id_fkey" FOREIGN KEY ("household_id", "organisation_id", "shelter_id") REFERENCES "public"."households"("id", "organisation_id", "shelter_id");



ALTER TABLE ONLY "public"."arrival_logs"
    ADD CONSTRAINT "arrival_logs_shelter_id_organisation_id_fkey" FOREIGN KEY ("shelter_id", "organisation_id") REFERENCES "public"."shelters"("id", "organisation_id");



ALTER TABLE ONLY "public"."blocked_roads"
    ADD CONSTRAINT "blocked_roads_reporter_id_fkey" FOREIGN KEY ("reporter_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."blocked_roads"
    ADD CONSTRAINT "blocked_roads_verified_by_fkey" FOREIGN KEY ("verified_by") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."case_updates"
    ADD CONSTRAINT "case_updates_author_id_fkey" FOREIGN KEY ("author_id") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."case_updates"
    ADD CONSTRAINT "case_updates_request_id_fkey" FOREIGN KEY ("request_id") REFERENCES "public"."requests"("id");



ALTER TABLE ONLY "public"."chat_channels"
    ADD CONSTRAINT "chat_channels_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."chat_channels"
    ADD CONSTRAINT "chat_channels_shelter_id_organisation_id_fkey" FOREIGN KEY ("shelter_id", "organisation_id") REFERENCES "public"."shelters"("id", "organisation_id");



ALTER TABLE ONLY "public"."chat_messages"
    ADD CONSTRAINT "chat_messages_channel_id_organisation_id_shelter_id_fkey" FOREIGN KEY ("channel_id", "organisation_id", "shelter_id") REFERENCES "public"."chat_channels"("id", "organisation_id", "shelter_id");



ALTER TABLE ONLY "public"."chat_messages"
    ADD CONSTRAINT "chat_messages_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."chat_messages"
    ADD CONSTRAINT "chat_messages_shelter_id_organisation_id_fkey" FOREIGN KEY ("shelter_id", "organisation_id") REFERENCES "public"."shelters"("id", "organisation_id");



ALTER TABLE ONLY "public"."checkins"
    ADD CONSTRAINT "checkins_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."checkins"
    ADD CONSTRAINT "checkins_household_id_organisation_id_shelter_id_fkey" FOREIGN KEY ("household_id", "organisation_id", "shelter_id") REFERENCES "public"."households"("id", "organisation_id", "shelter_id");



ALTER TABLE ONLY "public"."checkins"
    ADD CONSTRAINT "checkins_shelter_id_organisation_id_fkey" FOREIGN KEY ("shelter_id", "organisation_id") REFERENCES "public"."shelters"("id", "organisation_id");



ALTER TABLE ONLY "public"."convoy_steps"
    ADD CONSTRAINT "convoy_steps_convoy_id_organisation_id_shelter_id_fkey" FOREIGN KEY ("convoy_id", "organisation_id", "shelter_id") REFERENCES "public"."convoys"("id", "organisation_id", "shelter_id");



ALTER TABLE ONLY "public"."convoy_steps"
    ADD CONSTRAINT "convoy_steps_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."convoy_steps"
    ADD CONSTRAINT "convoy_steps_shelter_id_organisation_id_fkey" FOREIGN KEY ("shelter_id", "organisation_id") REFERENCES "public"."shelters"("id", "organisation_id");



ALTER TABLE ONLY "public"."convoys"
    ADD CONSTRAINT "convoys_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."convoys"
    ADD CONSTRAINT "convoys_shelter_id_organisation_id_fkey" FOREIGN KEY ("shelter_id", "organisation_id") REFERENCES "public"."shelters"("id", "organisation_id");



ALTER TABLE ONLY "public"."deliveries"
    ADD CONSTRAINT "deliveries_aid_pledge_id_organisation_id_shelter_id_fkey" FOREIGN KEY ("aid_pledge_id", "organisation_id", "shelter_id") REFERENCES "public"."aid_pledges"("id", "organisation_id", "shelter_id");



ALTER TABLE ONLY "public"."deliveries"
    ADD CONSTRAINT "deliveries_convoy_id_organisation_id_shelter_id_fkey" FOREIGN KEY ("convoy_id", "organisation_id", "shelter_id") REFERENCES "public"."convoys"("id", "organisation_id", "shelter_id");



ALTER TABLE ONLY "public"."deliveries"
    ADD CONSTRAINT "deliveries_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."deliveries"
    ADD CONSTRAINT "deliveries_shelter_id_organisation_id_fkey" FOREIGN KEY ("shelter_id", "organisation_id") REFERENCES "public"."shelters"("id", "organisation_id");



ALTER TABLE ONLY "public"."deliveries"
    ADD CONSTRAINT "deliveries_stock_item_id_organisation_id_shelter_id_fkey" FOREIGN KEY ("stock_item_id", "organisation_id", "shelter_id") REFERENCES "public"."stock_items"("id", "organisation_id", "shelter_id");



ALTER TABLE ONLY "public"."emergency_contacts"
    ADD CONSTRAINT "emergency_contacts_resident_id_fkey" FOREIGN KEY ("resident_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."equipment"
    ADD CONSTRAINT "equipment_team_id_fkey" FOREIGN KEY ("team_id") REFERENCES "public"."teams"("id");



ALTER TABLE ONLY "public"."households"
    ADD CONSTRAINT "households_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."households"
    ADD CONSTRAINT "households_shelter_id_organisation_id_fkey" FOREIGN KEY ("shelter_id", "organisation_id") REFERENCES "public"."shelters"("id", "organisation_id");



ALTER TABLE ONLY "public"."shelter_managers"
    ADD CONSTRAINT "manager_shelter_organisation_fk" FOREIGN KEY ("shelter_id", "organisation_id") REFERENCES "public"."shelters"("id", "organisation_id");



ALTER TABLE ONLY "public"."panic_alerts"
    ADD CONSTRAINT "panic_alerts_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."panic_alerts"
    ADD CONSTRAINT "panic_alerts_station_id_fkey" FOREIGN KEY ("station_id") REFERENCES "public"."stations"("id");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_id_fkey" FOREIGN KEY ("id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_station_id_fkey" FOREIGN KEY ("station_id") REFERENCES "public"."stations"("id");



ALTER TABLE ONLY "public"."requests"
    ADD CONSTRAINT "requests_assigned_responder_id_fkey" FOREIGN KEY ("assigned_responder_id") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."requests"
    ADD CONSTRAINT "requests_assigned_team_id_fkey" FOREIGN KEY ("assigned_team_id") REFERENCES "public"."teams"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."requests"
    ADD CONSTRAINT "requests_resident_id_fkey" FOREIGN KEY ("resident_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."resident_shelter_passes"
    ADD CONSTRAINT "resident_shelter_passes_request_id_fkey" FOREIGN KEY ("request_id") REFERENCES "public"."requests"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."resident_shelter_passes"
    ADD CONSTRAINT "resident_shelter_passes_resident_id_fkey" FOREIGN KEY ("resident_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."responder_members"
    ADD CONSTRAINT "responder_members_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."responder_members"
    ADD CONSTRAINT "responder_members_id_fkey" FOREIGN KEY ("id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."restock_orders"
    ADD CONSTRAINT "restock_orders_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."restock_orders"
    ADD CONSTRAINT "restock_orders_shelter_id_organisation_id_fkey" FOREIGN KEY ("shelter_id", "organisation_id") REFERENCES "public"."shelters"("id", "organisation_id");



ALTER TABLE ONLY "public"."restock_orders"
    ADD CONSTRAINT "restock_orders_stock_item_id_organisation_id_shelter_id_fkey" FOREIGN KEY ("stock_item_id", "organisation_id", "shelter_id") REFERENCES "public"."stock_items"("id", "organisation_id", "shelter_id");



ALTER TABLE ONLY "public"."shelter_managers"
    ADD CONSTRAINT "shelter_managers_id_fkey" FOREIGN KEY ("id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."shelter_managers"
    ADD CONSTRAINT "shelter_managers_organisation_id_fkey" FOREIGN KEY ("organisation_id") REFERENCES "public"."organisations"("id");



ALTER TABLE ONLY "public"."shelter_managers"
    ADD CONSTRAINT "shelter_managers_reviewed_by_fkey" FOREIGN KEY ("reviewed_by") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."shelters"
    ADD CONSTRAINT "shelters_organisation_id_fkey" FOREIGN KEY ("organisation_id") REFERENCES "public"."organisations"("id");



ALTER TABLE ONLY "public"."shelters"
    ADD CONSTRAINT "shelters_redirect_to_fkey" FOREIGN KEY ("redirect_to") REFERENCES "public"."shelters"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."sos_submission_receipts"
    ADD CONSTRAINT "sos_submission_receipts_resident_id_fkey" FOREIGN KEY ("resident_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."stock_items"
    ADD CONSTRAINT "stock_items_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."stock_items"
    ADD CONSTRAINT "stock_items_shelter_id_organisation_id_fkey" FOREIGN KEY ("shelter_id", "organisation_id") REFERENCES "public"."shelters"("id", "organisation_id");



ALTER TABLE ONLY "public"."stock_movements"
    ADD CONSTRAINT "stock_movements_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."stock_movements"
    ADD CONSTRAINT "stock_movements_shelter_id_organisation_id_fkey" FOREIGN KEY ("shelter_id", "organisation_id") REFERENCES "public"."shelters"("id", "organisation_id");



ALTER TABLE ONLY "public"."stock_movements"
    ADD CONSTRAINT "stock_movements_stock_item_id_organisation_id_shelter_id_fkey" FOREIGN KEY ("stock_item_id", "organisation_id", "shelter_id") REFERENCES "public"."stock_items"("id", "organisation_id", "shelter_id");



ALTER TABLE ONLY "public"."team_locations"
    ADD CONSTRAINT "team_locations_request_id_fkey" FOREIGN KEY ("request_id") REFERENCES "public"."requests"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."team_locations"
    ADD CONSTRAINT "team_locations_responder_id_fkey" FOREIGN KEY ("responder_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."team_memberships"
    ADD CONSTRAINT "team_memberships_profile_id_fkey" FOREIGN KEY ("profile_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."team_memberships"
    ADD CONSTRAINT "team_memberships_team_id_fkey" FOREIGN KEY ("team_id") REFERENCES "public"."teams"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."teams"
    ADD CONSTRAINT "teams_station_id_fkey" FOREIGN KEY ("station_id") REFERENCES "public"."stations"("id");



ALTER TABLE ONLY "public"."volunteers"
    ADD CONSTRAINT "volunteers_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."volunteers"
    ADD CONSTRAINT "volunteers_shelter_id_organisation_id_fkey" FOREIGN KEY ("shelter_id", "organisation_id") REFERENCES "public"."shelters"("id", "organisation_id");



ALTER TABLE "private"."legacy_manager_approvals" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "Allow authenticated insert blocked_roads" ON "public"."blocked_roads" FOR INSERT TO "authenticated" WITH CHECK (true);



CREATE POLICY "Allow read cases" ON "public"."cases" FOR SELECT USING (true);



CREATE POLICY "Allow read equipment" ON "public"."equipment" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "Allow read teams" ON "public"."teams" FOR SELECT USING (true);



CREATE POLICY "Allow update cases" ON "public"."cases" FOR UPDATE USING (true);



ALTER TABLE "public"."aid_pledges" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."announcements" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "announcements_select_published" ON "public"."announcements" FOR SELECT TO "authenticated" USING ((("private"."can_use_personal_sos"() OR "private"."active_responder"()) AND "is_published" AND (("published_at" IS NULL) OR ("published_at" <= "now"())) AND (("expires_at" IS NULL) OR ("expires_at" > "now"()))));



ALTER TABLE "public"."arrival_logs" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."blocked_roads" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "blocked_roads_insert_own_pending" ON "public"."blocked_roads" FOR INSERT TO "authenticated" WITH CHECK (("private"."can_use_personal_sos"() AND ("reporter_id" = ( SELECT "auth"."uid"() AS "uid")) AND ("status" = 'pending'::"text") AND (("photo_path" IS NULL) OR ("left"("photo_path", ("length"((( SELECT "auth"."uid"() AS "uid"))::"text") + 1)) = ((( SELECT "auth"."uid"() AS "uid"))::"text" || '/'::"text")))));



CREATE POLICY "blocked_roads_select_responder" ON "public"."blocked_roads" FOR SELECT TO "authenticated" USING (( SELECT "private"."active_responder"() AS "active_responder"));



CREATE POLICY "blocked_roads_select_verified_or_own" ON "public"."blocked_roads" FOR SELECT TO "authenticated" USING ((("private"."can_use_personal_sos"() OR "private"."active_responder"()) AND (("status" = 'verified'::"text") OR ("reporter_id" = ( SELECT "auth"."uid"() AS "uid")))));



ALTER TABLE "public"."case_updates" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "case_updates_responder_insert" ON "public"."case_updates" FOR INSERT TO "authenticated" WITH CHECK ((("author_id" = ( SELECT "auth"."uid"() AS "uid")) AND "private"."active_responder"() AND (EXISTS ( SELECT 1
   FROM "public"."requests" "q"
  WHERE (("q"."id" = "case_updates"."request_id") AND ("q"."assigned_responder_id" = ( SELECT "auth"."uid"() AS "uid")))))));



ALTER TABLE "public"."cases" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "cases_select_scoped" ON "public"."cases" FOR SELECT TO "authenticated" USING ("private"."can_view_legacy_case"("assigned_team_id"));



ALTER TABLE "public"."chat_channels" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."chat_messages" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."checkins" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."convoy_steps" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."convoys" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."deliveries" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."emergency_contacts" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "emergency_contacts_delete_own" ON "public"."emergency_contacts" FOR DELETE TO "authenticated" USING (("resident_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "emergency_contacts_insert_own" ON "public"."emergency_contacts" FOR INSERT TO "authenticated" WITH CHECK ((("resident_id" = ( SELECT "auth"."uid"() AS "uid")) AND ( SELECT "private"."is_resident"() AS "is_resident")));



CREATE POLICY "emergency_contacts_select_own" ON "public"."emergency_contacts" FOR SELECT TO "authenticated" USING (("resident_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "emergency_contacts_update_own" ON "public"."emergency_contacts" FOR UPDATE TO "authenticated" USING (("resident_id" = ( SELECT "auth"."uid"() AS "uid"))) WITH CHECK (("resident_id" = ( SELECT "auth"."uid"() AS "uid")));



ALTER TABLE "public"."equipment" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "equipment_select_approved_responders" ON "public"."equipment" FOR SELECT TO "authenticated" USING ("private"."can_read_team_directory"());



CREATE POLICY "equipment_update_own_unit" ON "public"."equipment" FOR UPDATE TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."profiles" "p"
  WHERE (("p"."id" = "auth"."uid"()) AND ("p"."is_active" IS TRUE) AND ("p"."approval_status" = 'approved'::"text") AND (("p"."role" = 'dispatcher'::"text") OR (("p"."role" = 'team_lead'::"text") AND (EXISTS ( SELECT 1
           FROM "public"."teams" "t"
          WHERE (("t"."id" = "equipment"."team_id") AND ("t"."team_lead_id" = "p"."id")))))))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM "public"."profiles" "p"
  WHERE (("p"."id" = "auth"."uid"()) AND ("p"."is_active" IS TRUE) AND ("p"."approval_status" = 'approved'::"text") AND (("p"."role" = 'dispatcher'::"text") OR (("p"."role" = 'team_lead'::"text") AND (EXISTS ( SELECT 1
           FROM "public"."teams" "t"
          WHERE (("t"."id" = "equipment"."team_id") AND ("t"."team_lead_id" = "p"."id"))))))))));



ALTER TABLE "public"."households" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "managers_read_approved_self" ON "public"."shelter_managers" FOR SELECT TO "authenticated" USING ((("id" = "auth"."uid"()) AND "private"."manager_scope"("organisation_id", "shelter_id")));



ALTER TABLE "public"."organisations" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "organisations_read_own" ON "public"."organisations" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."shelter_managers" "m"
  WHERE (("m"."id" = "auth"."uid"()) AND ("m"."organisation_id" = "organisations"."id") AND "private"."manager_scope"("m"."organisation_id", "m"."shelter_id")))));



ALTER TABLE "public"."panic_alerts" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "panic_alerts_cancel_own" ON "public"."panic_alerts" FOR UPDATE TO "authenticated" USING (("created_by" = ( SELECT "auth"."uid"() AS "uid"))) WITH CHECK ((("created_by" = ( SELECT "auth"."uid"() AS "uid")) AND ("status" = 'cancelled'::"text")));



CREATE POLICY "panic_alerts_insert" ON "public"."panic_alerts" FOR INSERT TO "authenticated" WITH CHECK (("created_by" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "panic_alerts_select" ON "public"."panic_alerts" FOR SELECT TO "authenticated" USING ((("created_by" = ( SELECT "auth"."uid"() AS "uid")) OR "private"."panic_alert_recipient"("station_id")));



ALTER TABLE "public"."profiles" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "profiles_insert_own_resident" ON "public"."profiles" FOR INSERT TO "authenticated" WITH CHECK ((("id" = ( SELECT "auth"."uid"() AS "uid")) AND ("role" = 'resident'::"text")));



CREATE POLICY "profiles_select_own" ON "public"."profiles" FOR SELECT TO "authenticated" USING ((("id" = "auth"."uid"()) AND "private"."operational_account"()));



CREATE POLICY "profiles_update_own" ON "public"."profiles" FOR UPDATE TO "authenticated" USING ((("id" = "auth"."uid"()) AND "private"."operational_account"())) WITH CHECK ((("id" = "auth"."uid"()) AND "private"."operational_account"()));



ALTER TABLE "public"."requests" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "requests_insert_own_pending" ON "public"."requests" FOR INSERT TO "authenticated" WITH CHECK (("private"."can_use_personal_sos"() AND ("resident_id" = ( SELECT "auth"."uid"() AS "uid")) AND ("status" = 'pending'::"text") AND (("photo_path" IS NULL) OR ("left"("photo_path", ("length"((( SELECT "auth"."uid"() AS "uid"))::"text") + 1)) = ((( SELECT "auth"."uid"() AS "uid"))::"text" || '/'::"text")))));



CREATE POLICY "requests_resident_cancel" ON "public"."requests" FOR UPDATE TO "authenticated" USING (("private"."is_resident"() AND ("resident_id" = "auth"."uid"()) AND ("status" <> ALL (ARRAY['rescued'::"text", 'closed'::"text", 'cancelled'::"text"])))) WITH CHECK (("private"."is_resident"() AND ("resident_id" = "auth"."uid"()) AND ("status" = 'cancelled'::"text")));



CREATE POLICY "requests_responder_update_assigned" ON "public"."requests" FOR UPDATE TO "authenticated" USING ((("assigned_responder_id" = ( SELECT "auth"."uid"() AS "uid")) AND "private"."active_responder"())) WITH CHECK ((("assigned_responder_id" = ( SELECT "auth"."uid"() AS "uid")) AND ("status" = ANY (ARRAY['on_the_way'::"text", 'on_scene'::"text", 'transporting'::"text", 'rescued'::"text"]))));



CREATE POLICY "requests_select_authorized_responders" ON "public"."requests" FOR SELECT TO "authenticated" USING ("private"."responder_can_access_request"("id"));



CREATE POLICY "requests_select_own" ON "public"."requests" FOR SELECT TO "authenticated" USING ((("resident_id" = ( SELECT "auth"."uid"() AS "uid")) AND "private"."own_request_access_allowed"()));



ALTER TABLE "public"."resident_shelter_passes" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "resident_shelter_passes_read_own" ON "public"."resident_shelter_passes" FOR SELECT TO "authenticated" USING (("resident_id" = "auth"."uid"()));



ALTER TABLE "public"."responder_members" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "responder_members_select_own" ON "public"."responder_members" FOR SELECT TO "authenticated" USING (("id" = ( SELECT "auth"."uid"() AS "uid")));



ALTER TABLE "public"."restock_orders" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "service_role_all_case_updates" ON "public"."case_updates" TO "service_role" USING (true) WITH CHECK (true);



CREATE POLICY "service_role_all_requests" ON "public"."requests" TO "service_role" USING (true) WITH CHECK (true);



ALTER TABLE "public"."shelter_managers" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."shelters" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "shelters_read" ON "public"."shelters" FOR SELECT TO "authenticated" USING (("private"."is_resident"() OR "private"."active_responder"() OR "private"."manager_scope"("organisation_id", "id") OR ("private"."can_use_personal_sos"() AND ("status" = 'open'::"text"))));



CREATE POLICY "shelters_update_own" ON "public"."shelters" FOR UPDATE TO "authenticated" USING ("private"."manager_scope"("organisation_id", "id")) WITH CHECK ("private"."manager_scope"("organisation_id", "id"));



ALTER TABLE "public"."sos_submission_receipts" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."stations" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."stock_items" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."stock_movements" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."team_locations" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "team_locations_select_scoped" ON "public"."team_locations" FOR SELECT TO "authenticated" USING ("private"."can_view_team_location"("team_id", "request_id", "is_broadcasting", "is_on_duty"));



ALTER TABLE "public"."team_memberships" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "team_memberships_select_dispatcher" ON "public"."team_memberships" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."profiles" "p"
  WHERE (("p"."id" = "auth"."uid"()) AND ("p"."role" = 'dispatcher'::"text") AND ("p"."is_active" IS TRUE) AND ("p"."approval_status" = 'approved'::"text")))));



CREATE POLICY "team_memberships_select_own" ON "public"."team_memberships" FOR SELECT TO "authenticated" USING (("profile_id" = "auth"."uid"()));



ALTER TABLE "public"."teams" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "teams_select_approved_responders" ON "public"."teams" FOR SELECT TO "authenticated" USING ("private"."can_read_team_directory"());



CREATE POLICY "tenant_delete" ON "public"."aid_pledges" FOR DELETE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('aid_pledges'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"()))));



CREATE POLICY "tenant_delete" ON "public"."chat_channels" FOR DELETE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('chat_channels'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"()))));



CREATE POLICY "tenant_delete" ON "public"."chat_messages" FOR DELETE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('chat_messages'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"()))));



CREATE POLICY "tenant_delete" ON "public"."checkins" FOR DELETE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('checkins'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"()))));



CREATE POLICY "tenant_delete" ON "public"."convoy_steps" FOR DELETE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('convoy_steps'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"()))));



CREATE POLICY "tenant_delete" ON "public"."convoys" FOR DELETE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('convoys'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"()))));



CREATE POLICY "tenant_delete" ON "public"."deliveries" FOR DELETE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('deliveries'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"()))));



CREATE POLICY "tenant_delete" ON "public"."households" FOR DELETE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('households'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"()))));



CREATE POLICY "tenant_delete" ON "public"."restock_orders" FOR DELETE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('restock_orders'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"()))));



CREATE POLICY "tenant_delete" ON "public"."stock_items" FOR DELETE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('stock_items'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"()))));



CREATE POLICY "tenant_delete" ON "public"."volunteers" FOR DELETE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('volunteers'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"()))));



CREATE POLICY "tenant_insert" ON "public"."aid_pledges" FOR INSERT TO "authenticated" WITH CHECK ((("created_by" = "auth"."uid"()) AND "private"."manager_scope"("organisation_id", "shelter_id")));



CREATE POLICY "tenant_insert" ON "public"."arrival_logs" FOR INSERT TO "authenticated" WITH CHECK ((("created_by" = "auth"."uid"()) AND "private"."manager_scope"("organisation_id", "shelter_id")));



CREATE POLICY "tenant_insert" ON "public"."chat_channels" FOR INSERT TO "authenticated" WITH CHECK ((("created_by" = "auth"."uid"()) AND "private"."manager_scope"("organisation_id", "shelter_id")));



CREATE POLICY "tenant_insert" ON "public"."chat_messages" FOR INSERT TO "authenticated" WITH CHECK ((("created_by" = "auth"."uid"()) AND "private"."manager_scope"("organisation_id", "shelter_id")));



CREATE POLICY "tenant_insert" ON "public"."checkins" FOR INSERT TO "authenticated" WITH CHECK ((("created_by" = "auth"."uid"()) AND "private"."manager_scope"("organisation_id", "shelter_id")));



CREATE POLICY "tenant_insert" ON "public"."convoy_steps" FOR INSERT TO "authenticated" WITH CHECK ((("created_by" = "auth"."uid"()) AND "private"."manager_scope"("organisation_id", "shelter_id")));



CREATE POLICY "tenant_insert" ON "public"."convoys" FOR INSERT TO "authenticated" WITH CHECK ((("created_by" = "auth"."uid"()) AND "private"."manager_scope"("organisation_id", "shelter_id")));



CREATE POLICY "tenant_insert" ON "public"."deliveries" FOR INSERT TO "authenticated" WITH CHECK ((("created_by" = "auth"."uid"()) AND "private"."manager_scope"("organisation_id", "shelter_id")));



CREATE POLICY "tenant_insert" ON "public"."households" FOR INSERT TO "authenticated" WITH CHECK ((("created_by" = "auth"."uid"()) AND "private"."manager_scope"("organisation_id", "shelter_id")));



CREATE POLICY "tenant_insert" ON "public"."restock_orders" FOR INSERT TO "authenticated" WITH CHECK ((("created_by" = "auth"."uid"()) AND "private"."manager_scope"("organisation_id", "shelter_id")));



CREATE POLICY "tenant_insert" ON "public"."stock_items" FOR INSERT TO "authenticated" WITH CHECK ((("created_by" = "auth"."uid"()) AND "private"."manager_scope"("organisation_id", "shelter_id")));



CREATE POLICY "tenant_insert" ON "public"."stock_movements" FOR INSERT TO "authenticated" WITH CHECK ((("created_by" = "auth"."uid"()) AND "private"."manager_scope"("organisation_id", "shelter_id")));



CREATE POLICY "tenant_insert" ON "public"."volunteers" FOR INSERT TO "authenticated" WITH CHECK ((("created_by" = "auth"."uid"()) AND "private"."manager_scope"("organisation_id", "shelter_id")));



CREATE POLICY "tenant_read" ON "public"."aid_pledges" FOR SELECT TO "authenticated" USING ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_read" ON "public"."arrival_logs" FOR SELECT TO "authenticated" USING ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_read" ON "public"."chat_channels" FOR SELECT TO "authenticated" USING ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_read" ON "public"."chat_messages" FOR SELECT TO "authenticated" USING ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_read" ON "public"."checkins" FOR SELECT TO "authenticated" USING ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_read" ON "public"."convoy_steps" FOR SELECT TO "authenticated" USING ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_read" ON "public"."convoys" FOR SELECT TO "authenticated" USING ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_read" ON "public"."deliveries" FOR SELECT TO "authenticated" USING ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_read" ON "public"."households" FOR SELECT TO "authenticated" USING ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_read" ON "public"."restock_orders" FOR SELECT TO "authenticated" USING ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_read" ON "public"."stock_items" FOR SELECT TO "authenticated" USING ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_read" ON "public"."stock_movements" FOR SELECT TO "authenticated" USING ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_read" ON "public"."volunteers" FOR SELECT TO "authenticated" USING ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_update" ON "public"."aid_pledges" FOR UPDATE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('aid_pledges'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"())))) WITH CHECK ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_update" ON "public"."chat_channels" FOR UPDATE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('chat_channels'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"())))) WITH CHECK ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_update" ON "public"."chat_messages" FOR UPDATE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND ("created_by" = ( SELECT "auth"."uid"() AS "uid")))) WITH CHECK (("private"."manager_scope"("organisation_id", "shelter_id") AND ("created_by" = ( SELECT "auth"."uid"() AS "uid"))));



CREATE POLICY "tenant_update" ON "public"."checkins" FOR UPDATE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('checkins'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"())))) WITH CHECK ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_update" ON "public"."convoy_steps" FOR UPDATE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('convoy_steps'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"())))) WITH CHECK ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_update" ON "public"."convoys" FOR UPDATE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('convoys'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"())))) WITH CHECK ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_update" ON "public"."deliveries" FOR UPDATE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('deliveries'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"())))) WITH CHECK ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_update" ON "public"."households" FOR UPDATE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('households'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"())))) WITH CHECK ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_update" ON "public"."restock_orders" FOR UPDATE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('restock_orders'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"())))) WITH CHECK ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_update" ON "public"."stock_items" FOR UPDATE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('stock_items'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"())))) WITH CHECK ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "tenant_update" ON "public"."volunteers" FOR UPDATE TO "authenticated" USING (("private"."manager_scope"("organisation_id", "shelter_id") AND (('volunteers'::"text" <> 'chat_messages'::"text") OR ("created_by" = "auth"."uid"())))) WITH CHECK ("private"."manager_scope"("organisation_id", "shelter_id"));



CREATE POLICY "updates_read_resident" ON "public"."case_updates" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."requests" "r"
  WHERE (("r"."id" = "case_updates"."request_id") AND ("r"."resident_id" = "auth"."uid"())))));



CREATE POLICY "updates_read_responder" ON "public"."case_updates" FOR SELECT TO "authenticated" USING ("private"."responder_can_access_request"("request_id"));



CREATE POLICY "updates_resident_insert" ON "public"."case_updates" FOR INSERT TO "authenticated" WITH CHECK ((("author_id" = ( SELECT "auth"."uid"() AS "uid")) AND ("status" IS NULL) AND (EXISTS ( SELECT 1
   FROM "public"."requests" "q"
  WHERE (("q"."id" = "case_updates"."request_id") AND ("q"."resident_id" = ( SELECT "auth"."uid"() AS "uid")) AND ("q"."status" = ANY (ARRAY['pending'::"text", 'acknowledged'::"text", 'assigned'::"text", 'on_the_way'::"text", 'on_scene'::"text", 'transporting'::"text"])))))));



ALTER TABLE "public"."volunteers" ENABLE ROW LEVEL SECURITY;




ALTER PUBLICATION "supabase_realtime" OWNER TO "postgres";






ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."aid_pledges";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."announcements";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."blocked_roads";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."case_updates";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."cases";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."chat_messages";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."convoys";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."equipment";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."panic_alerts";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."requests";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."shelters";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."stock_items";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."team_locations";



GRANT USAGE ON SCHEMA "private" TO "authenticated";



GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";






















































































































































REVOKE ALL ON FUNCTION "private"."active_admin"() FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."active_admin"() TO "authenticated";
GRANT ALL ON FUNCTION "private"."active_admin"() TO "service_role";



REVOKE ALL ON FUNCTION "private"."active_responder"() FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."active_responder"() TO "authenticated";
GRANT ALL ON FUNCTION "private"."active_responder"() TO "service_role";



REVOKE ALL ON FUNCTION "private"."can_read_team_directory"() FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."can_read_team_directory"() TO "authenticated";



REVOKE ALL ON FUNCTION "private"."can_use_personal_sos"() FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."can_use_personal_sos"() TO "authenticated";



REVOKE ALL ON FUNCTION "private"."can_view_legacy_case"("p_assigned_team_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."can_view_legacy_case"("p_assigned_team_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "private"."can_view_team_location"("p_team_id" "text", "p_request_id" "uuid", "p_is_broadcasting" boolean, "p_is_on_duty" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."can_view_team_location"("p_team_id" "text", "p_request_id" "uuid", "p_is_broadcasting" boolean, "p_is_on_duty" boolean) TO "authenticated";



REVOKE ALL ON FUNCTION "private"."convoy_step_forward_only"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."is_approved_shelter_manager"() FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."is_approved_shelter_manager"() TO "authenticated";



GRANT ALL ON FUNCTION "private"."is_resident"() TO "authenticated";
GRANT ALL ON FUNCTION "private"."is_resident"() TO "anon";
GRANT ALL ON FUNCTION "private"."is_resident"() TO "service_role";



REVOKE ALL ON FUNCTION "private"."manager_scope"("p_org" "uuid", "p_shelter" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."manager_scope"("p_org" "uuid", "p_shelter" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "private"."operational_account"() FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."operational_account"() TO "authenticated";



REVOKE ALL ON FUNCTION "private"."own_request_access_allowed"() FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."own_request_access_allowed"() TO "authenticated";



REVOKE ALL ON FUNCTION "private"."panic_alert_before_insert"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."panic_alert_before_update"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."panic_alert_recipient"("p_station" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."panic_alert_recipient"("p_station" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "private"."panic_sender_profile"() FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."panic_sender_profile"() TO "authenticated";



REVOKE ALL ON FUNCTION "private"."responder_can_access_request"("p_request_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."responder_can_access_request"("p_request_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "private"."responder_can_update_request"("p_request_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."responder_can_update_request"("p_request_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "private"."responder_photo_visible"("p_name" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."responder_photo_visible"("p_name" "text") TO "authenticated";



GRANT ALL ON FUNCTION "private"."responder_scope"("p_station_id" "uuid", "p_zone" "text") TO "authenticated";
GRANT ALL ON FUNCTION "private"."responder_scope"("p_station_id" "uuid", "p_zone" "text") TO "anon";
GRANT ALL ON FUNCTION "private"."responder_scope"("p_station_id" "uuid", "p_zone" "text") TO "service_role";



REVOKE ALL ON FUNCTION "private"."set_updated_at"() FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."set_updated_at"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."apply_shelter_manager"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."apply_shelter_manager"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."assign_request_team"("p_request_id" "uuid", "p_team_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."assign_request_team"("p_request_id" "uuid", "p_team_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."complete_member_pin_login"("p_member_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."complete_member_pin_login"("p_member_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."get_available_duty_teams"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_available_duty_teams"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."get_dispatcher_team_directory"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_dispatcher_team_directory"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."get_my_duty_status"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_my_duty_status"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."get_my_team"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_my_team"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."my_account_status"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."my_account_status"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."record_member_pin_failure"("p_member_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."record_member_pin_failure"("p_member_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."reset_member_pin_attempts"("p_member_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."reset_member_pin_attempts"("p_member_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."resident_close_request"("p_request_id" "uuid", "p_destination" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."resident_close_request"("p_request_id" "uuid", "p_destination" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."review_shelter_manager"("p_manager" "uuid", "p_action" "text", "p_organisation" "uuid", "p_shelter" "uuid", "p_reason" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."review_shelter_manager"("p_manager" "uuid", "p_action" "text", "p_organisation" "uuid", "p_shelter" "uuid", "p_reason" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."set_my_duty_status"("p_duty_status" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."set_my_duty_status"("p_duty_status" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."submit_resident_sos"("p_id" "uuid", "p_expected_resident_id" "uuid", "p_payload" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."submit_resident_sos"("p_id" "uuid", "p_expected_resident_id" "uuid", "p_payload" "jsonb") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."update_responder_request_status"("p_request_id" "uuid", "p_status" "text", "p_note" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."update_responder_request_status"("p_request_id" "uuid", "p_status" "text", "p_note" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."verify_blocked_road"("p_road_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."verify_blocked_road"("p_road_id" "uuid") TO "authenticated";


















GRANT ALL ON TABLE "public"."aid_pledges" TO "service_role";
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE "public"."aid_pledges" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."announcements" TO "service_role";
GRANT SELECT ON TABLE "public"."announcements" TO "authenticated";



GRANT ALL ON TABLE "public"."checkins" TO "service_role";
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE "public"."checkins" TO "authenticated";



GRANT ALL ON TABLE "public"."households" TO "service_role";
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE "public"."households" TO "authenticated";



GRANT ALL ON TABLE "public"."shelters" TO "service_role";
GRANT SELECT ON TABLE "public"."shelters" TO "authenticated";



GRANT UPDATE("name") ON TABLE "public"."shelters" TO "authenticated";



GRANT UPDATE("address") ON TABLE "public"."shelters" TO "authenticated";



GRANT UPDATE("latitude") ON TABLE "public"."shelters" TO "authenticated";



GRANT UPDATE("longitude") ON TABLE "public"."shelters" TO "authenticated";



GRANT UPDATE("capacity") ON TABLE "public"."shelters" TO "authenticated";



GRANT UPDATE("current_occupancy") ON TABLE "public"."shelters" TO "authenticated";



GRANT UPDATE("status") ON TABLE "public"."shelters" TO "authenticated";



GRANT UPDATE("redirect_to") ON TABLE "public"."shelters" TO "authenticated";



GRANT UPDATE("contact_phone") ON TABLE "public"."shelters" TO "authenticated";



GRANT SELECT,REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."area_needs" TO "service_role";
GRANT SELECT ON TABLE "public"."area_needs" TO "authenticated";



GRANT ALL ON TABLE "public"."arrival_logs" TO "service_role";
GRANT SELECT,INSERT ON TABLE "public"."arrival_logs" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."blocked_roads" TO "service_role";
GRANT SELECT,INSERT,UPDATE ON TABLE "public"."blocked_roads" TO "authenticated";
GRANT SELECT,INSERT ON TABLE "public"."blocked_roads" TO "anon";



GRANT INSERT("reporter_id") ON TABLE "public"."blocked_roads" TO "authenticated";



GRANT INSERT("road_name") ON TABLE "public"."blocked_roads" TO "authenticated";



GRANT INSERT("note") ON TABLE "public"."blocked_roads" TO "authenticated";



GRANT INSERT("latitude") ON TABLE "public"."blocked_roads" TO "authenticated";



GRANT INSERT("longitude") ON TABLE "public"."blocked_roads" TO "authenticated";



GRANT INSERT("photo_path") ON TABLE "public"."blocked_roads" TO "authenticated";



GRANT REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."case_updates" TO "anon";
GRANT SELECT,INSERT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."case_updates" TO "authenticated";
GRANT ALL ON TABLE "public"."case_updates" TO "service_role";



GRANT INSERT("id") ON TABLE "public"."case_updates" TO "authenticated";



GRANT INSERT("request_id") ON TABLE "public"."case_updates" TO "authenticated";



GRANT INSERT("author_id") ON TABLE "public"."case_updates" TO "authenticated";



GRANT INSERT("status") ON TABLE "public"."case_updates" TO "authenticated";



GRANT INSERT("note") ON TABLE "public"."case_updates" TO "authenticated";



GRANT SELECT,INSERT,REFERENCES,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."cases" TO "anon";
GRANT SELECT,INSERT,REFERENCES,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."cases" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."cases" TO "service_role";



GRANT ALL ON TABLE "public"."chat_channels" TO "service_role";
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE "public"."chat_channels" TO "authenticated";



GRANT ALL ON TABLE "public"."chat_messages" TO "service_role";
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE "public"."chat_messages" TO "authenticated";



GRANT ALL ON TABLE "public"."convoy_steps" TO "service_role";
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE "public"."convoy_steps" TO "authenticated";



GRANT ALL ON TABLE "public"."convoys" TO "service_role";
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE "public"."convoys" TO "authenticated";



GRANT ALL ON TABLE "public"."deliveries" TO "service_role";
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE "public"."deliveries" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."emergency_contacts" TO "service_role";
GRANT SELECT,DELETE ON TABLE "public"."emergency_contacts" TO "authenticated";



GRANT INSERT("resident_id") ON TABLE "public"."emergency_contacts" TO "authenticated";



GRANT INSERT("name"),UPDATE("name") ON TABLE "public"."emergency_contacts" TO "authenticated";



GRANT INSERT("phone"),UPDATE("phone") ON TABLE "public"."emergency_contacts" TO "authenticated";



GRANT INSERT("relationship"),UPDATE("relationship") ON TABLE "public"."emergency_contacts" TO "authenticated";



GRANT SELECT,INSERT,REFERENCES,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."equipment" TO "anon";
GRANT SELECT,INSERT,REFERENCES,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."equipment" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."equipment" TO "service_role";



GRANT ALL ON TABLE "public"."organisations" TO "service_role";
GRANT SELECT ON TABLE "public"."organisations" TO "authenticated";



GRANT ALL ON TABLE "public"."panic_alerts" TO "service_role";
GRANT SELECT ON TABLE "public"."panic_alerts" TO "authenticated";



GRANT INSERT("client_id") ON TABLE "public"."panic_alerts" TO "authenticated";



GRANT INSERT("latitude") ON TABLE "public"."panic_alerts" TO "authenticated";



GRANT INSERT("longitude") ON TABLE "public"."panic_alerts" TO "authenticated";



GRANT INSERT("accuracy_m") ON TABLE "public"."panic_alerts" TO "authenticated";



GRANT INSERT("location_is_last_known") ON TABLE "public"."panic_alerts" TO "authenticated";



GRANT UPDATE("status") ON TABLE "public"."panic_alerts" TO "authenticated";



GRANT INSERT("triggered_at") ON TABLE "public"."panic_alerts" TO "authenticated";



GRANT UPDATE("cancelled_at") ON TABLE "public"."panic_alerts" TO "authenticated";



GRANT ALL ON TABLE "public"."profiles" TO "service_role";
GRANT SELECT ON TABLE "public"."profiles" TO "authenticated";



GRANT INSERT("id") ON TABLE "public"."profiles" TO "authenticated";



GRANT INSERT("full_name"),UPDATE("full_name") ON TABLE "public"."profiles" TO "authenticated";



GRANT INSERT("phone"),UPDATE("phone") ON TABLE "public"."profiles" TO "authenticated";



GRANT INSERT("address"),UPDATE("address") ON TABLE "public"."profiles" TO "authenticated";



GRANT INSERT("language_code"),UPDATE("language_code") ON TABLE "public"."profiles" TO "authenticated";



GRANT INSERT("adults"),UPDATE("adults") ON TABLE "public"."profiles" TO "authenticated";



GRANT INSERT("elderly"),UPDATE("elderly") ON TABLE "public"."profiles" TO "authenticated";



GRANT INSERT("children"),UPDATE("children") ON TABLE "public"."profiles" TO "authenticated";



GRANT INSERT("disabled"),UPDATE("disabled") ON TABLE "public"."profiles" TO "authenticated";



GRANT INSERT("medical_notes"),UPDATE("medical_notes") ON TABLE "public"."profiles" TO "authenticated";



GRANT INSERT("mobility_notes"),UPDATE("mobility_notes") ON TABLE "public"."profiles" TO "authenticated";



GRANT ALL ON TABLE "public"."requests" TO "service_role";
GRANT SELECT ON TABLE "public"."requests" TO "authenticated";



GRANT INSERT("photo_path") ON TABLE "public"."requests" TO "authenticated";



GRANT INSERT("resident_id") ON TABLE "public"."requests" TO "authenticated";



GRANT UPDATE("status") ON TABLE "public"."requests" TO "authenticated";



GRANT INSERT("description") ON TABLE "public"."requests" TO "authenticated";



GRANT INSERT("voice_transcript") ON TABLE "public"."requests" TO "authenticated";



GRANT INSERT("help_type") ON TABLE "public"."requests" TO "authenticated";



GRANT INSERT("victim_categories") ON TABLE "public"."requests" TO "authenticated";



GRANT INSERT("people_count") ON TABLE "public"."requests" TO "authenticated";



GRANT INSERT("latitude") ON TABLE "public"."requests" TO "authenticated";



GRANT INSERT("longitude") ON TABLE "public"."requests" TO "authenticated";



GRANT INSERT("location_accuracy_m") ON TABLE "public"."requests" TO "authenticated";



GRANT INSERT("water_depth_category") ON TABLE "public"."requests" TO "authenticated";



GRANT INSERT("water_depth_min_m") ON TABLE "public"."requests" TO "authenticated";



GRANT INSERT("water_depth_max_m") ON TABLE "public"."requests" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."resident_shelter_passes" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."resident_shelter_passes" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."resident_shelter_passes" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,TRIGGER,TRUNCATE,MAINTAIN,UPDATE ON TABLE "public"."responder_members" TO "service_role";



GRANT SELECT("id"),INSERT("id") ON TABLE "public"."responder_members" TO "service_role";
GRANT SELECT("id") ON TABLE "public"."responder_members" TO "authenticated";



GRANT SELECT("station_id"),INSERT("station_id") ON TABLE "public"."responder_members" TO "service_role";
GRANT SELECT("station_id") ON TABLE "public"."responder_members" TO "authenticated";



GRANT SELECT("member_id"),INSERT("member_id") ON TABLE "public"."responder_members" TO "service_role";
GRANT SELECT("member_id") ON TABLE "public"."responder_members" TO "authenticated";



GRANT SELECT("role"),INSERT("role") ON TABLE "public"."responder_members" TO "service_role";
GRANT SELECT("role") ON TABLE "public"."responder_members" TO "authenticated";



GRANT INSERT("pin_salt"),UPDATE("pin_salt") ON TABLE "public"."responder_members" TO "service_role";



GRANT INSERT("pin_hash"),UPDATE("pin_hash") ON TABLE "public"."responder_members" TO "service_role";



GRANT SELECT("is_active"),INSERT("is_active"),UPDATE("is_active") ON TABLE "public"."responder_members" TO "service_role";
GRANT SELECT("is_active") ON TABLE "public"."responder_members" TO "authenticated";



GRANT SELECT("deactivated_at"),UPDATE("deactivated_at") ON TABLE "public"."responder_members" TO "service_role";
GRANT SELECT("deactivated_at") ON TABLE "public"."responder_members" TO "authenticated";



GRANT INSERT("created_by") ON TABLE "public"."responder_members" TO "service_role";



GRANT SELECT("created_at") ON TABLE "public"."responder_members" TO "service_role";
GRANT SELECT("created_at") ON TABLE "public"."responder_members" TO "authenticated";



GRANT SELECT("updated_at") ON TABLE "public"."responder_members" TO "service_role";
GRANT SELECT("updated_at") ON TABLE "public"."responder_members" TO "authenticated";



GRANT ALL ON TABLE "public"."restock_orders" TO "service_role";
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE "public"."restock_orders" TO "authenticated";



GRANT ALL ON TABLE "public"."shelter_managers" TO "service_role";
GRANT SELECT ON TABLE "public"."shelter_managers" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."sos_submission_receipts" TO "service_role";



GRANT REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."stations" TO "anon";
GRANT REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."stations" TO "authenticated";
GRANT ALL ON TABLE "public"."stations" TO "service_role";



GRANT ALL ON TABLE "public"."stock_items" TO "service_role";
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE "public"."stock_items" TO "authenticated";



GRANT ALL ON TABLE "public"."stock_movements" TO "service_role";
GRANT SELECT,INSERT ON TABLE "public"."stock_movements" TO "authenticated";



GRANT REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."team_locations" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."team_locations" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."team_locations" TO "service_role";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."team_memberships" TO "anon";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."team_memberships" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."team_memberships" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."teams" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."teams" TO "authenticated";
GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."teams" TO "service_role";



GRANT ALL ON TABLE "public"."volunteers" TO "service_role";
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE "public"."volunteers" TO "authenticated";









ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLES TO "service_role";



































