BEGIN;

SELECT plan(30);

SELECT tests.create_supabase_user('recovery_user', 'recovery_user@fake-studyu-email-domain.com');
SELECT tests.create_supabase_user('other_recovery_user', 'other@fake-studyu-email-domain.com');
INSERT INTO public.user_recovery (recovery_id, user_id)
VALUES ('00000000-0000-4000-8000-000000000001', tests.get_supabase_uid('recovery_user'));

SELECT hasnt_column('public', 'user_recovery', 'pending_password', 'no stored pending password');
SELECT ok(NOT has_table_privilege('authenticated', 'public.user_recovery', 'SELECT'), 'authenticated has no direct table read');
SELECT ok(NOT has_table_privilege('anon', 'public.user_recovery', 'SELECT'), 'anon has no direct table read');
SELECT ok(NOT has_table_privilege('service_role', 'public.user_recovery', 'SELECT'), 'service role has no direct table read');
SELECT ok(NOT has_function_privilege('anon', 'public.get_or_create_recovery()', 'EXECUTE'), 'anon cannot obtain a recovery phrase');
SELECT ok(NOT has_function_privilege('anon', 'public.rotate_recovery_id()', 'EXECUTE'), 'anon cannot rotate a recovery phrase');
SELECT ok(NOT has_function_privilege('anon', 'public.confirm_recovered_account()', 'EXECUTE'), 'anon cannot confirm recovery');

SELECT ok(
    NOT has_function_privilege('anon', 'studyu_recovery.has_current_session()', 'EXECUTE')
    AND NOT has_function_privilege('authenticated', 'studyu_recovery.has_current_session()', 'EXECUTE'),
    'API roles cannot execute the private session check'
);

INSERT INTO auth.sessions (id, user_id)
VALUES
    ('00000000-0000-4000-8000-000000000101', tests.get_supabase_uid('recovery_user')),
    ('00000000-0000-4000-8000-000000000102', tests.get_supabase_uid('other_recovery_user'));

SELECT tests.authenticate_as('recovery_user');
SELECT set_config(
    'tests.original_recovery_claims',
    (auth.jwt() || jsonb_build_object('session_id', '00000000-0000-4000-8000-000000000101'))::text,
    true
);
SELECT set_config('request.jwt.claims', current_setting('tests.original_recovery_claims'), true);
SELECT is(public.get_or_create_recovery()->>'recovery_id', '00000000-0000-4000-8000-000000000001', 'the original session can read its recovery phrase');

SELECT tests.clear_authentication();
SELECT set_config('tests.first_recovery', public.recover_account_v2(
    '00000000-0000-4000-8000-000000000001',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'
)::text, true);
SELECT ok((current_setting('tests.first_recovery')::jsonb->>'success')::boolean, 'new recovery succeeds');
SELECT ok(NOT (current_setting('tests.first_recovery')::jsonb ? 'password'), 'new RPC does not return a password');
SELECT set_config('role', 'postgres', true);
SELECT ok(
    NOT EXISTS (SELECT 1 FROM auth.sessions WHERE id = '00000000-0000-4000-8000-000000000101'),
    'recovery deletes the original session'
);

SELECT set_config('role', 'authenticated', true);
SELECT set_config('request.jwt.claims', current_setting('tests.original_recovery_claims'), true);
SELECT is(
    public.get_or_create_recovery(),
    '{"success": false, "error": "Not authenticated"}'::jsonb,
    'the revoked session cannot read or create a recovery phrase'
);
SELECT throws_ok(
    'SELECT public.rotate_recovery_id()', '42501', 'Not authenticated',
    'the revoked session cannot rotate the recovery phrase'
);
SELECT throws_ok(
    'SELECT public.confirm_recovered_account()', '42501', 'Not authenticated',
    'the revoked session cannot confirm recovery'
);

SELECT tests.authenticate_as('recovery_user');
SELECT is(public.get_or_create_recovery()->>'success', 'false', 'a missing session ID is rejected');
SELECT set_config('request.jwt.claims', (auth.jwt() || '{"session_id": "invalid"}'::jsonb)::text, true);
SELECT is(public.get_or_create_recovery()->>'success', 'false', 'a malformed session ID is rejected');
SELECT set_config('request.jwt.claims', (auth.jwt() || '{"session_id": "00000000-0000-4000-8000-000000000102"}'::jsonb)::text, true);
SELECT is(public.get_or_create_recovery()->>'success', 'false', 'a session for another account is rejected');
SELECT tests.authenticate_as('other_recovery_user');
SELECT set_config('request.jwt.claims', (auth.jwt() || '{"session_id": "00000000-0000-4000-8000-000000000102"}'::jsonb)::text, true);
SELECT is(public.get_or_create_recovery()->>'created', 'true', 'a current session can create a recovery phrase');

SELECT set_config('role', 'postgres', true);
SELECT set_config('tests.first_hash', (SELECT encrypted_password FROM auth.users WHERE id = tests.get_supabase_uid('recovery_user')), true);
SELECT tests.clear_authentication();
SELECT ok((public.recover_account_v2(
    '00000000-0000-4000-8000-000000000001',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'
)->>'success')::boolean, 'same attempt can be retried');
SELECT set_config('role', 'postgres', true);
SELECT is((SELECT encrypted_password::text FROM auth.users WHERE id = tests.get_supabase_uid('recovery_user')), current_setting('tests.first_hash'), 'retry does not reset password');
SELECT tests.clear_authentication();
SELECT is(public.recover_account_v2(
    '00000000-0000-4000-8000-000000000001',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'
)->>'error', 'recovery_restart_required', 'attempt ID cannot be reused with another password');
SELECT ok((public.recover_account_v2(
    '00000000-0000-4000-8000-000000000001',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'
)->>'success')::boolean, 'new attempt succeeds');
SELECT is(public.recover_account_v2(
    '00000000-0000-4000-8000-000000000001',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'
)->>'error', 'recovery_restart_required', 'superseded attempt cannot reset password');
SELECT ok((public.recover_account('00000000-0000-4000-8000-000000000001')->>'success')::boolean, 'installed clients can still recover');
SELECT set_config('role', 'postgres', true);
INSERT INTO auth.sessions (id, user_id)
VALUES ('00000000-0000-4000-8000-000000000103', tests.get_supabase_uid('recovery_user'));
SELECT tests.authenticate_as('recovery_user');
SELECT set_config('request.jwt.claims', (auth.jwt() || '{"session_id": "00000000-0000-4000-8000-000000000103"}'::jsonb)::text, true);
SELECT ok(public.confirm_recovered_account(), 'the new session can confirm recovery');
SELECT ok(public.confirm_recovered_account(), 'legacy confirmation is idempotent');
SELECT is(public.get_or_create_recovery()->>'recovery_id', '00000000-0000-4000-8000-000000000001', 'recovery phrase stays valid');
SELECT set_config('tests.rotated_id', public.rotate_recovery_id()::text, true);
SELECT isnt(current_setting('tests.rotated_id'), '00000000-0000-4000-8000-000000000001', 'explicit rotation replaces the phrase');
SELECT tests.clear_authentication();
SELECT is(public.recover_account('00000000-0000-4000-8000-000000000001')->>'success', 'false', 'old phrase cannot recover');
SELECT set_config('role', 'postgres', true);

SELECT * FROM finish();
ROLLBACK;
