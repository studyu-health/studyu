BEGIN;
SELECT no_plan();

SELECT tests.create_supabase_user('activity_owner');
SELECT tests.create_supabase_user('activity_alice', 'activity-alice@example.test');
SELECT tests.create_supabase_user('activity_bob');
SELECT tests.create_supabase_user('activity_former');
SELECT tests.create_supabase_user('activity_outsider');

INSERT INTO public.study (
  id, user_id, title, description, contact, icon_name, status, questionnaire,
  eligibility_criteria, observations, interventions, consent, schedule, report_specification, results
) VALUES (
  'a1000000-0000-4000-8000-000000000001', tests.get_supabase_uid('activity_owner'),
  'Private collaboration study', '', '{}', 'accountHeart', 'running',
  '[]', '[]', '[]', '[{"id":"A"},{"id":"B"}]', '[]', '{}', '{}', '[]'
);

SELECT tests.authenticate_as('activity_owner');
SELECT ok(public.grant_study_access_by_email(
  'a1000000-0000-4000-8000-000000000001', 'activity-alice@example.test', 'viewer', true, false
), 'Email grant succeeds');

INSERT INTO public.study_membership (study_id, account_id, role)
SELECT 'a1000000-0000-4000-8000-000000000001', tests.get_supabase_uid(who), 'viewer'
FROM (VALUES ('activity_bob'), ('activity_former')) AS accounts(who);

UPDATE public.study_membership SET role = 'editor', monitor_progress = true
WHERE study_id = 'a1000000-0000-4000-8000-000000000001'
  AND account_id = tests.get_supabase_uid('activity_alice');
UPDATE public.study_membership SET role = role
WHERE study_id = 'a1000000-0000-4000-8000-000000000001';
DELETE FROM public.study_membership WHERE study_id = 'a1000000-0000-4000-8000-000000000001'
  AND account_id = tests.get_supabase_uid('activity_former');

SELECT throws_ok(
  $$INSERT INTO public.study_membership (study_id, account_id, role)
    VALUES ('a1000000-0000-4000-8000-000000000001', tests.get_supabase_uid('activity_bob'), 'viewer')$$,
  '23505', NULL, 'A duplicate grant fails'
);
SAVEPOINT undo_grant;
INSERT INTO public.study_membership (study_id, account_id, role)
VALUES ('a1000000-0000-4000-8000-000000000001', tests.get_supabase_uid('activity_outsider'), 'viewer');
ROLLBACK TO SAVEPOINT undo_grant;

INSERT INTO public.study_invite (code, study_id)
VALUES ('private-owner-code', 'a1000000-0000-4000-8000-000000000001');
UPDATE public.study_invite SET preselected_intervention_ids = ARRAY['A', 'B']
WHERE code = 'private-owner-code';
UPDATE public.study_invite SET preselected_intervention_ids = ARRAY['A', 'B']
WHERE code = 'private-owner-code';
DELETE FROM public.study_invite WHERE code = 'private-owner-code';

SELECT tests.authenticate_as('activity_alice');
SELECT public.save_delegated_study_invite('a1000000-0000-4000-8000-000000000001', 'private-delegate-code');
SELECT public.save_delegated_study_invite(
  'a1000000-0000-4000-8000-000000000001', 'private-delegate-code', ARRAY['B', 'A'], true
);
SELECT public.revoke_delegated_study_invite('a1000000-0000-4000-8000-000000000001', 'private-delegate-code');
SELECT is(public.revoke_delegated_study_invite(
  'a1000000-0000-4000-8000-000000000001', 'private-delegate-code'
), false, 'A second invite revocation changes no row');

SELECT results_eq(
  $$SELECT e->>'kind' FROM jsonb_array_elements(
      public.list_collaboration_activity('a1000000-0000-4000-8000-000000000001')) e$$,
  $$VALUES ('invite_revoked'), ('invite_preselection_changed'), ('invite_created'),
    ('access_changed'), ('access_granted')$$,
  'Alice sees her own access changes and actions only'
);
SELECT is((public.get_collaboration_inbox()->>'unread_count')::int, 2, 'Recruit changes produce no notice');
SELECT is(public.get_collaboration_inbox() #>> '{notices,0,study_title}',
  'Private collaboration study', 'A current member receives the study title');

SELECT tests.authenticate_as('activity_bob');
SELECT is(jsonb_array_length(public.list_collaboration_activity('a1000000-0000-4000-8000-000000000001')),
  1, 'Bob sees only his grant');
