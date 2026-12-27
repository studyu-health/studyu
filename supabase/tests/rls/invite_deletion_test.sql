BEGIN;

SELECT plan(33);

SELECT tests.create_supabase_user('invite_owner');
SELECT tests.create_supabase_user('invite_first');
SELECT tests.create_supabase_user('invite_second');
SELECT tests.create_supabase_user('invite_third');
SELECT tests.create_supabase_user('invite_stranger');

CREATE TEMP TABLE fixture AS
SELECT
    gen_random_uuid() AS study_id,
    ' ' || lower(gen_random_uuid()::text) || ' ' AS raw_code,
    upper(gen_random_uuid()::text) AS kept_code;
ALTER TABLE fixture ADD COLUMN code text;
UPDATE fixture SET code = public.normalize_invite_code(raw_code);
GRANT SELECT ON fixture TO authenticated;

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
    results
)
SELECT
    study_id,
    tests.get_supabase_uid('invite_owner'),
    'Invite deletion regression',
    '',
    'accountHeart',
    '{}',
    'running',
    'invite',
    'private',
    '[]',
    '[]',
    '[]',
    '[]',
    '[]',
    '{"sequence":"alternating","phaseDuration":1,"numberOfCycles":1,"includeBaseline":false}',
    '{}',
    '[]'
FROM fixture;

INSERT INTO public.study_invite (code, study_id)
SELECT raw_code, study_id FROM fixture
UNION ALL
SELECT kept_code, study_id FROM fixture;

INSERT INTO public.study_subject (study_id, user_id, selected_intervention_ids, invite_code)
SELECT
    study_id,
    tests.get_supabase_uid(users.identifier),
    ARRAY[]::text[],
    users.invite_code
FROM fixture
CROSS JOIN LATERAL (
    VALUES
        ('invite_first', fixture.raw_code),
        ('invite_second', fixture.raw_code),
        ('invite_third', fixture.kept_code)
) AS users(identifier, invite_code);

CREATE TEMP TABLE fixture_subjects AS
SELECT
    s.*,
    f.raw_code
FROM public.study_subject AS s
JOIN fixture AS f ON f.study_id = s.study_id;
GRANT SELECT ON fixture_subjects TO authenticated;

INSERT INTO public.subject_progress (subject_id, intervention_id, task_id, result_type, result)
SELECT
    id,
    study_id::text,
    id::text,
    'bool',
    '{"type":"bool","result":false}'
FROM public.study_subject
WHERE study_id = (SELECT study_id FROM fixture);

SELECT tests.authenticate_as('invite_stranger');
DELETE FROM public.study_invite WHERE code = (SELECT code FROM fixture);
SELECT is(
    (SELECT count(*)::int FROM public.study_invite WHERE code = (SELECT code FROM fixture)),
    0,
    'Unrelated user cannot see private invite codes'
);

RESET ROLE;
SELECT is(
    (SELECT count(*)::int FROM public.study_invite WHERE code = (SELECT code FROM fixture)),
    1,
    'Unrelated user cannot delete the invite code'
);

