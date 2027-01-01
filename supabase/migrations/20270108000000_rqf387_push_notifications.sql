-- RQF-387: Push notification foundation

CREATE TABLE IF NOT EXISTS public.responder_device_tokens (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    device_token text NOT NULL,
    platform text NOT NULL CHECK (platform IN ('android', 'ios')),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (user_id, device_token)
);

ALTER TABLE public.responder_device_tokens ENABLE ROW LEVEL SECURITY;

CREATE POLICY "responders_manage_own_device_tokens"
ON public.responder_device_tokens
FOR ALL TO authenticated
USING (user_id = (SELECT auth.uid()))
WITH CHECK (user_id = (SELECT auth.uid()));

CREATE TABLE IF NOT EXISTS public.push_notification_outbox (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    recipient_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    event_type text NOT NULL,
    title text NOT NULL,
    body text NOT NULL,
    data jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT now(),
    processed_at timestamptz,
    attempts integer NOT NULL DEFAULT 0,
    last_error text
);

CREATE INDEX IF NOT EXISTS push_notification_outbox_pending_idx
ON public.push_notification_outbox (created_at)
WHERE processed_at IS NULL;

ALTER TABLE public.push_notification_outbox ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION private.queue_request_push_notifications()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    -- Notify an individually assigned responder.
    IF NEW.assigned_responder_id IS NOT NULL
       AND (
           TG_OP = 'INSERT'
           OR OLD.assigned_responder_id IS DISTINCT FROM NEW.assigned_responder_id
       )
    THEN
        INSERT INTO public.push_notification_outbox
            (recipient_user_id, event_type, title, body, data)
        VALUES (
            NEW.assigned_responder_id,
            'assignment',
            'New rescue assignment',
            'You have been assigned a rescue case.',
            jsonb_build_object('request_id', NEW.id, 'type', 'assignment')
        );
    END IF;

    -- Notify on-duty members of a newly assigned team.
    IF NEW.assigned_team_id IS NOT NULL
       AND (
           TG_OP = 'INSERT'
           OR OLD.assigned_team_id IS DISTINCT FROM NEW.assigned_team_id
       )
    THEN
        INSERT INTO public.push_notification_outbox
            (recipient_user_id, event_type, title, body, data)
        SELECT DISTINCT
            tm.profile_id,
            'assignment',
            'New team assignment',
            'Your team has been assigned a rescue case.',
            jsonb_build_object('request_id', NEW.id, 'type', 'assignment')
        FROM public.team_memberships tm
        WHERE tm.team_id = NEW.assigned_team_id
          AND tm.duty_status = 'on_duty'
          AND tm.profile_id IS DISTINCT FROM NEW.assigned_responder_id;
    END IF;

    -- Notify on-duty responders at the station about critical new cases.
    IF TG_OP = 'INSERT'
       AND NEW.priority = 'critical'
       AND NEW.station_id IS NOT NULL
    THEN
        INSERT INTO public.push_notification_outbox
            (recipient_user_id, event_type, title, body, data)
        SELECT DISTINCT
            p.id,
            'critical_case',
            'Critical rescue case',
            'A new critical rescue case needs attention.',
            jsonb_build_object('request_id', NEW.id, 'type', 'critical_case')
        FROM public.profiles p
        JOIN public.team_memberships tm ON tm.profile_id = p.id
        WHERE p.station_id = NEW.station_id
          AND p.is_active IS TRUE
          AND p.approval_status = 'approved'
          AND p.role IN ('dispatcher', 'team_lead', 'first_responder', 'field_responder')
          AND tm.duty_status = 'on_duty'
          AND p.id IS DISTINCT FROM NEW.assigned_responder_id;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS requests_queue_push_notifications
ON public.requests;

CREATE TRIGGER requests_queue_push_notifications
AFTER INSERT OR UPDATE
ON public.requests
FOR EACH ROW
EXECUTE FUNCTION private.queue_request_push_notifications();

CREATE OR REPLACE FUNCTION private.queue_panic_push_notifications()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    INSERT INTO public.push_notification_outbox
        (recipient_user_id, event_type, title, body, data)
    SELECT DISTINCT
        p.id,
        'panic_alert',
        'PANIC ALERT',
        NEW.member_name || ' needs backup.',
        jsonb_build_object('panic_alert_id', NEW.id, 'type', 'panic_alert')
    FROM public.profiles p
    JOIN public.team_memberships tm ON tm.profile_id = p.id
    WHERE p.station_id = NEW.station_id
      AND p.is_active IS TRUE
      AND p.approval_status = 'approved'
      AND p.role IN ('dispatcher', 'team_lead', 'first_responder', 'field_responder')
      AND tm.duty_status = 'on_duty'
      AND p.id IS DISTINCT FROM NEW.created_by;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS panic_alert_queue_push_notifications
ON public.panic_alerts;

CREATE TRIGGER panic_alert_queue_push_notifications
AFTER INSERT ON public.panic_alerts
FOR EACH ROW
EXECUTE FUNCTION private.queue_panic_push_notifications();

REVOKE ALL ON public.push_notification_outbox FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE
ON public.responder_device_tokens TO authenticated;
GRANT ALL ON public.responder_device_tokens TO service_role;
GRANT ALL ON public.push_notification_outbox TO service_role;


-- RQF-387: prevent concurrent processing and track attempts.
ALTER TABLE public.push_notification_outbox
ADD COLUMN IF NOT EXISTS processing_at timestamptz;

CREATE OR REPLACE FUNCTION public.claim_push_notification(p_id uuid)
RETURNS boolean
LANGUAGE sql
SECURITY DEFINER
SET search_path = ''
AS $$
    UPDATE public.push_notification_outbox
    SET attempts = attempts + 1,
        processing_at = now()
    WHERE id = p_id
      AND processed_at IS NULL
      AND (
          processing_at IS NULL
          OR processing_at < now() - interval '5 minutes'
      )
    RETURNING true;
$$;

REVOKE ALL ON FUNCTION public.claim_push_notification(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.claim_push_notification(uuid) FROM anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_push_notification(uuid) TO service_role;

-- RQF-387: Track successful delivery per device to prevent duplicate retries.
CREATE TABLE IF NOT EXISTS public.push_notification_deliveries (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    outbox_id uuid NOT NULL
        REFERENCES public.push_notification_outbox(id) ON DELETE CASCADE,
    device_token_id uuid NOT NULL
        REFERENCES public.responder_device_tokens(id) ON DELETE CASCADE,
    sent_at timestamptz NOT NULL DEFAULT now(),
    last_error text,
    UNIQUE (outbox_id, device_token_id)
);

ALTER TABLE public.push_notification_deliveries ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.push_notification_deliveries
FROM PUBLIC, anon, authenticated;

GRANT ALL ON public.push_notification_deliveries TO service_role;
