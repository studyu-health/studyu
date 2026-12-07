BEGIN;

SELECT plan(12);

SELECT tests.create_supabase_user(
    'recovery_audit_user', 'recovery-audit@fake-studyu-email-domain.com'
);

SELECT has_table('studyu_recovery', 'audit_event', 'audit events use the private schema');
SELECT ok(NOT has_table_privilege('anon', 'studyu_recovery.audit_event', 'SELECT'), 'anon cannot read audit events');
SELECT ok(NOT has_table_privilege('authenticated', 'studyu_recovery.audit_event', 'SELECT'), 'authenticated cannot read audit events');
SELECT ok(NOT has_table_privilege('service_role', 'studyu_recovery.audit_event', 'SELECT'), 'service role cannot read audit events directly');
SELECT is(
    (SELECT array_agg(column_name::text ORDER BY ordinal_position)
     FROM information_schema.columns
     WHERE table_schema = 'studyu_recovery' AND table_name = 'audit_event'),
    ARRAY['id', 'user_id', 'event_type', 'created_at']::text[],
    'audit events contain only approved metadata'
);

INSERT INTO public.user_recovery (recovery_id, user_id)
VALUES ('00000000-0000-4000-8000-000000000101', tests.get_supabase_uid('recovery_audit_user'));

SELECT is(
    (SELECT count(*) FROM studyu_recovery.audit_event
     WHERE user_id = tests.get_supabase_uid('recovery_audit_user') AND event_type = 'phrase_created'),
    1::bigint, 'phrase creation recorded'
);

UPDATE public.user_recovery
SET last_attempt_id = '00000000-0000-4000-8000-000000000102'
WHERE user_id = tests.get_supabase_uid('recovery_audit_user');

SELECT is(
    (SELECT count(*) FROM studyu_recovery.audit_event
     WHERE user_id = tests.get_supabase_uid('recovery_audit_user') AND event_type = 'credential_reset'),
    1::bigint, 'new credential attempt recorded'
);

UPDATE public.user_recovery SET last_attempt_id = last_attempt_id
WHERE user_id = tests.get_supabase_uid('recovery_audit_user');

SELECT is(
    (SELECT count(*) FROM studyu_recovery.audit_event
     WHERE user_id = tests.get_supabase_uid('recovery_audit_user') AND event_type = 'credential_reset'),
    1::bigint, 'unchanged attempt does not duplicate audit events'
);

UPDATE public.user_recovery
SET recovery_id = '00000000-0000-4000-8000-000000000103', last_attempt_id = NULL
WHERE user_id = tests.get_supabase_uid('recovery_audit_user');

SELECT is(
    (SELECT count(*) FROM studyu_recovery.audit_event
     WHERE user_id = tests.get_supabase_uid('recovery_audit_user') AND event_type = 'phrase_rotated'),
    1::bigint, 'phrase rotation recorded'
);
SELECT is(
    (SELECT count(*) FROM studyu_recovery.audit_event
     WHERE user_id = tests.get_supabase_uid('recovery_audit_user')),
    3::bigint, 'rotation does not record another credential reset'
);

SELECT ok(NOT has_function_privilege('authenticated', 'studyu_recovery.record_audit_event()', 'EXECUTE'), 'audit trigger is not a client RPC');

DELETE FROM public."user" WHERE id = tests.get_supabase_uid('recovery_audit_user');

SELECT is(
    (SELECT count(*) FROM studyu_recovery.audit_event
     WHERE user_id = tests.get_supabase_uid('recovery_audit_user')),
    0::bigint, 'account deletion removes associated recovery audit metadata'
);

SELECT * FROM finish();
ROLLBACK;
