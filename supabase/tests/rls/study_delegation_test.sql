BEGIN;
SELECT no_plan();

SELECT tests.create_supabase_user('delegation_owner');
SELECT tests.create_supabase_user('delegation_invites');
SELECT tests.create_supabase_user('delegation_monitor');
SELECT tests.create_supabase_user('delegation_both');
SELECT tests.create_supabase_user('delegation_none');
SELECT tests.create_supabase_user('delegation_participant');

INSERT INTO public.study (
  id, user_id, title, description, contact, icon_name, status, questionnaire,
  eligibility_criteria, observations, interventions, consent, schedule,
  report_specification, results
)
SELECT id::uuid, tests.get_supabase_uid('delegation_owner'), 'Delegation',
  '', '{}', 'accountHeart', 'running', '[]', '[]', '[]', '[]', '[]', '{}', '{}', '[{"private":true}]'
FROM (VALUES
  ('d1000000-0000-4000-8000-000000000001'),
  ('d1000000-0000-4000-8000-000000000002')
) AS fixture(id);

INSERT INTO public.study_invite (code, study_id, preselected_intervention_ids)
VALUES
  ('delegation-used', 'd1000000-0000-4000-8000-000000000001', ARRAY['A', 'B']),
  ('delegation-unused', 'd1000000-0000-4000-8000-000000000001', NULL),
  ('delegation-outside', 'd1000000-0000-4000-8000-000000000002', NULL);

INSERT INTO public.study_subject (id, study_id, user_id, invite_code, selected_intervention_ids, started_at)
VALUES (
  'd2000000-0000-4000-8000-000000000001', 'd1000000-0000-4000-8000-000000000001',
  tests.get_supabase_uid('delegation_participant'), 'delegation-used', ARRAY['A', 'B'],
  '2026-10-01 10:00:00+00'
);
INSERT INTO public.subject_progress (subject_id, task_id, intervention_id, result_type, result, completed_at)
VALUES ('d2000000-0000-4000-8000-000000000001', 'sample', 'A', 'bool', '{"result":true}', '2026-10-02 12:00:00+00');

INSERT INTO public.study_membership (study_id, account_id, role, manage_invites, monitor_progress)
SELECT 'd1000000-0000-4000-8000-000000000001', tests.get_supabase_uid(account), role, invites, monitor
FROM (VALUES
  ('delegation_invites', 'viewer', true, false),
  ('delegation_monitor', 'editor', false, true),
  ('delegation_both', 'viewer', true, true),
  ('delegation_none', 'editor', false, false)
) AS fixture(account, role, invites, monitor);

SELECT tests.authenticate_as('delegation_none');
SELECT throws_ok(
  $$SELECT public.list_delegated_study_invites('d1000000-0000-4000-8000-000000000001')$$,
  '42501', 'Invite management access is required', 'Editor role alone cannot list codes'
);
SELECT throws_ok(
  $$SELECT public.list_delegated_study_progress('d1000000-0000-4000-8000-000000000001')$$,
  '42501', 'Progress monitoring access is required', 'Editor role alone cannot monitor'
);

SELECT tests.authenticate_as('delegation_invites');
SELECT results_eq(
  $$SELECT * FROM public.list_delegated_study_invites('d1000000-0000-4000-8000-000000000001')$$,
  $$VALUES ('delegation-unused'::text, false), ('delegation-used'::text, true)$$,
  'Invite-only access returns codes and redemption flags'
);
SELECT is(
  public.count_delegated_study_invites('d1000000-0000-4000-8000-000000000001', ' -USED '),
  1, 'Invite search counts matching codes'
);
SELECT results_eq(
  $$SELECT * FROM public.list_delegated_study_invites(
    'd1000000-0000-4000-8000-000000000001', 0, 1, ' DELEGATION- ', true, false)$$,
  $$VALUES ('delegation-used'::text, true)$$,
  'Invite search sorts by redemption status before paging'
);
SELECT results_eq(
  $$SELECT * FROM public.list_delegated_study_invites(
    'd1000000-0000-4000-8000-000000000001', 1, 1, 'delegation-', true, false)$$,
  $$VALUES ('delegation-unused'::text, false)$$,
  'The next invite page contains the remaining code'
);
SELECT lives_ok(
  $$SELECT public.create_delegated_study_invite('d1000000-0000-4000-8000-000000000001')$$,
  'Invite manager can generate a code'
);
SELECT throws_ok(
  $$SELECT public.list_delegated_study_progress('d1000000-0000-4000-8000-000000000001')$$,
  '42501', 'Progress monitoring access is required', 'Invite manager cannot monitor'
);
SELECT is(
  public.get_study_record_from_invite('delegation-used')->'results', '[]'::jsonb,
  'A code does not expose private study results'
);
SELECT is(count(*)::int, 0, 'Invite manager cannot select the invite table')
FROM public.study_invite WHERE study_id = 'd1000000-0000-4000-8000-000000000001';
SELECT throws_ok(
  $$INSERT INTO public.study_invite(code, study_id, preselected_intervention_ids)
    VALUES ('delegate-direct', 'd1000000-0000-4000-8000-000000000001', ARRAY['A'])$$,
  '42501', 'new row violates row-level security policy for table "study_invite"',
  'Invite manager cannot set intervention preselection through the table'
);
SELECT throws_ok(
  $$SELECT public.create_delegated_study_invite('d1000000-0000-4000-8000-000000000002')$$,
  '42501', 'Invite management access is required', 'Invite permission is study-specific'
);
SELECT is(
  public.revoke_delegated_study_invite('d1000000-0000-4000-8000-000000000001', 'delegation-outside'),
  false, 'Revocation rejects a code from another study'
);

