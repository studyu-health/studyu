BEGIN;

SELECT plan(16);

SELECT tests.create_supabase_user('enroll_owner', 'enroll_owner@studyu.health');
SELECT tests.create_supabase_user('enroll_collaborator', 'enroll_collaborator@studyu.health');
SELECT tests.create_supabase_user('enroll_guest');
SELECT tests.create_supabase_user('enroll_stranger');

CREATE TEMP TABLE fixture (name text PRIMARY KEY, id uuid DEFAULT gen_random_uuid());
INSERT INTO fixture (name) VALUES ('private'), ('public_results'), ('open'), ('draft');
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
    tests.get_supabase_uid('enroll_owner'),
    'Invite-only enrollment: ' || name,
    '',
    'accountHeart',
    '{}',
    (CASE name WHEN 'draft' THEN 'draft' ELSE 'running' END)::public.study_status,
    (CASE name WHEN 'open' THEN 'open' ELSE 'invite' END)::public.participation,
    (CASE name WHEN 'public_results' THEN 'public' ELSE 'private' END)::public.result_sharing,
    '[]',
    '[]',
    '[]',
    '[]',
    '[]',
    '{}',
    '{}',
    '[]',
    ARRAY['enroll_collaborator@studyu.health']
FROM fixture;

INSERT INTO public.study_invite (code, study_id)
SELECT 'ENROLL-GUEST', id FROM fixture WHERE name = 'private';

PREPARE enroll (text, text) AS
INSERT INTO public.study_subject (study_id, user_id, selected_intervention_ids, invite_code)
SELECT id, auth.uid(), ARRAY[]::text[], $2 FROM fixture WHERE name = $1;

SELECT tests.authenticate_as('enroll_stranger');
SELECT throws_ok(
    $$EXECUTE enroll('private', NULL)$$,
    '42501', NULL, 'Stranger cannot join an invite-only study without a code'
);
SELECT throws_ok(
    $$EXECUTE enroll('public_results', NULL)$$,
    '42501', NULL, 'A visible invite-only study still requires a code'
);
SELECT throws_ok(
    $$EXECUTE enroll('private', 'WRONG-CODE')$$,
    '42501', NULL, 'Stranger cannot join with an unknown code'
);
SELECT lives_ok(
    $$EXECUTE enroll('open', NULL)$$,
    'Anyone can join an open study without a code'
);
SELECT throws_ok(
    $$UPDATE public.study_subject SET study_id = (SELECT id FROM fixture WHERE name = 'private')
      WHERE user_id = auth.uid()$$,
    '42501', NULL, 'Participant cannot move an enrollment to another study'
);
SELECT lives_ok(
    $$UPDATE public.study_subject SET study_id = study_id, started_at = now()
      WHERE user_id = auth.uid()$$,
    'Participant can save an enrollment with an unchanged study'
);
SELECT is_empty(
    $$SELECT 1 FROM public.study WHERE id = (SELECT id FROM fixture WHERE name = 'private')$$,
    'Stranger cannot read the private study'
);

SELECT tests.authenticate_as('enroll_guest');
SELECT lives_ok(
    $$EXECUTE enroll('private', 'enroll-guest')$$,
    'Participant can join with a valid code'
);

SELECT tests.authenticate_as('enroll_owner');
SELECT lives_ok(
    $$EXECUTE enroll('draft', NULL)$$,
    'Owner can preview an invite-only draft without a code'
);

SELECT tests.authenticate_as('enroll_collaborator');
SELECT lives_ok(
    $$EXECUTE enroll('draft', NULL)$$,
    'Collaborator can preview an invite-only draft without a code'
);

RESET ROLE;
UPDATE public.study_subject SET invite_code = NULL
WHERE user_id = tests.get_supabase_uid('enroll_guest');

SELECT tests.authenticate_as('enroll_guest');
SELECT lives_ok(
    $$UPDATE public.study_subject SET started_at = now(), study_id = study_id, invite_code = NULL
      WHERE user_id = auth.uid()$$,
    'Enrolled participant without a code can still save'
);
SELECT is(
    (SELECT count(*)::int FROM public.study_subject WHERE user_id = auth.uid()),
    1,
    'Enrolled participant without a code keeps access'
);

RESET ROLE;
SET LOCAL ROLE service_role;
SELECT throws_ok(
    $$UPDATE public.study_subject SET study_id = (SELECT id FROM fixture WHERE name = 'private')
      WHERE study_id = (SELECT id FROM fixture WHERE name = 'open')$$,
    '42501',
    'An enrollment cannot move to another study',
    'service_role cannot move an enrollment to another study'
);

RESET ROLE;
SELECT is(
    (
        SELECT count(*)::int
        FROM information_schema.routine_privileges
        WHERE routine_schema = 'public'
          AND routine_name = 'reject_subject_study_change'
          AND grantee = 'PUBLIC'
          AND privilege_type = 'EXECUTE'
    ),
    0,
    'PUBLIC cannot execute reject_subject_study_change'
);
SELECT ok(
    NOT has_function_privilege('anon', 'public.reject_subject_study_change()', 'EXECUTE'),
    'anon cannot execute reject_subject_study_change'
);
SELECT ok(
    NOT has_function_privilege('authenticated', 'public.reject_subject_study_change()', 'EXECUTE'),
    'authenticated cannot execute reject_subject_study_change'
);

SELECT * FROM finish();
ROLLBACK;
