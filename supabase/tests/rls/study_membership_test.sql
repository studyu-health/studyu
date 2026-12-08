BEGIN;
SELECT no_plan();

SELECT tests.create_supabase_user('sharing_owner');
SELECT tests.create_supabase_user('sharing_viewer');
SELECT tests.create_supabase_user('sharing_editor');
SELECT tests.create_supabase_user('sharing_other', 'sharing-other@example.com');

INSERT INTO public.study (
  id, user_id, title, description, contact, icon_name, questionnaire,
  eligibility_criteria, observations, interventions, consent, schedule,
  report_specification, results
)
SELECT id::uuid, tests.get_supabase_uid('sharing_owner'), title,
  '', '{}', 'accountHeart', '[]', '[]', '[]', '[]', '[]',
  '{"phaseDuration":7,"numberOfCycles":1,"includeBaseline":false}', '{}',
  '[{"private":true}]'
FROM (VALUES
  ('b1000000-0000-4000-8000-000000000001', 'Shared draft'),
  ('b1000000-0000-4000-8000-000000000002', 'Other draft')
) AS fixture(id, title);

SELECT tests.authenticate_as('sharing_owner');
SELECT lives_ok(
  $$INSERT INTO public.study_membership (study_id, account_id, role)
    VALUES
      ('b1000000-0000-4000-8000-000000000001', tests.get_supabase_uid('sharing_viewer'), 'viewer'),
      ('b1000000-0000-4000-8000-000000000001', tests.get_supabase_uid('sharing_editor'), 'editor')$$,
  'The owner can grant both membership roles'
);
SELECT is(count(*)::int, 2, 'The owner can list both members')
FROM public.study_membership WHERE study_id = 'b1000000-0000-4000-8000-000000000001';

SELECT is(
  public.grant_study_access_by_email(
    'b1000000-0000-4000-8000-000000000002', ' SHARING-OTHER@EXAMPLE.COM ',
    'editor', true, true
  ),
  true, 'An owner can grant access by email'
);
SELECT results_eq(
  $$SELECT role, manage_invites, monitor_progress FROM public.study_membership
    WHERE study_id = 'b1000000-0000-4000-8000-000000000002'
      AND account_id = tests.get_supabase_uid('sharing_other')$$,
  $$VALUES ('editor'::text, true, true)$$,
  'An email grant stores the selected permissions on the account UUID'
);
SELECT is(
  public.grant_study_access_by_email(
    'b1000000-0000-4000-8000-000000000002', 'missing@example.com',
    'viewer', false, false
  ),
  false, 'An unknown email creates no membership'
);
SELECT is(count(*)::int, 1, 'Only the known account has access to the second study')
FROM public.study_membership WHERE study_id = 'b1000000-0000-4000-8000-000000000002';

SELECT tests.authenticate_as('sharing_viewer');
SELECT throws_ok(
  $$SELECT public.grant_study_access_by_email(
    'b1000000-0000-4000-8000-000000000001', 'sharing-other@example.com',
    'viewer', false, false)$$,
  '42501', 'Study owner access is required', 'A member cannot grant access by email'
);
SELECT is(count(*)::int, 1, 'A member can read their own membership')
FROM public.study_membership WHERE study_id = 'b1000000-0000-4000-8000-000000000001';
SELECT is(count(*)::int, 1, 'Viewer sees a dashboard card')
FROM public.designer_study_cards
WHERE id = 'b1000000-0000-4000-8000-000000000001' AND membership_role = 'viewer';
SELECT is(count(*)::int, 0, 'Shared access does not expose the private base row')
FROM public.study WHERE id = 'b1000000-0000-4000-8000-000000000001';
SELECT is(
  public.get_shared_study_design('b1000000-0000-4000-8000-000000000001')->>'title',
  'Shared draft', 'Viewer can read the design'
);
SELECT ok(
  NOT (public.get_shared_study_design('b1000000-0000-4000-8000-000000000001')
    ?| ARRAY['results', 'study_invite', 'study_subject', 'study_progress_export', 'study_fitbit_credentials']),
  'Shared design omits owner data'
);
SELECT is(
  public.get_shared_study_design('b1000000-0000-4000-8000-000000000002'),
  NULL::jsonb, 'Membership does not grant access to another study'
);
SELECT throws_ok(
  $$SELECT public.save_shared_study_design('b1000000-0000-4000-8000-000000000001', '{}')$$,
  '42501', 'Editor access is required', 'Viewer cannot save a draft'
);
SELECT throws_ok(
  $$INSERT INTO public.study_membership (study_id, account_id, role)
    VALUES ('b1000000-0000-4000-8000-000000000002', auth.uid(), 'editor')$$,
  '42501', 'new row violates row-level security policy for table "study_membership"',
  'Viewer cannot grant access'
);
WITH updated AS (
  UPDATE public.study_membership SET manage_invites = true, role = 'editor'
  WHERE study_id = 'b1000000-0000-4000-8000-000000000001' RETURNING 1
)
SELECT is(count(*)::int, 0, 'Viewer cannot escalate their own permissions') FROM updated;