SELECT tests.authenticate_as('invite_owner');
DELETE FROM public.study_invite WHERE code = (SELECT code FROM fixture);
SELECT is(
    (SELECT count(*)::int FROM public.study_invite WHERE code = (SELECT code FROM fixture)),
    0,
    'Owner can delete the invite code'
);
SELECT is(
    (SELECT count(*)::int FROM public.study_invite WHERE code = (SELECT kept_code FROM fixture)),
    1,
    'Unrelated active invite remains intact'
);
SELECT is(
    (SELECT count(*)::int FROM public.study_subject WHERE study_id = (SELECT study_id FROM fixture)),
    3,
    'All participants survive deleting one shared invite code'
);
SELECT is(
    (SELECT public.study_participant_count(s) FROM public.study AS s WHERE s.id = (SELECT study_id FROM fixture)),
    3,
    'study_participant_count still counts all preserved participants'
);
SELECT is(
    (
        SELECT count(*)::int
        FROM public.study_subject
        WHERE study_id = (SELECT study_id FROM fixture)
          AND invite_code IS NULL
    ),
    2,
    'Deleted code is detached from both affected participants'
);
SELECT is(
    (
        SELECT count(*)::int
        FROM public.study_subject
        WHERE study_id = (SELECT study_id FROM fixture)
          AND invite_code = (SELECT kept_code FROM fixture)
    ),
    1,
    'Participant on the remaining invite stays attached'
);
SELECT is(
    (
        SELECT public.study_invite_participant_count(si)
        FROM public.study_invite AS si
        WHERE si.code = (SELECT kept_code FROM fixture)
    ),
    1,
    'study_invite_participant_count counts the participant on the remaining invite'
);
SELECT is(
    (SELECT count(*)::int FROM public.study_progress_export WHERE study_id = (SELECT study_id FROM fixture)),
    3,
    'Researcher can export all initial saved answers'
);
SELECT is(
    (SELECT status::text FROM public.study WHERE id = (SELECT study_id FROM fixture)),
    'running',
    'Study remains running'
);
SELECT ok(
    (public.get_study_record_from_invite((SELECT code FROM fixture)) ->> 'id') IS NULL,
    'Deleted normalized code no longer resolves to a study'
);
SELECT ok(
    (public.get_study_record_from_invite((SELECT raw_code FROM fixture)) ->> 'id') IS NULL,
    'Deleted unnormalized code no longer resolves to a study'
);

SELECT tests.authenticate_as('invite_second');
SELECT throws_ok(
    'INSERT INTO public.study_subject(study_id,user_id,selected_intervention_ids,invite_code) '
    || 'SELECT study_id,tests.get_supabase_uid(''invite_second''),ARRAY[]::text[],raw_code FROM fixture',
    '42501',
    NULL,
    'Deleted code cannot enroll another participant'
);

SELECT tests.authenticate_as('invite_first');
SELECT is(
    (SELECT count(*)::int FROM public.study_subject WHERE study_id = (SELECT study_id FROM fixture)),
    1,
    'First participant retains access only to own participation'
);
SELECT is(
    (
        SELECT count(*)::int
        FROM public.subject_progress
        WHERE subject_id IN (SELECT id FROM public.study_subject WHERE study_id = (SELECT study_id FROM fixture))
    ),
    1,
    'First participant retains own saved answer'
);
SELECT lives_ok(
    $submit$
        INSERT INTO public.subject_progress(completed_at,subject_id,intervention_id,task_id,result_type,result)
        SELECT now() + interval '1 second',id,study_id::text,id::text,'bool','{"type":"bool","result":true}'
        FROM fixture_subjects WHERE user_id=auth.uid();
        UPDATE public.study_subject AS subject
        SET invite_code=cached.invite_code, started_at=cached.started_at + interval '1 hour'
        FROM fixture_subjects AS cached
        WHERE subject.id=cached.id AND cached.user_id=auth.uid();
    $submit$,
    'Open participant session can submit with cached normalized code after deletion'
);
SELECT lives_ok(
    $submit$
        INSERT INTO public.subject_progress(completed_at,subject_id,intervention_id,task_id,result_type,result)
        SELECT now() + interval '2 seconds',id,study_id::text,id::text,'bool','{"type":"bool","result":false}'
        FROM fixture_subjects WHERE user_id=auth.uid();
        UPDATE public.study_subject AS subject
        SET invite_code=cached.raw_code, started_at=cached.started_at + interval '2 hours'
        FROM fixture_subjects AS cached
        WHERE subject.id=cached.id AND cached.user_id=auth.uid();
    $submit$,
    'Same open session can submit with cached unnormalized code without reloading'
);
SELECT is(
    (
        SELECT count(*)::int
        FROM public.subject_progress
        WHERE subject_id IN (SELECT id FROM public.study_subject WHERE study_id = (SELECT study_id FROM fixture))
    ),
    3,
    'Both later answers persist alongside the original answer'
);
SELECT is(
    (
        SELECT count(*)::int
        FROM public.study_subject
        WHERE study_id = (SELECT study_id FROM fixture)
          AND invite_code IS NULL
    ),
    1,
    'Stale saves do not restore the deleted code'
);
SELECT is(
    (SELECT started_at FROM public.study_subject WHERE id = (SELECT id FROM fixture_subjects WHERE user_id = auth.uid())),
    (SELECT started_at + interval '2 hours' FROM fixture_subjects WHERE user_id = auth.uid()),
    'Stale invite handling preserves other subject updates'
);

