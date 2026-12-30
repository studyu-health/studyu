BEGIN;

SELECT plan(9);

SELECT tests.create_supabase_user('launch_owner', 'launch_owner@studyu.health');
SELECT tests.create_supabase_user('launch_stranger', 'launch_stranger@studyu.health');

CREATE TEMP TABLE fixture (name text PRIMARY KEY, id uuid DEFAULT gen_random_uuid());
INSERT INTO fixture (name) VALUES ('running'), ('draft');
GRANT SELECT ON fixture TO authenticated;

-- The schedule has no blindInterventions key, like studies from older versions.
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
    registry_published,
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
    tests.get_supabase_uid('launch_owner'),
    'Launched study update: ' || name,
    '',
    'accountHeart',
    '{}',
    name::public.study_status,
    'open',
    'public',
    true,
    '[]',
    '[]',
    '[]',
    '[]',
    '[]',
    '{"phaseDuration": 7}',
    '{}',
    '[]',
    '{}'
FROM fixture;

PREPARE set_blinding (text) AS
UPDATE public.study
SET status = 'closed', schedule = schedule || '{"blindInterventions": false}'
WHERE id = (SELECT id FROM fixture WHERE name = $1);

SELECT tests.authenticate_as('launch_owner');
SELECT throws_ok(
    $$EXECUTE set_blinding('running')$$,
    'P0001',
    'Unauthorized change to "schedule"',
    'A new schedule key blocks an update of a running study'
);
SELECT lives_ok(
    $$UPDATE public.study SET registry_published = false, result_sharing = 'private'
      WHERE id = (SELECT id FROM fixture WHERE name = 'running')$$,
    'Owner can change only the settings of a running study'
);

SELECT tests.authenticate_as('launch_stranger');
SELECT is_empty(
    $$UPDATE public.study SET status = 'closed'
      WHERE id = (SELECT id FROM fixture WHERE name = 'running') RETURNING id$$,
    'Stranger cannot close the study'
);

SELECT tests.authenticate_as('launch_owner');
SELECT lives_ok(
    $$UPDATE public.study SET status = 'closed'
      WHERE id = (SELECT id FROM fixture WHERE name = 'running')$$,
    'Owner can change only the status of a running study'
);
SELECT results_eq(
    $$SELECT status::text, registry_published, result_sharing::text, schedule
      FROM public.study WHERE id = (SELECT id FROM fixture WHERE name = 'running')$$,
    $$VALUES ('closed', false, 'private', '{"phaseDuration": 7}'::jsonb)$$,
    'The study is closed and its schedule is unchanged'
);
SELECT lives_ok(
    $$UPDATE public.study SET registry_published = true
      WHERE id = (SELECT id FROM fixture WHERE name = 'running')$$,
    'Owner can change the settings of a closed study'
);
SELECT throws_ok(
    $$UPDATE public.study SET status = 'running'
      WHERE id = (SELECT id FROM fixture WHERE name = 'running')$$,
    'P0001', 'Invalid status transition', 'A closed study cannot run again'
);
SELECT lives_ok(
    $$UPDATE public.study SET schedule = schedule || '{"blindInterventions": true}'
      WHERE id = (SELECT id FROM fixture WHERE name = 'draft')$$,
    'Owner can change the schedule of a draft'
);
SELECT lives_ok(
    $$UPDATE public.study SET status = 'running', schedule = '{"phaseDuration": 14}'
      WHERE id = (SELECT id FROM fixture WHERE name = 'draft')$$,
    'Owner can launch a draft with a full update'
);

SELECT * FROM finish();
ROLLBACK;
