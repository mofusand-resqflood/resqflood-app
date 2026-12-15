-- RQF-316: Resident request progress updates

CREATE TABLE IF NOT EXISTS public.case_updates (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

    request_id uuid NOT NULL
        REFERENCES public.requests(id),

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

    note text NOT NULL DEFAULT ''
        CHECK (length(note) <= 4000),

    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS case_updates_request_idx
ON public.case_updates(request_id, created_at);

ALTER TABLE public.case_updates ENABLE ROW LEVEL SECURITY;

GRANT SELECT ON public.case_updates TO authenticated;

DROP POLICY IF EXISTS updates_read
ON public.case_updates;

CREATE POLICY updates_read
ON public.case_updates
FOR SELECT
TO authenticated
USING (
    EXISTS (
        SELECT 1
        FROM public.requests q
        WHERE q.id = case_updates.request_id
          AND q.resident_id = (SELECT auth.uid())
    )
);

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime'
          AND schemaname = 'public'
          AND tablename = 'case_updates'
    ) THEN
        ALTER PUBLICATION supabase_realtime
        ADD TABLE public.case_updates;
    END IF;
END
$$;