SELECT set_config('test.bob_notice_id', public.get_collaboration_inbox() #>> '{notices,0,id}', true);
SELECT tests.authenticate_as('activity_alice');
SELECT public.read_collaboration_notices(current_setting('test.bob_notice_id')::bigint);
SELECT public.read_collaboration_notices((public.get_collaboration_inbox() #>> '{notices,0,id}')::bigint);
SELECT is((public.get_collaboration_inbox()->>'unread_count')::int, 1, 'Alice can mark one notice');
SELECT public.read_collaboration_notices();
SELECT is((public.get_collaboration_inbox()->>'unread_count')::int, 0, 'Alice can mark all her notices');
SELECT tests.authenticate_as('activity_bob');
SELECT is((public.get_collaboration_inbox()->>'unread_count')::int, 1, 'Alice cannot mark Bob’s notice');

SELECT tests.authenticate_as('activity_former');
SELECT results_eq(
  $$SELECT e->>'kind', e->>'actor_id', e->>'before_values', e->>'after_values'
    FROM jsonb_array_elements(public.list_collaboration_activity('a1000000-0000-4000-8000-000000000001')) e$$,
  $$VALUES ('access_revoked', NULL::text, NULL::text, NULL::text),
           ('access_granted', NULL::text, NULL::text, NULL::text)$$,
  'A former collaborator sees minimal history of their own access'
);
SELECT is(public.get_collaboration_inbox() #>> '{notices,0,kind}', 'access_revoked', 'Revocation notice survives');
SELECT is(public.get_collaboration_inbox() #>> '{notices,0,study_title}', NULL::text, 'Revocation hides the title');
SELECT is(public.get_collaboration_inbox() #>> '{notices,0,study_id}', NULL::text, 'Revocation hides the link');
SELECT is(public.get_collaboration_inbox() #>> '{notices,1,study_id}', NULL::text, 'Older notices also hide the link');

SELECT tests.authenticate_as('activity_outsider');
SELECT is(public.list_collaboration_activity('a1000000-0000-4000-8000-000000000001'),
  '[]'::jsonb, 'Unrelated accounts see no study history');
SELECT is(public.get_collaboration_inbox()->'notices', '[]'::jsonb, 'Rollback leaves no inbox notice');

SELECT tests.authenticate_as('activity_owner');
SELECT is(jsonb_array_length(public.list_collaboration_activity('a1000000-0000-4000-8000-000000000001')),
  11, 'The audit excludes rolled-back, failed, and unchanged writes and survives read-state updates');
SELECT ok(NOT EXISTS (
  SELECT 1 FROM jsonb_array_elements(public.list_collaboration_activity('a1000000-0000-4000-8000-000000000001')) e
  WHERE e::text LIKE '%private-owner-code%' OR e::text LIKE '%private-delegate-code%'
    OR e::text LIKE '%activity-alice@example.test%'
), 'Activity omits invite codes and email addresses');
SELECT is(
  public.list_collaboration_activity('a1000000-0000-4000-8000-000000000001', NULL, 1) #>> '{0,actor_id}',
  tests.get_supabase_uid('activity_alice')::text, 'The delegated event records the signed-in actor'
);
SELECT is(
  public.list_collaboration_activity('a1000000-0000-4000-8000-000000000001',
    (public.list_collaboration_activity('a1000000-0000-4000-8000-000000000001') #>> '{1,id}')::bigint, 1) #>> '{0,kind}',
  'invite_created', 'The cursor excludes earlier page results'
);
SELECT results_eq(
  $$SELECT e #>> '{before_values,role}', e #>> '{after_values,role}',
      e #>> '{before_values,monitor_progress}', e #>> '{after_values,monitor_progress}'
    FROM jsonb_array_elements(public.list_collaboration_activity('a1000000-0000-4000-8000-000000000001')) e
    WHERE e->>'kind' = 'access_changed'$$,
  $$VALUES ('viewer', 'editor', 'false', 'true')$$,
  'Role and permission changes keep both values'
);
RESET ROLE;
SELECT ok(NOT has_table_privilege('authenticated', 'private.collaboration_event',
  'INSERT, UPDATE, DELETE, TRUNCATE'), 'Designer accounts cannot write or truncate the audit');
SELECT ok(NOT has_function_privilege('authenticated', 'private.record_membership_activity()', 'EXECUTE')
  AND NOT has_function_privilege('authenticated', 'private.record_invite_activity()', 'EXECUTE'),
  'Designer accounts cannot invoke the audit triggers');
SELECT tests.authenticate_as('activity_owner');
SELECT throws_ok($$DELETE FROM private.collaboration_event$$, '42501', NULL, 'Direct audit writes fail for owners');

SELECT tests.clear_authentication();
SELECT throws_ok($$SELECT public.get_collaboration_inbox()$$, '42501', NULL, 'Anonymous role cannot read the inbox');
SELECT throws_ok($$SELECT public.list_collaboration_activity('a1000000-0000-4000-8000-000000000001')$$,
  '42501', NULL, 'Anonymous role cannot read activity');

SELECT * FROM finish();
ROLLBACK;