SELECT tests.authenticate_as('invite_owner');
INSERT INTO public.study_invite (code, study_id)
SELECT code, study_id FROM fixture;

SELECT tests.authenticate_as('invite_first');
SELECT lives_ok(
    $submit$
        UPDATE public.study_subject AS subject
        SET invite_code=cached.invite_code
        FROM fixture_subjects AS cached
        WHERE subject.id=cached.id AND cached.user_id=auth.uid();
    $submit$,
    'Stale update succeeds after the same invite code is recreated'
);
SELECT is(
    (
        SELECT count(*)::int
        FROM public.study_subject
        WHERE study_id = (SELECT study_id FROM fixture)
          AND invite_code IS NULL
    ),
    1,
    'Detached participant does not reattach to a recreated invite with the same code'
);

SELECT tests.authenticate_as('invite_second');
SELECT is(
    (SELECT count(*)::int FROM public.study_subject WHERE study_id = (SELECT study_id FROM fixture)),
    1,
    'Second participant retains access only to own participation'
);
SELECT lives_ok(
    $soft_delete$
        UPDATE public.study_subject AS subject
        SET invite_code=cached.raw_code, is_deleted=true
        FROM fixture_subjects AS cached
        WHERE subject.id=cached.id AND cached.user_id=auth.uid();
    $soft_delete$,
    'Second participant can soft-delete while resending the stale unnormalized code'
);
SELECT is(
    (
        SELECT count(*)::int
        FROM public.study_subject
        WHERE study_id = (SELECT study_id FROM fixture)
          AND invite_code IS NULL
          AND is_deleted = true
    ),
    1,
    'Soft-deleted participant stays detached and marked deleted'
);

SELECT tests.authenticate_as('invite_stranger');
SELECT is(
    (SELECT count(*)::int FROM public.study_subject WHERE study_id = (SELECT study_id FROM fixture)),
    0,
    'Unrelated user cannot read preserved participants'
);

SELECT tests.authenticate_as('invite_owner');
SELECT is(
    (SELECT count(*)::int FROM public.study_progress_export WHERE study_id = (SELECT study_id FROM fixture)),
    5,
    'Researcher can export all answers submitted across the study'
);

RESET ROLE;
SELECT is(
    (
        SELECT count(*)::int
        FROM information_schema.routine_privileges
        WHERE routine_schema = 'public'
          AND routine_name = 'preserve_detached_subject_invite'
          AND grantee = 'PUBLIC'
          AND privilege_type = 'EXECUTE'
    ),
    0,
    'PUBLIC cannot execute preserve_detached_subject_invite'
);
SELECT ok(
    NOT has_function_privilege('anon', 'public.preserve_detached_subject_invite()', 'EXECUTE'),
    'anon cannot execute preserve_detached_subject_invite'
);
SELECT ok(
    NOT has_function_privilege('authenticated', 'public.preserve_detached_subject_invite()', 'EXECUTE'),
    'authenticated cannot execute preserve_detached_subject_invite'
);

DELETE FROM public.study WHERE id = (SELECT study_id FROM fixture);
SELECT is(
    (SELECT count(*)::int FROM public.study_subject WHERE study_id = (SELECT study_id FROM fixture)),
    0,
    'Intentional study deletion still removes all participants'
);
SELECT is(
    (SELECT count(*)::int FROM public.subject_progress WHERE subject_id IN (SELECT id FROM fixture_subjects)),
    0,
    'Study deletion leaves no orphaned answers'
);

SELECT * FROM finish();
ROLLBACK;
