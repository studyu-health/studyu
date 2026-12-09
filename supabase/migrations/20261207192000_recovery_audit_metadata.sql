BEGIN;

-- Audit metadata only. Never copy recovery phrases or credentials here.
CREATE TABLE studyu_recovery.audit_event (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES public."user"(id) ON DELETE CASCADE,
    event_type text NOT NULL CHECK (
        event_type IN ('phrase_created', 'phrase_rotated', 'credential_reset')
    ),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

ALTER TABLE studyu_recovery.audit_event ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE studyu_recovery.audit_event
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON SEQUENCE studyu_recovery.audit_event_id_seq
    FROM PUBLIC, anon, authenticated, service_role;

CREATE INDEX audit_event_user_created_idx
    ON studyu_recovery.audit_event (user_id, created_at);
CREATE INDEX audit_event_created_idx
    ON studyu_recovery.audit_event (created_at);

COMMENT ON TABLE studyu_recovery.audit_event IS
    'Restricted recovery lifecycle metadata. No recovery IDs, passwords, email addresses or tokens.';

CREATE FUNCTION studyu_recovery.record_audit_event()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO studyu_recovery.audit_event (user_id, event_type)
        VALUES (NEW.user_id, 'phrase_created');
        RETURN NEW;
    END IF;

    IF OLD.recovery_id IS DISTINCT FROM NEW.recovery_id THEN
        INSERT INTO studyu_recovery.audit_event (user_id, event_type)
        VALUES (NEW.user_id, 'phrase_rotated');
    END IF;

    IF NEW.last_attempt_id IS NOT NULL
       AND OLD.last_attempt_id IS DISTINCT FROM NEW.last_attempt_id THEN
        INSERT INTO studyu_recovery.audit_event (user_id, event_type)
        VALUES (NEW.user_id, 'credential_reset');
    END IF;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION studyu_recovery.record_audit_event()
    FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER record_recovery_audit_event
AFTER INSERT OR UPDATE OF recovery_id, last_attempt_id
ON public.user_recovery
FOR EACH ROW EXECUTE FUNCTION studyu_recovery.record_audit_event();

COMMIT;
