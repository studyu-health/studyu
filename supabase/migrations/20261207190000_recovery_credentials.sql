BEGIN;

-- Keep attempt IDs, not reusable passwords. The row lock serializes changes
-- for a participant. The attempt history rejects replay of superseded attempts.
CREATE SCHEMA IF NOT EXISTS studyu_recovery;
REVOKE ALL ON SCHEMA studyu_recovery FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE public.user_recovery
    ADD COLUMN IF NOT EXISTS last_attempt_id uuid,
    ADD COLUMN IF NOT EXISTS last_recovery_at timestamptz;

CREATE TABLE studyu_recovery.attempt (
    user_id uuid NOT NULL REFERENCES public."user"(id) ON DELETE CASCADE,
    attempt_id uuid NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, attempt_id)
);
ALTER TABLE studyu_recovery.attempt ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE studyu_recovery.attempt FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.recover_account_v2(
    p_recovery_id uuid, p_new_password uuid, p_attempt_id uuid
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    v_user_id uuid;
    v_email text;
    v_hash text;
    v_last_attempt uuid;
    v_subject_id uuid;
    v_password text := p_new_password::text;
BEGIN
    IF p_attempt_id IS NULL OR v_password IS NULL
        OR v_password !~ '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
    THEN
        RETURN jsonb_build_object('success', false, 'error', 'recovery_failed');
    END IF;

    SELECT user_id, last_attempt_id INTO v_user_id, v_last_attempt
    FROM public.user_recovery WHERE recovery_id = p_recovery_id FOR UPDATE;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('success', false, 'error', 'recovery_failed');
    END IF;

    SELECT email, encrypted_password INTO v_email, v_hash
    FROM auth.users WHERE id = v_user_id FOR UPDATE;
    IF v_email IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'recovery_failed');
    END IF;

    IF EXISTS (
        SELECT 1 FROM studyu_recovery.attempt
        WHERE user_id = v_user_id AND attempt_id = p_attempt_id
    ) THEN
        -- A retry must match both the current attempt and its password.
        IF v_last_attempt IS DISTINCT FROM p_attempt_id
            OR v_hash IS NULL
            OR extensions.crypt(v_password, v_hash) IS DISTINCT FROM v_hash
        THEN
            RETURN jsonb_build_object(
                'success', false, 'error', 'recovery_restart_required'
            );
        END IF;
    ELSE
        UPDATE auth.users
        SET encrypted_password = extensions.crypt(v_password, extensions.gen_salt('bf', 12)),
            updated_at = now()
        WHERE id = v_user_id;

        INSERT INTO studyu_recovery.attempt (user_id, attempt_id)
        VALUES (v_user_id, p_attempt_id);

        UPDATE public.user_recovery
        SET last_attempt_id = p_attempt_id, last_recovery_at = now()
        WHERE user_id = v_user_id;

        DELETE FROM auth.refresh_tokens WHERE user_id = v_user_id::text;
        DELETE FROM auth.sessions WHERE user_id = v_user_id;
    END IF;

    SELECT ss.id INTO v_subject_id
    FROM public.study_subject ss
    LEFT JOIN public.subject_progress sp ON sp.subject_id = ss.id
    WHERE ss.user_id = v_user_id AND NOT ss.is_deleted AND ss.started_at IS NOT NULL
    GROUP BY ss.id
    ORDER BY MAX(sp.completed_at) DESC NULLS LAST, ss.started_at DESC, ss.id DESC
    LIMIT 1;

    RETURN jsonb_build_object('success', true, 'email', v_email, 'subject_id', v_subject_id);
EXCEPTION WHEN OTHERS THEN
    -- Do not include arguments, passwords, recovery IDs, or SQLERRM in logs.
    RAISE LOG 'Participant recovery failed (SQLSTATE %)', SQLSTATE;
    RETURN jsonb_build_object('success', false, 'error', 'recovery_failed');
END;
$$;

REVOKE ALL ON FUNCTION public.recover_account_v2(uuid, uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.recover_account_v2(uuid, uuid, uuid) TO anon, authenticated;

-- Installed clients still expect a server-generated password. Each legacy
-- request starts a new attempt; the phrase remains reusable if a response is lost.
-- Do not persist the returned credential.
CREATE OR REPLACE FUNCTION public.recover_account(p_recovery_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    v_password uuid := gen_random_uuid();
    v_result jsonb;
BEGIN
    v_result := public.recover_account_v2(p_recovery_id, v_password, gen_random_uuid());
    IF (v_result->>'success')::boolean THEN
        RETURN v_result || jsonb_build_object('password', v_password::text);
    END IF;
    RETURN v_result;
END;
$$;
REVOKE ALL ON FUNCTION public.recover_account(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.recover_account(uuid) TO anon, authenticated;

-- Compatibility only. No pending credential or single-use phrase remains.
CREATE OR REPLACE FUNCTION public.confirm_recovered_account()
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
    END IF;
    RETURN true;
END;
$$;
REVOKE ALL ON FUNCTION public.confirm_recovered_account() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.confirm_recovered_account() TO authenticated;

CREATE OR REPLACE FUNCTION public.rotate_recovery_id()
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    v_user_id uuid := auth.uid();
    v_recovery_id uuid;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
    END IF;
    UPDATE public.user_recovery
    SET recovery_id = gen_random_uuid(), last_attempt_id = NULL
    WHERE user_id = v_user_id
    RETURNING recovery_id INTO v_recovery_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Recovery ID not found' USING ERRCODE = 'P0002';
    END IF;
    DELETE FROM studyu_recovery.attempt WHERE user_id = v_user_id;
    RETURN v_recovery_id;
END;
$$;
REVOKE ALL ON FUNCTION public.rotate_recovery_id() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rotate_recovery_id() TO authenticated;

-- Remove the legacy RLS policy, including on installations that applied the
-- July migration before its retrospective changes.
DROP POLICY IF EXISTS "Users can view their own recovery entry" ON public.user_recovery;
REVOKE ALL ON TABLE public.user_recovery FROM PUBLIC, anon, authenticated, service_role;
ALTER TABLE public.user_recovery DROP COLUMN IF EXISTS pending_password;

COMMENT ON FUNCTION public.recover_account(uuid) IS 'Legacy participant recovery without stored passwords.';
COMMENT ON FUNCTION public.confirm_recovered_account() IS 'Idempotent legacy compatibility acknowledgement.';
COMMIT;