SELECT tests.authenticate_as('sharing_editor');
SELECT is(count(*)::int, 1, 'Editor sees a dashboard card')
FROM public.designer_study_cards
WHERE id = 'b1000000-0000-4000-8000-000000000001' AND membership_role = 'editor';
WITH updated AS (
  UPDATE public.study SET status = 'running'
  WHERE id = 'b1000000-0000-4000-8000-000000000001' RETURNING 1
)
SELECT is(count(*)::int, 0, 'Editor cannot publish through the study table') FROM updated;
WITH removed AS (
  DELETE FROM public.study WHERE id = 'b1000000-0000-4000-8000-000000000001' RETURNING 1
)
SELECT is(count(*)::int, 0, 'Editor cannot delete the study') FROM removed;

SELECT is(
  public.save_shared_study_design(
    'b1000000-0000-4000-8000-000000000001',
    public.get_shared_study_design('b1000000-0000-4000-8000-000000000001') ||
    '{"title":"Saved by editor","status":"running","registry_published":true,
      "user_id":"00000000-0000-0000-0000-000000000000","participation":"open",
      "result_sharing":"public","results":[]}'::jsonb
  )->>'title',
  'Saved by editor', 'Editor can save design fields'
);
SELECT throws_ok(
  $$SELECT public.save_shared_study_design('b1000000-0000-4000-8000-000000000002', '{}')$$,
  '42501', 'Editor access is required', 'Editor cannot save another study'
);

SELECT tests.authenticate_as('sharing_owner');
SELECT ok(
  status = 'draft' AND NOT registry_published AND participation = 'invite'
    AND result_sharing = 'private' AND results = '[{"private":true}]'
    AND user_id = auth.uid(),
  'Editor save preserves owner, settings, and results'
)
FROM public.study WHERE id = 'b1000000-0000-4000-8000-000000000001';
UPDATE public.study SET status = 'running' WHERE id = 'b1000000-0000-4000-8000-000000000001';

SELECT tests.authenticate_as('sharing_editor');
SELECT throws_ok(
  $$SELECT public.save_shared_study_design('b1000000-0000-4000-8000-000000000001', '{}')$$,
  '42501', 'Only a draft study can be edited', 'Editor cannot edit a running study'
);

SELECT tests.authenticate_as('sharing_owner');
DELETE FROM public.study_membership
WHERE study_id = 'b1000000-0000-4000-8000-000000000001'
  AND account_id = tests.get_supabase_uid('sharing_editor');

SELECT tests.authenticate_as('sharing_editor');
SELECT is(
  public.get_shared_study_design('b1000000-0000-4000-8000-000000000001'),
  NULL::jsonb, 'Revocation removes shared design access'
);
SELECT is(count(*)::int, 0, 'Revocation removes the shared card')
FROM public.designer_study_cards WHERE id = 'b1000000-0000-4000-8000-000000000001';

SELECT * FROM finish();
ROLLBACK;
