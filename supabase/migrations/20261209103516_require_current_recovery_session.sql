BEGIN;

CREATE FUNCTION studyu_recovery.has_current_session()
RETURNS boolean
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
    v_session_id uuid;
BEGIN
    v_session_id := (auth.jwt()->>'session_id')::uuid;
    RETURN EXISTS (
        SELECT 1
        FROM auth.sessions
        WHERE id = v_session_id AND user_id = auth.uid()
    );
EXCEPTION WHEN invalid_text_representation THEN
    RETURN false;
END;
$$;

REVOKE ALL ON FUNCTION studyu_recovery.has_current_session()
FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.get_or_create_recovery()
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    v_user_id uuid := auth.uid();
    v_recovery_id uuid;
    v_created boolean := false;
BEGIN
    -- Read the phrase before checking whether recovery revoked the session.
    SELECT recovery_id INTO v_recovery_id
    FROM public.user_recovery
    WHERE user_id = v_user_id;

    IF NOT studyu_recovery.has_current_session() THEN
        RETURN jsonb_build_object('success', false, 'error', 'Not authenticated');
    END IF;

    IF v_recovery_id IS NULL THEN
        INSERT INTO public.user_recovery (user_id)
        VALUES (v_user_id)
        ON CONFLICT (user_id) DO UPDATE SET user_id = EXCLUDED.user_id
        RETURNING recovery_id INTO v_recovery_id;
        v_created := true;
    END IF;

    RETURN jsonb_build_object(
        'success', true, 'recovery_id', v_recovery_id, 'created', v_created
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.rotate_recovery_id()
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
    v_user_id uuid := auth.uid();
    v_recovery_id uuid;
BEGIN
    -- Check the session after any concurrent recovery releases this row.
    PERFORM 1 FROM public.user_recovery WHERE user_id = v_user_id FOR UPDATE;

    IF NOT studyu_recovery.has_current_session() THEN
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

CREATE OR REPLACE FUNCTION public.confirm_recovered_account()
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
    IF NOT studyu_recovery.has_current_session() THEN
        RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
    END IF;
    RETURN true;
END;
$$;

COMMIT;
