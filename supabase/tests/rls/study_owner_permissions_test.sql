BEGIN;

SELECT plan(15);

SELECT tests.create_supabase_user('study_owner');
SELECT tests.create_supabase_user('study_reader');

INSERT INTO public.study (
  id, user_id, title, description, contact, icon_name,
  status, registry_published, participation, result_sharing,
  questionnaire, eligibility_criteria, observations, interventions, consent,
  schedule, report_specification, results
) VALUES (
  'c714939a-1966-4efb-82b9-370aa15a53ea', tests.get_supabase_uid('study_owner'),
  'Owner permissions regression', '', '{}', 'accountHeart',
  'running', true, 'invite', 'public',
  '[]', '[]', '[]', '[]', '[]', '{}', '{}', '[]'
);

SELECT hasnt_column('public', 'study', 'collaborator_emails',
  'Study has no email-based collaborator column');

SELECT tests.authenticate_as('study_reader');

SELECT is(count(*)::int, 1, 'Non-owner can read the public study')
FROM public.study WHERE id = 'c714939a-1966-4efb-82b9-370aa15a53ea';

SELECT ok(NOT public.can_edit(auth.uid(), s), 'Non-owner cannot edit the study')
FROM public.study s WHERE id = 'c714939a-1966-4efb-82b9-370aa15a53ea';

WITH changed AS (
  UPDATE public.study SET registry_published = false
  WHERE id = 'c714939a-1966-4efb-82b9-370aa15a53ea' RETURNING id
)
SELECT is(count(*)::int, 0, 'RLS rejects non-owner study updates') FROM changed;

WITH removed AS (
  DELETE FROM public.study
  WHERE id = 'c714939a-1966-4efb-82b9-370aa15a53ea' RETURNING id
)
SELECT is(count(*)::int, 0, 'RLS rejects non-owner study deletion') FROM removed;

SELECT tests.authenticate_as('study_owner');

SELECT ok(public.can_edit(auth.uid(), s), 'Owner can edit the study')
FROM public.study s WHERE id = 'c714939a-1966-4efb-82b9-370aa15a53ea';

WITH changed AS (
  UPDATE public.study SET registry_published = false
  WHERE id = 'c714939a-1966-4efb-82b9-370aa15a53ea' RETURNING id
)
SELECT is(count(*)::int, 1, 'RLS permits owner study updates') FROM changed;

SELECT lives_ok(
  $$INSERT INTO public.study_invite (code, study_id)
    VALUES ('owner-permissions-invite', 'c714939a-1966-4efb-82b9-370aa15a53ea')$$,
  'Owner can create an invite'
);

SELECT tests.authenticate_as('study_reader');

WITH removed AS (
  DELETE FROM public.study_invite
  WHERE code = 'owner-permissions-invite' RETURNING code
)
SELECT is(count(*)::int, 0, 'Non-owner cannot delete an invite') FROM removed;

SELECT throws_ok(
  $$INSERT INTO public.study_invite (code, study_id)
    VALUES ('reader-permissions-invite', 'c714939a-1966-4efb-82b9-370aa15a53ea')$$,
  '42501', 'new row violates row-level security policy for table "study_invite"',
  'Non-owner cannot create an invite'
);

SELECT tests.clear_authentication();

SELECT ok(
  NOT (public.get_study_record_from_invite('owner-permissions-invite') ? 'collaborator_emails'),
  'Invite lookup omits legacy collaborator data'
);
SELECT is(
  public.get_study_record_from_invite('owner-permissions-invite') ->> 'user_id',
  '00000000-0000-0000-0000-000000000000',
  'Invite lookup does not expose the owner UUID'
);

SELECT tests.authenticate_as('study_owner');

WITH removed AS (
  DELETE FROM public.study_invite
  WHERE code = 'owner-permissions-invite' RETURNING code
)
SELECT is(count(*)::int, 1, 'Owner can delete an invite') FROM removed;

WITH removed AS (
  DELETE FROM public.study
  WHERE id = 'c714939a-1966-4efb-82b9-370aa15a53ea' RETURNING id
)
SELECT is(count(*)::int, 1, 'Owner can delete the study') FROM removed;

SELECT is(count(*)::int, 0, 'Study deletion removes the target study')
FROM public.study WHERE id = 'c714939a-1966-4efb-82b9-370aa15a53ea';

SELECT * FROM finish();
ROLLBACK;
