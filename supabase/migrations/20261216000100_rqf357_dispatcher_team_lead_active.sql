-- RQF-357: dispatchers and team leads open the responder app, so the app's
-- account check must treat them like first responders: active only when the
-- account is approved AND active (private.active_responder()). Before this,
-- only first_responder needed approval; a pending dispatcher would have
-- looked active. Same function as before, one changed CASE branch.
CREATE OR REPLACE FUNCTION public.my_account_status() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  SELECT jsonb_build_object(
    'id', p.id,
    'role', p.role,
    'phone', p.phone,

    'is_active',
      CASE
        WHEN p.role IN ('first_responder', 'dispatcher', 'team_lead')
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

ALTER FUNCTION public.my_account_status() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.my_account_status() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_account_status() TO authenticated;
