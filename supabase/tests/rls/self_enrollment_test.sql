BEGIN;

SELECT plan(14);

SELECT tests.create_supabase_user('self_owner', 'self_owner@studyu.health');
SELECT tests.create_supabase_user('self_collaborator', 'self_collaborator@studyu.health');
SELECT tests.create_supabase_user('self_guest');
SELECT tests.create_supabase_user('self_other', 'self_other@studyu.health');

CREATE TEMP TABLE fixture (name text PRIMARY KEY, id uuid DEFAULT gen_random_uuid());
INSERT INTO fixture (name) VALUES ('invite'), ('open');
GRANT SELECT ON fixture TO authenticated, service_role;

INSERT INTO public.study (
    id,
    user_id,
    title,
    description,
    icon_name,
    contact,
    status,
    participation,
    result_sharing,
    questionnaire,
    eligibility_criteria,
    observations,
    interventions,
    consent,
    schedule,
    report_specification,
    results,
    collaborator_emails
)
SELECT
    id,
    tests.get_supabase_uid('self_owner'),
    'Self enrollment: ' || name,
    '',
    'accountHeart',
    '{}',
    'running',
    name::public.participation,
    'private',
    '[]',
    '[]',
    '[]',
    '[]',
    '[]',
    '{}',
    '{}',
    '[]',
    ARRAY['self_collaborator@studyu.health']
FROM fixture;

INSERT INTO public.study_invite (code, study_id)
SELECT 'SELF-CODE', id FROM fixture WHERE name = 'invite';

PREPARE enroll (text, text, text) AS
INSERT INTO public.study_subject (study_id, user_id, selected_intervention_ids, invite_code)
SELECT id, tests.get_supabase_uid($2), ARRAY[]::text[], $3 FROM fixture WHERE name = $1;

SELECT tests.authenticate_as('self_owner');
SELECT throws_ok(
    $$EXECUTE enroll('invite', 'self_other', NULL)$$,
    '42501', NULL, 'Owner cannot enroll another user without a code'
);
SELECT throws_ok(
    $$EXECUTE enroll('invite', 'self_other', 'SELF-CODE')$$,
    '42501', NULL, 'Owner cannot enroll another user with a valid code'
);
SELECT throws_ok(
    $$EXECUTE enroll('open', 'self_other', NULL)$$,
    '42501', NULL, 'Owner cannot enroll another user in an open study'
);
SELECT lives_ok(
    $$EXECUTE enroll('invite', 'self_owner', NULL)$$,
    'Owner can enroll as a test user'
);
SELECT throws_ok(
    $$UPDATE public.study_subject SET user_id = tests.get_supabase_uid('self_other')
      WHERE user_id = auth.uid()$$,
    '42501', NULL, 'Owner cannot transfer an enrollment to another user'
);

SELECT tests.authenticate_as('self_collaborator');
SELECT throws_ok(
    $$EXECUTE enroll('invite', 'self_other', 'SELF-CODE')$$,
    '42501', NULL, 'Collaborator cannot enroll another user'
);

SELECT tests.authenticate_as('self_guest');
SELECT lives_ok(
    $$EXECUTE enroll('invite', 'self_guest', 'SELF-CODE')$$,
    'Participant can enroll with a valid code'
);
SELECT lives_ok(
    $$UPDATE public.study_subject SET user_id = user_id, started_at = now()
      WHERE user_id = auth.uid()$$,
    'Participant can save an enrollment with an unchanged user'
);

RESET ROLE;
SELECT is(
    (SELECT count(*)::int FROM public.study_subject WHERE user_id = tests.get_supabase_uid('self_other')),
    0,
    'The other user has no enrollment'
);

SET LOCAL ROLE service_role;
SELECT lives_ok(
    $$INSERT INTO public.study_subject (study_id, user_id, selected_intervention_ids)
      SELECT f.id, u.id, ARRAY[]::text[] FROM fixture AS f, public.user AS u
      WHERE f.name = 'open' AND u.email = 'self_other@studyu.health'$$,
    'service_role can enroll any user'
);
SELECT throws_ok(
    $$UPDATE public.study_subject
      SET user_id = (SELECT id FROM public.user WHERE email = 'self_owner@studyu.health')
      WHERE user_id = (SELECT id FROM public.user WHERE email = 'self_other@studyu.health')$$,
    '42501', 'An enrollment cannot move to another user',
    'service_role cannot transfer an enrollment to another user'
);

RESET ROLE;
SELECT is(
    (
        SELECT count(*)::int
        FROM information_schema.routine_privileges
        WHERE routine_schema = 'public'
          AND routine_name = 'reject_subject_user_change'
          AND grantee = 'PUBLIC'
          AND privilege_type = 'EXECUTE'
    ),
    0,
    'PUBLIC cannot execute reject_subject_user_change'
);
SELECT is_empty(
    $$SELECT 1 FROM information_schema.routine_privileges
      WHERE routine_schema = 'public' AND routine_name = 'reject_subject_user_change'
        AND grantee IN ('anon', 'authenticated')$$,
    'Client roles cannot execute reject_subject_user_change'
);
SELECT has_trigger('public', 'study_subject', 'reject_subject_user_change', 'Enrollments keep their user');

SELECT * FROM finish();
ROLLBACK;
