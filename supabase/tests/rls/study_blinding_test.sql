BEGIN;
SELECT tests.create_supabase_user('blind_editor', 'blind_editor@studyu.health');
SELECT tests.create_supabase_user('blind_reader', 'blind_reader@studyu.health');
INSERT INTO public.study (
  id, user_id, title, description, icon_name, contact, questionnaire,
  eligibility_criteria, observations, interventions, consent, schedule,
  report_specification, results, participation, status, result_sharing, updated_at
)
SELECT id::uuid, (tests.get_supabase_user('blind_editor')->>'id')::uuid,
  'Test', '', '', '{}', '[]', '[]', '[]', '[]', '[]', schedule::jsonb,
  '{}', '[]', 'open', status::public.study_status, 'public', '2026-01-01T00:00:00Z'
FROM (VALUES
  ('10000000-0000-0000-0000-000000000001', 'running', '{}'),
  ('10000000-0000-0000-0000-000000000002', 'draft', '{"blindInterventions":true}')
) AS fixtures(id, status, schedule);

INSERT INTO public.study_subject (study_id, user_id, selected_intervention_ids)
SELECT id, user_id, ARRAY['A','B'] FROM public.study
WHERE id IN ('10000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000002');

INSERT INTO public.subject_progress (subject_id, intervention_id, task_id, result_type, result)
SELECT id, 'A', 'blinding-regression-task', 'test', '{}' FROM public.study_subject
WHERE study_id = '10000000-0000-0000-0000-000000000001';

SELECT plan(4);
SELECT tests.authenticate_as('blind_editor');
DO $test$
DECLARE
  legacy uuid := '10000000-0000-0000-0000-000000000001';
  draft uuid := '10000000-0000-0000-0000-000000000002';
  revision timestamptz;
BEGIN
  IF NOT row_security_active('public.study') THEN RAISE EXCEPTION 'RLS inactive'; END IF;
  UPDATE public.study SET result_sharing = 'private', schedule = '{"blindInterventions":false}'
    WHERE id = legacy;
  UPDATE public.study SET status = 'closed' WHERE id = legacy;
  IF NOT EXISTS (SELECT FROM public.study WHERE id = legacy AND status = 'closed'
      AND result_sharing = 'private' AND schedule = '{}') THEN
    RAISE EXCEPTION 'Legacy controls failed';
  END IF;

  UPDATE public.study SET schedule = '{"phaseDuration":7}' WHERE id = draft
    RETURNING updated_at INTO STRICT revision;
  BEGIN
    PERFORM public.launch_study(draft, '2026-01-01T00:00:00Z', true);
    RAISE EXCEPTION 'Accepted stale version';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Cannot launch this draft. Reload and check access.' THEN RAISE; END IF;
  END;
  BEGIN
    UPDATE public.study SET status = 'running', schedule = '{"blindInterventions":false}'
      WHERE id = draft;
    RAISE EXCEPTION 'Accepted stale flag';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Blinding changed. Reload the draft before launch.' THEN RAISE; END IF;
  END;
  IF NOT EXISTS (SELECT FROM public.study_subject WHERE study_id = draft) THEN
    RAISE EXCEPTION 'Conflict removed preview data';
  END IF;
  PERFORM public.launch_study(draft, revision, true);
  UPDATE public.study SET status = 'closed', schedule = '{"phaseDuration":7}' WHERE id = draft;
  IF NOT EXISTS (SELECT FROM public.study WHERE id = draft AND status = 'closed'
      AND schedule = '{"phaseDuration":7,"blindInterventions":true}')
     OR EXISTS (SELECT FROM public.study_subject WHERE study_id = draft) THEN
    RAISE EXCEPTION 'Launch or old writer lost state';
  END IF;
  BEGIN
    UPDATE public.study SET schedule = '{"phaseDuration":8}' WHERE id = draft;
    RAISE EXCEPTION 'Allowed protected edit';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Unauthorized change to "schedule"' THEN RAISE; END IF;
  END;
END;
$test$;
SELECT pass('Editor can close, withdraw results and launch only the current draft');
SELECT tests.authenticate_as('blind_reader');
SELECT is((SELECT count(*)::int FROM public.study
  WHERE id = '10000000-0000-0000-0000-000000000001'), 1, 'Open study remains visible');
SELECT is((SELECT count(*)::int FROM public.study_subject
  WHERE study_id = '10000000-0000-0000-0000-000000000001'), 0, 'Private subjects are hidden');
SELECT is((SELECT count(*)::int FROM public.subject_progress
  WHERE task_id = 'blinding-regression-task' AND intervention_id = 'A'), 0, 'Private progress is hidden');
SELECT * FROM finish();
ROLLBACK;