SELECT is(
  public.create_delegated_study_invite('d1000000-0000-4000-8000-000000000001', ' New-Code '),
  'new-code', 'An invite manager can enter a custom code'
);
SELECT throws_ok(
  $$SELECT public.create_delegated_study_invite(
    'd1000000-0000-4000-8000-000000000001', 'new-code')$$,
  '23505', NULL, 'An invite manager cannot overwrite an existing code'
);
SELECT throws_ok(
  $$SELECT public.create_delegated_study_invite(
    'd1000000-0000-4000-8000-000000000001', 'short')$$,
  '22023', 'Invite codes must have 8 to 24 characters', 'Custom codes must meet the length limits'
);
SELECT is(
  public.revoke_delegated_study_invite('d1000000-0000-4000-8000-000000000001', 'new-code'),
  true, 'An invite manager can revoke the custom code'
);

SELECT tests.authenticate_as('delegation_monitor');
SELECT throws_ok(
  $$SELECT public.count_delegated_study_invites('d1000000-0000-4000-8000-000000000001')$$,
  '42501', 'Invite management access is required', 'Monitor cannot count codes'
);
SELECT ok(
  participant_label ~ '^[0-9a-f]{16}$'
    AND participant_label <> 'd2000000-0000-4000-8000-000000000001'
    AND enrollment_date = '2026-10-01'
    AND latest_activity_date = '2026-10-02'
    AND completed_tasks = 1,
  'Monitoring returns a study label, dates, and completion count'
)
FROM public.list_delegated_study_progress('d1000000-0000-4000-8000-000000000001');
SELECT throws_ok(
  $$SELECT public.list_delegated_study_invites('d1000000-0000-4000-8000-000000000001')$$,
  '42501', 'Invite management access is required', 'Monitor cannot list codes'
);
SELECT throws_ok(
  $$SELECT public.list_delegated_study_progress('d1000000-0000-4000-8000-000000000002')$$,
  '42501', 'Progress monitoring access is required', 'Monitor permission is study-specific'
);
SELECT is(count(*)::int, 0, 'Monitor cannot read the participant record')
FROM public.study_subject WHERE id = 'd2000000-0000-4000-8000-000000000001';
SELECT is(count(*)::int, 0, 'Monitor cannot read private raw answers')
FROM public.subject_progress WHERE subject_id = 'd2000000-0000-4000-8000-000000000001';
SELECT is(count(*)::int, 0, 'Monitor cannot read private export rows')
FROM public.study_progress_export WHERE study_id = 'd1000000-0000-4000-8000-000000000001';
WITH changed AS (
  UPDATE public.study_subject SET is_deleted = true
  WHERE id = 'd2000000-0000-4000-8000-000000000001' RETURNING 1
)
SELECT is(count(*)::int, 0, 'Monitor cannot edit participant records') FROM changed;

SELECT tests.authenticate_as('delegation_both');
SELECT is(count(*)::int, 3, 'Both flags permit listing invites')
FROM public.list_delegated_study_invites('d1000000-0000-4000-8000-000000000001');
SELECT is(count(*)::int, 1, 'Both flags permit monitoring')
FROM public.list_delegated_study_progress('d1000000-0000-4000-8000-000000000001');
SELECT throws_ok(
  $$SELECT public.revoke_delegated_study_invite('d1000000-0000-4000-8000-000000000001')$$,
  '42501', 'Owner access is required to revoke all codes', 'Only an owner can revoke all codes'
);
SELECT is(
  public.revoke_delegated_study_invite('d1000000-0000-4000-8000-000000000001', 'delegation-used'),
  true, 'Delegate can revoke a used code'
);
SELECT is(
  public.get_study_record_from_invite('delegation-used'), NULL::jsonb,
  'Revoked code no longer resolves'
);

SELECT tests.authenticate_as('delegation_participant');
SELECT is(count(*)::int, 1, 'Revocation preserves the participant record')
FROM public.study_subject
WHERE id = 'd2000000-0000-4000-8000-000000000001' AND invite_code = 'delegation-used';
WITH changed AS (
  UPDATE public.study_subject SET invite_code = 'delegation-used'
  WHERE id = 'd2000000-0000-4000-8000-000000000001'
  RETURNING 1
)
SELECT is(count(*)::int, 1, 'An enrolled participant can save with the revoked code') FROM changed;
SELECT is(count(*)::int, 1, 'The participant can still read their own progress')
FROM public.subject_progress WHERE subject_id = 'd2000000-0000-4000-8000-000000000001';

SELECT tests.authenticate_as('delegation_owner');
SELECT is(count(*)::int, 0, 'Revoked codes are hidden from the owner invite list')
FROM public.study_invite WHERE code = 'delegation-used';
SELECT is(
  public.revoke_delegated_study_invite('d1000000-0000-4000-8000-000000000001'),
  true, 'Owner can revoke all active codes'
);
UPDATE public.study_membership SET manage_invites = false, monitor_progress = false
WHERE study_id = 'd1000000-0000-4000-8000-000000000001'
  AND account_id = tests.get_supabase_uid('delegation_both');

SELECT tests.authenticate_as('delegation_both');
SELECT throws_ok(
  $$SELECT public.revoke_delegated_study_invite('d1000000-0000-4000-8000-000000000001', 'delegation-unused')$$,
  '42501', 'Invite management access is required', 'Revoked switch blocks invite writes'
);
SELECT throws_ok(
  $$SELECT public.list_delegated_study_progress('d1000000-0000-4000-8000-000000000001')$$,
  '42501', 'Progress monitoring access is required', 'Revoked switch blocks monitoring'
);

SELECT * FROM finish();
ROLLBACK;
