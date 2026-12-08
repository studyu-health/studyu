BEGIN;
SELECT no_plan();

SELECT tests.create_supabase_user('mail_owner', 'owner@example.test');
SELECT tests.create_supabase_user('mail_recipient', 'recipient@example.test');
SELECT tests.create_supabase_user('mail_wrong', 'wrong@example.test');
SELECT tests.create_supabase_user('mail_participant', 'id@fake-studyu-email-domain.com');

UPDATE auth.users SET encrypted_password = 'test-hash'
WHERE raw_user_meta_data->>'test_identifier' LIKE 'mail_%';
INSERT INTO auth.sessions (id, user_id, created_at)
VALUES ('a1000000-0000-4000-8000-000000000003', tests.get_supabase_uid('mail_recipient'), now());

INSERT INTO public.study (
  id, user_id, title, description, contact, icon_name, questionnaire,
  eligibility_criteria, observations, interventions, consent, schedule, report_specification, results
) VALUES ('a1000000-0000-4000-8000-000000000001', tests.get_supabase_uid('mail_owner'),
  'Invitation study', '', '{}', 'accountHeart', '[]', '[]', '[]', '[]', '[]',
  '{"phaseDuration":7,"numberOfCycles":1,"includeBaseline":false}', '{}', '[]');

CREATE FUNCTION pg_temp.action(who text, operation text, args jsonb DEFAULT '{}', session_id uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE sql AS $$
  SELECT public.designer_email_action(tests.get_supabase_uid(who),
    coalesce(session_id, tests.get_supabase_uid(who)), operation, args);
$$;

CREATE FUNCTION pg_temp.send_args(email text, token text)
RETURNS jsonb LANGUAGE sql AS $$
  SELECT jsonb_build_object('study_id', 'a1000000-0000-4000-8000-000000000001',
    'email', email, 'role', 'editor', 'manage_invites', true, 'monitor_progress', true,
    'token_hash', repeat(token, 64));
$$;

SELECT tests.authenticate_as('mail_owner');
SELECT throws_ok(
  $$SELECT pg_temp.action('mail_owner', 'inbox')$$,
  '42501', 'permission denied for function designer_email_action', 'Clients cannot execute the service RPC'
);
RESET ROLE;
SELECT throws_ok(
  $$SELECT pg_temp.action('mail_wrong', 'invite_send', pg_temp.send_args('recipient@example.test', '1'))$$,
  '42501', 'Study owner access is required', 'Only the owner can send invitations'
);

SELECT is(pg_temp.action('mail_owner', 'invite_send', pg_temp.send_args(' Recipient@Example.Test ', '1'))->>'to',
  'recipient@example.test', 'Send persists the normalized recipient address');
SELECT is(pg_temp.action('mail_owner', 'invite_send', pg_temp.send_args('missing@example.test', '2'))->>'to',
  'missing@example.test', 'An address without an account gets the same dispatch');
SELECT is(count(*)::int, 0, 'Sending creates no active membership') FROM public.study_membership
WHERE study_id = 'a1000000-0000-4000-8000-000000000001';
SELECT is(pg_temp.action('mail_recipient', 'inbox'),
  '{"eligible":true,"verified":false,"invitations":[]}'::jsonb, 'A legacy account starts without proof');
SELECT is(pg_temp.action('mail_wrong', 'verification_first', jsonb_build_object('token_hash', repeat('8', 64)))->>'to',
  'wrong@example.test', 'The first Designer sign-in requests verification');
SELECT is(pg_temp.action('mail_wrong', 'verification_first', jsonb_build_object('token_hash', repeat('9', 64))),
  '{}'::jsonb, 'A repeated first-login request sends no email');
SELECT is(pg_temp.action('mail_wrong', 'verification_confirm', jsonb_build_object('token_hash', repeat('9', 64))),
  NULL::jsonb, 'A skipped first-login request cannot replace the verification token');
SELECT is(pg_temp.action('mail_wrong', 'verification_confirm', jsonb_build_object('token_hash', repeat('8', 64)))->>'verified',
  'true', 'The authenticated account can confirm the original token');
SELECT is(pg_temp.action('mail_participant', 'verification_first', jsonb_build_object('token_hash', repeat('3', 64))),
  '{}'::jsonb, 'Do not mail generated participant addresses');
SELECT is(pg_temp.action('mail_wrong', 'invite_preview', jsonb_build_object('token_hash', repeat('1', 64))),
  NULL::jsonb, 'A forwarded link returns no preview for another account');
SELECT is(pg_temp.action('mail_wrong', 'invite_accept', jsonb_build_object('token_hash', repeat('1', 64))),
  NULL::jsonb, 'A forwarded link cannot grant access to another account');
SELECT is(pg_temp.action('mail_recipient', 'invite_preview', jsonb_build_object('token_hash', repeat('1', 64)))->>'title',
  'Invitation study', 'The recipient can preview the offer with the email link');
SELECT is(pg_temp.action('mail_recipient', 'inbox')->>'verified', 'false', 'A preview cannot verify the address');
SELECT is(pg_temp.action('mail_recipient', 'invite_accept', jsonb_build_object('token_hash', repeat('1', 64)))->>'study_id',
  'a1000000-0000-4000-8000-000000000001', 'Acceptance grants the study');
SELECT results_eq(
  $$SELECT role, manage_invites, monitor_progress FROM public.study_membership
    WHERE study_id = 'a1000000-0000-4000-8000-000000000001' AND account_id = tests.get_supabase_uid('mail_recipient')$$,
  $$VALUES ('editor'::text, true, true)$$,
  'Acceptance stores the offered permissions on the account UUID'
);
SELECT is(pg_temp.action('mail_recipient', 'inbox')->>'verified', 'true', 'Acceptance records proof');
SELECT is(pg_temp.action('mail_recipient', 'invite_accept', jsonb_build_object('token_hash', repeat('1', 64)))->>'study_id',
  'a1000000-0000-4000-8000-000000000001', 'Repeated acceptance opens the existing membership');
DELETE FROM public.study_membership WHERE account_id = tests.get_supabase_uid('mail_recipient');
SELECT is(pg_temp.action('mail_recipient', 'invite_accept', jsonb_build_object('token_hash', repeat('1', 64))),
  NULL::jsonb, 'Repeated acceptance cannot restore revoked access');

SELECT pg_temp.action('mail_owner', 'invite_send', pg_temp.send_args('recipient@example.test', '3'));
SELECT is(jsonb_array_length(pg_temp.action('mail_recipient', 'inbox')->'invitations'), 1, 'Verified inbox lists the pending invitation');
UPDATE private.study_sharing_invitation SET expires_at = now() - interval '1 second', sent_at = now() - interval '2 minutes'
WHERE token_hash = decode(repeat('3', 64), 'hex');
SELECT is(pg_temp.action('mail_recipient', 'invite_accept', jsonb_build_object('token_hash', repeat('3', 64))),
  NULL::jsonb, 'An expired invitation cannot be accepted');
SELECT is(jsonb_array_length(pg_temp.action('mail_recipient', 'inbox')->'invitations'), 0, 'Expired invitations leave the inbox');
SELECT pg_temp.action('mail_owner', 'invite_resend', jsonb_build_object('study_id', study_id, 'id', id, 'token_hash', repeat('4', 64)))
FROM private.study_sharing_invitation WHERE token_hash = decode(repeat('3', 64), 'hex');
SELECT pg_temp.action('mail_owner', 'invite_cancel', jsonb_build_object('study_id', study_id, 'id', id))
FROM private.study_sharing_invitation WHERE token_hash = decode(repeat('4', 64), 'hex');
SELECT is(pg_temp.action('mail_recipient', 'invite_accept', jsonb_build_object('token_hash', repeat('4', 64))),
  NULL::jsonb, 'A cancelled invitation cannot be accepted');
SELECT pg_temp.action('mail_owner', 'invite_send', pg_temp.send_args('recipient@example.test', '5'));
SELECT is(pg_temp.action('mail_recipient', 'invite_decline', jsonb_build_object('id', id))->>'declined', 'true',
  'A verified recipient can decline from the dashboard')
FROM private.study_sharing_invitation WHERE token_hash = decode(repeat('5', 64), 'hex');
SELECT is(jsonb_array_length(pg_temp.action('mail_recipient', 'inbox')->'invitations'), 0, 'A declined invitation leaves the inbox');

SELECT throws_ok(
  $$UPDATE auth.users SET email_change = 'new@example.test' WHERE id = tests.get_supabase_uid('mail_recipient')$$,
  '42501', 'Use Designer to request an email change', 'Auth cannot issue a native email change request'
);
SELECT throws_ok(
  $$UPDATE auth.users SET email = 'new@example.test' WHERE id = tests.get_supabase_uid('mail_recipient')$$,
  '42501', 'Email change requires password and inbox proof', 'Auth cannot change the address directly'
);
SELECT throws_ok(
  $$SELECT pg_temp.action('mail_recipient', 'change_request', jsonb_build_object('password_session', tests.get_supabase_uid('mail_recipient'), 'email', 'new@example.test', 'token_hash', repeat('6', 64)))$$,
  '42501', 'Check the current password again', 'The current session cannot serve as password proof'
);
SELECT is(pg_temp.action('mail_recipient', 'change_request', jsonb_build_object('password_session', 'a1000000-0000-4000-8000-000000000003', 'email', 'new@example.test', 'token_hash', repeat('6', 64)))->>'to',
  'new@example.test', 'The change request emails only the new address');
SELECT is((SELECT email FROM auth.users WHERE id = tests.get_supabase_uid('mail_recipient')),
  'recipient@example.test', 'The old address remains current until confirmation');
SELECT throws_ok(
  $$UPDATE auth.users SET email = 'new@example.test' WHERE id = tests.get_supabase_uid('mail_recipient')$$,
  '42501', 'Email change requires password and inbox proof', 'Password proof alone cannot change the address'
);
SELECT is(pg_temp.action('mail_wrong', 'change_confirm', jsonb_build_object('token_hash', repeat('6', 64))),
  NULL::jsonb, 'Another account cannot confirm the address change');
SELECT is(pg_temp.action('mail_recipient', 'change_confirm', jsonb_build_object('token_hash', repeat('6', 64)))->>'new_email',
  'new@example.test', 'Authenticated link confirmation authorizes the exact address');
UPDATE auth.users SET recovery_token = 'old-recovery-token', recovery_sent_at = now()
WHERE id = tests.get_supabase_uid('mail_recipient');
UPDATE auth.users SET email = 'new@example.test' WHERE id = tests.get_supabase_uid('mail_recipient');
SELECT is((SELECT recovery_token FROM auth.users WHERE id = tests.get_supabase_uid('mail_recipient')),
  '', 'Changing the address clears a recovery token sent to the old inbox');
SELECT is(pg_temp.action('mail_recipient', 'inbox')->>'verified', 'true', 'The Auth update records proof');
SELECT results_eq(
  $$SELECT email FROM private.designer_email_proof WHERE account_id = tests.get_supabase_uid('mail_recipient')$$,
  $$VALUES ('new@example.test'::text)$$, 'The Auth update removes proof for the old address'
);
SELECT is(pg_temp.action('mail_recipient', 'change_confirm', jsonb_build_object('token_hash', repeat('6', 64)))->>'changed',
  'true', 'Repeating confirmation reports the completed change');

SELECT pg_temp.action('mail_owner', 'invite_send', pg_temp.send_args('new@example.test', '7'));
DELETE FROM auth.sessions WHERE id = tests.get_supabase_uid('mail_recipient');
SELECT throws_ok(
  $$SELECT pg_temp.action('mail_recipient', 'invite_accept', jsonb_build_object('token_hash', repeat('7', 64)))$$,
  '42501', 'Sign in again', 'A session revoked by password recovery cannot accept a new invitation'
);
SELECT is(count(*)::int, 0, 'The rejected session creates no membership') FROM public.study_membership
WHERE study_id = 'a1000000-0000-4000-8000-000000000001';

SELECT is(pg_temp.action('mail_recipient', 'invite_accept', jsonb_build_object('token_hash', repeat('7', 64)),
  'a1000000-0000-4000-8000-000000000003')->>'study_id', 'a1000000-0000-4000-8000-000000000001',
  'A live session can accept the invitation');
SELECT tests.authenticate_as('mail_recipient');
SELECT is(public.get_shared_study_design('a1000000-0000-4000-8000-000000000001'), NULL::jsonb,
  'The revoked JWT cannot read a study shared with the account');
SELECT is(count(*)::int, 0, 'The revoked JWT cannot list the new membership') FROM public.study_membership
WHERE study_id = 'a1000000-0000-4000-8000-000000000001';
SELECT is(count(*)::int, 0, 'The revoked JWT cannot list the shared dashboard card') FROM public.designer_study_cards
WHERE id = 'a1000000-0000-4000-8000-000000000001';
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
