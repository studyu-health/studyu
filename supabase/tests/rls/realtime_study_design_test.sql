BEGIN;
SELECT no_plan();

SELECT tests.create_supabase_user('realtime_owner');
SELECT tests.create_supabase_user('realtime_viewer');
SELECT tests.create_supabase_user('realtime_editor');
SELECT tests.create_supabase_user('realtime_other');

INSERT INTO public.study (
  id, user_id, title, description, contact, icon_name, questionnaire,
  eligibility_criteria, observations, interventions, consent, schedule,
  report_specification, results
)
SELECT id::uuid, tests.get_supabase_uid('realtime_owner'), 'Draft title',
  'Draft description', '{}', 'accountHeart',
  '[{"id":"q1","type":"choice","prompt":"First","choices":[{"id":"c1","text":"One"},{"id":"c2","text":"Two"}]},
    {"id":"q2","type":"freeText","prompt":"Second"}]',
  '[]', '[]', '[]', '[]', '{"phaseDuration":7,"includeBaseline":false}', '{}',
  '[{"private":true}]'
FROM (VALUES
  ('b2000000-0000-4000-8000-000000000001'),
  ('b2000000-0000-4000-8000-000000000002'),
  ('b2000000-0000-4000-8000-000000000004'),
  ('b2000000-0000-4000-8000-000000000005')
) AS fixture(id);

INSERT INTO public.study_membership (study_id, account_id, role) VALUES
  ('b2000000-0000-4000-8000-000000000001', tests.get_supabase_uid('realtime_viewer'), 'viewer'),
  ('b2000000-0000-4000-8000-000000000001', tests.get_supabase_uid('realtime_editor'), 'editor');

SELECT ok(NOT has_function_privilege('anon', 'public.get_realtime_study_design(uuid)', 'EXECUTE'),
  'Anonymous users cannot read a draft design');
SELECT ok(NOT has_function_privilege('anon', 'public.save_realtime_study_design(uuid,jsonb,jsonb)', 'EXECUTE'),
  'Anonymous users cannot save a draft design');
SELECT ok(NOT has_function_privilege('anon',
  'public.publish_realtime_study_design(uuid,bigint,public.participation,boolean)', 'EXECUTE'),
  'Anonymous users cannot publish a draft');

SELECT tests.authenticate_as('realtime_other');
SELECT is(public.get_realtime_study_design('b2000000-0000-4000-8000-000000000001'), NULL::jsonb,
  'An unrelated account cannot read a draft design');
SELECT throws_ok(
  $$SELECT public.save_realtime_study_design('b2000000-0000-4000-8000-000000000001', '{}', '{}')$$,
  '42501', 'A draft and edit access are required', 'An unrelated account cannot save a draft design'
);

SELECT tests.authenticate_as('realtime_viewer');
SELECT is(
  public.get_realtime_study_design('b2000000-0000-4000-8000-000000000001')->>'revision',
  '0', 'The viewer reads the initial draft revision'
);
SELECT ok(
  NOT ((public.get_realtime_study_design('b2000000-0000-4000-8000-000000000001')->'design')
    ?| ARRAY['results', 'user_id', 'status', 'participation', 'result_sharing', 'registry_published', 'membership_role']),
  'The draft design excludes owner data and settings'
);
SELECT is(count(*)::int, 0, 'Membership does not grant access to the draft table row')
FROM public.study WHERE id = 'b2000000-0000-4000-8000-000000000001';
SELECT throws_ok(
  $$SELECT public.save_realtime_study_design('b2000000-0000-4000-8000-000000000001', '{}', '{}')$$,
  '42501', 'A draft and edit access are required', 'A viewer cannot save a draft design'
);

SELECT tests.authenticate_as('realtime_editor');
SELECT throws_ok(
  $$SELECT public.save_realtime_study_design('b2000000-0000-4000-8000-000000000001', '{}', '{}')$$,
  '22023', 'Supply all study design fields', 'The save requires complete design snapshots'
);
SELECT is(public.get_realtime_study_design('b2000000-0000-4000-8000-000000000002'), NULL::jsonb,
  'An editor cannot read a different draft');
SELECT throws_ok(
  $$SELECT public.publish_realtime_study_design('b2000000-0000-4000-8000-000000000001', 0, 'invite', true)$$,
  '42501', 'Owner access is required', 'An editor cannot publish a draft'
);
SELECT is(
  public.save_shared_study_design(
    'b2000000-0000-4000-8000-000000000001',
    public.get_shared_study_design('b2000000-0000-4000-8000-000000000001') || '{"title":"Legacy title"}'
  )->>'title',
  'Legacy title', 'The old editor save works before activation'
);
SELECT is(
  public.get_realtime_study_design('b2000000-0000-4000-8000-000000000001')->>'revision',
  '1', 'A legacy editor save advances the revision'
);

SELECT tests.authenticate_as('realtime_owner');
UPDATE public.study SET description = 'Legacy description'
WHERE id = 'b2000000-0000-4000-8000-000000000001';
SELECT is(
  public.get_realtime_study_design('b2000000-0000-4000-8000-000000000001')->>'revision',
  '2', 'A direct owner design update advances the revision'
);
SELECT set_config('tests.design_base',
  (public.get_realtime_study_design('b2000000-0000-4000-8000-000000000001')->'design')::text, true);
SELECT is(
  public.save_realtime_study_design(
    'b2000000-0000-4000-8000-000000000001',
    current_setting('tests.design_base')::jsonb,
    jsonb_set(current_setting('tests.design_base')::jsonb, '{questionnaire,0,choices,0,text}', '"First choice"')
      || '{"title":"Owner title","results":[],"registry_published":true,"participation":"open"}'
  )->>'revision',
  '3', 'The owner can save a draft design'
);
SELECT ok(
  NOT registry_published AND participation = 'invite' AND results = '[{"private":true}]',
  'Guarded design saves preserve settings and results'
)
FROM public.study WHERE id = 'b2000000-0000-4000-8000-000000000001';
SELECT throws_ok(
  $$UPDATE public.study SET title = 'Stale owner title' WHERE id = 'b2000000-0000-4000-8000-000000000001'$$,
  '42501', 'Reload Designer to edit this draft', 'An old owner tab cannot overwrite an active design'
);
SELECT throws_ok(
  $$UPDATE public.study SET design_revision = 0 WHERE id = 'b2000000-0000-4000-8000-000000000001'$$,
  '42501', 'The database sets the draft revision and editing mode', 'An owner cannot set the revision'
);
SELECT throws_ok(
  $$UPDATE public.study SET realtime_design_enabled = false WHERE id = 'b2000000-0000-4000-8000-000000000001'$$,
  '42501', 'The database sets the draft revision and editing mode', 'An owner cannot disable guarded saves'
);
SELECT throws_ok(
  $$UPDATE public.study SET realtime_design_enabled = true WHERE id = 'b2000000-0000-4000-8000-000000000002'$$,
  '42501', 'The database sets the draft revision and editing mode', 'A direct owner update cannot set the editing mode'
);
UPDATE public.study SET participation = 'open' WHERE id = 'b2000000-0000-4000-8000-000000000001';
SELECT ok(participation = 'open' AND design_revision = 3, 'A settings update preserves the draft revision')
FROM public.study WHERE id = 'b2000000-0000-4000-8000-000000000001';

SELECT tests.authenticate_as('realtime_editor');
SELECT throws_ok(
  $$SELECT public.save_shared_study_design('b2000000-0000-4000-8000-000000000001', '{}')$$,
  '42501', 'Reload Designer to edit this draft', 'An old editor tab cannot overwrite an active design'
);

WITH saved AS (
  SELECT public.save_realtime_study_design(
    'b2000000-0000-4000-8000-000000000001',
    current_setting('tests.design_base')::jsonb,
    jsonb_set(current_setting('tests.design_base')::jsonb, '{questionnaire,0,choices,1,text}', '"Second choice"')
      || '{"description":"Editor description"}'
  ) AS response
)
SELECT ok(
  response ->> 'conflict' = 'false' AND response ->> 'revision' = '4'
  AND response #>> '{design,title}' = 'Owner title'
  AND response #>> '{design,description}' = 'Editor description'
  AND response #>> '{design,questionnaire,0,choices,0,text}' = 'First choice'
  AND response #>> '{design,questionnaire,0,choices,1,text}' = 'Second choice',
  'Disjoint stale changes merge, including changes to different choices'
) FROM saved;

WITH saved AS (
  SELECT public.save_realtime_study_design(
    'b2000000-0000-4000-8000-000000000001',
    current_setting('tests.design_base')::jsonb,
    current_setting('tests.design_base')::jsonb || '{"title":"Conflicting title","icon_name":"change"}'
  ) AS response
)
SELECT ok(
  response ->> 'conflict' = 'true' AND response ->> 'revision' = '4'
  AND response #>> '{design,title}' = 'Owner title' AND response #>> '{design,icon_name}' = 'accountHeart',
  'A same-field conflict returns the latest design and preserves the entire draft'
) FROM saved;

SELECT set_config('tests.design_current',
  (public.get_realtime_study_design('b2000000-0000-4000-8000-000000000001')->'design')::text, true);
SELECT is(
  public.save_realtime_study_design('b2000000-0000-4000-8000-000000000001',
    current_setting('tests.design_current')::jsonb, current_setting('tests.design_current')::jsonb)->>'revision',
  '4', 'Repeating an identical save preserves the revision'
);

RESET ROLE;
SELECT is(
  (private.merge_study_design(
    '[{"id":"a"},{"id":"b"}]', '[{"id":"a"},{"id":"c"},{"id":"b"}]', '[{"id":"a"},{"id":"d"},{"id":"b"}]'
  )).value,
  '[{"id":"a"},{"id":"d"},{"id":"c"},{"id":"b"}]'::jsonb,
  'Independent insertions preserve both items and their position constraints'
);
SELECT is(
  (private.merge_study_design(
    '[{"id":"a"},{"id":"b","text":"Old"}]', '[{"id":"a"}]', '[{"id":"a"},{"id":"b","text":"New"}]'
  )).conflict,
  true, 'Deleting a concurrently edited item conflicts'
);
SELECT is(
  (private.merge_study_design(
    '[{"id":"a"},{"id":"b"},{"id":"c"}]', '[{"id":"b"},{"id":"a"},{"id":"c"}]', '[{"id":"a"},{"id":"c"},{"id":"b"}]'
  )).conflict,
  true, 'Incompatible order changes conflict'
);
SELECT is(
  (private.merge_study_design(
    '[{"id":"a"},{"id":"a"}]', '[{"id":"a","text":"Edit"},{"id":"a"}]', '[{"id":"a"},{"id":"a","text":"Latest"}]'
  )).conflict,
  true, 'Duplicate identifiers make concurrent changes ambiguous'
);
SELECT is(
  (private.merge_study_design(
    '["a","b"]', '["c","b"]', '["a","d"]'
  )).conflict,
  true, 'Concurrent changes to an unkeyed array conflict'
);
SELECT is(
  (private.merge_study_design(
    '{"type":"freeText","prompt":"Old"}', '{"type":"choice","prompt":"Old","choices":[]}',
    '{"type":"freeText","prompt":"New"}'
  )).conflict,
  true, 'A type change conflicts with edits to the old type'
);

CREATE FUNCTION pg_temp.can_read_design_topic(topic text)
RETURNS boolean LANGUAGE sql SECURITY INVOKER SET search_path = ''
RETURN private.can_read_study_design_topic(topic);

SELECT tests.authenticate_as('realtime_owner');
SELECT ok(pg_temp.can_read_design_topic('study-design:b2000000-0000-4000-8000-000000000001'),
  'The notification policy permits the owner');

SELECT tests.authenticate_as('realtime_viewer');
SELECT ok(pg_temp.can_read_design_topic('study-design:b2000000-0000-4000-8000-000000000001'),
  'The notification policy permits a viewer');
SELECT ok(NOT pg_temp.can_read_design_topic('study-design:b2000000-0000-4000-8000-000000000002'),
  'The notification policy denies access to a different draft');
SELECT ok(NOT pg_temp.can_read_design_topic('study-design:invalid'),
  'The notification policy rejects malformed topics');

SELECT tests.authenticate_as('realtime_editor');
SELECT ok(pg_temp.can_read_design_topic('study-design:b2000000-0000-4000-8000-000000000001'),
  'The notification policy permits an editor');

SELECT tests.authenticate_as('realtime_other');
SELECT ok(NOT pg_temp.can_read_design_topic('study-design:b2000000-0000-4000-8000-000000000001'),
  'The notification policy denies an unrelated account');

SELECT tests.authenticate_as('realtime_owner');
UPDATE public.study_membership SET role = 'viewer'
WHERE study_id = 'b2000000-0000-4000-8000-000000000001'
  AND account_id = tests.get_supabase_uid('realtime_editor');

SELECT tests.authenticate_as('realtime_editor');
SELECT throws_ok(
  $$SELECT public.save_realtime_study_design('b2000000-0000-4000-8000-000000000001', '{}', '{}')$$,
  '42501', 'A draft and edit access are required', 'A change to viewer immediately prevents saves'
);
SELECT ok(public.get_realtime_study_design('b2000000-0000-4000-8000-000000000001') IS NOT NULL,
  'A change to viewer preserves read access');

SELECT tests.authenticate_as('realtime_owner');
DELETE FROM public.study_membership
WHERE study_id = 'b2000000-0000-4000-8000-000000000001'
  AND account_id = tests.get_supabase_uid('realtime_editor');

SELECT tests.authenticate_as('realtime_editor');
SELECT is(public.get_realtime_study_design('b2000000-0000-4000-8000-000000000001'), NULL::jsonb,
  'Membership removal immediately prevents reads');
SELECT ok(NOT pg_temp.can_read_design_topic('study-design:b2000000-0000-4000-8000-000000000001'),
  'Membership removal prevents new notification subscriptions');

RESET ROLE;
DELETE FROM auth.sessions WHERE user_id = tests.get_supabase_uid('realtime_viewer');
SELECT tests.authenticate_as('realtime_viewer');
SELECT is(public.get_realtime_study_design('b2000000-0000-4000-8000-000000000001'), NULL::jsonb,
  'A revoked session cannot read through a membership');
SELECT ok(NOT pg_temp.can_read_design_topic('study-design:b2000000-0000-4000-8000-000000000001'),
  'A revoked session cannot subscribe through a membership');

SELECT tests.authenticate_as('realtime_owner');
SELECT is(
  public.save_realtime_study_design(
    'b2000000-0000-4000-8000-000000000002',
    public.get_realtime_study_design('b2000000-0000-4000-8000-000000000002')->'design',
    public.get_realtime_study_design('b2000000-0000-4000-8000-000000000002')->'design'
  )->>'revision',
  '0', 'The first no-op save preserves the revision'
);
SELECT throws_ok(
  $$UPDATE public.study SET title = 'Old tab title' WHERE id = 'b2000000-0000-4000-8000-000000000002'$$,
  '42501', 'Reload Designer to edit this draft', 'A successful no-op save protects the design'
);
SELECT throws_ok(
  $$UPDATE public.study SET status = 'running', title = 'Stale title'
    WHERE id = 'b2000000-0000-4000-8000-000000000001'$$,
  '42501', 'Reload Designer to edit this draft', 'A legacy publish cannot overwrite the draft design'
);

SELECT throws_ok(
  $$UPDATE public.study SET status = 'running'
    WHERE id = 'b2000000-0000-4000-8000-000000000001'$$,
  '42501', 'Reload Designer to edit this draft', 'A status-only update cannot bypass guarded publication'
);

-- Moving or removing a question can invalidate a condition from a concurrent edit.
DO $$
DECLARE
  study_uuid uuid;
  base jsonb;
  conditioned jsonb;
  questions jsonb;
  remove_question boolean;
BEGIN
  FOREACH remove_question IN ARRAY ARRAY[false, true] LOOP
    study_uuid := CASE WHEN remove_question THEN 'b2000000-0000-4000-8000-000000000005'::uuid
      ELSE 'b2000000-0000-4000-8000-000000000004'::uuid END;
    base := public.get_realtime_study_design(study_uuid) -> 'design';
    conditioned := jsonb_set(base, '{questionnaire,1,conditional}',
      '{"condition":{"type":"composite","logicType":"and","expressions":[{"type":"not","expression":{"type":"boolean","target":"q1"}}]}}');
    questions := CASE WHEN remove_question THEN jsonb_build_array(base #> '{questionnaire,1}')
      ELSE jsonb_build_array(base #> '{questionnaire,1}', base #> '{questionnaire,0}') END;
    PERFORM public.save_realtime_study_design(study_uuid, base, base || jsonb_build_object('questionnaire', questions));
    PERFORM set_config(CASE WHEN remove_question THEN 'tests.removed_question_conflict'
      ELSE 'tests.moved_question_conflict' END,
      (public.save_realtime_study_design(study_uuid, base, conditioned) ->> 'conflict')::text, true);
  END LOOP;
END;
$$;
SELECT is(current_setting('tests.moved_question_conflict'), 'true',
  'Moving a question conflicts with a new condition that needs its earlier answer');
SELECT is(current_setting('tests.removed_question_conflict'), 'true',
  'Deleting a question conflicts with a new condition that references it');

RESET ROLE;
INSERT INTO public.study_invite (code, study_id) VALUES
  ('realtimeopen', 'b2000000-0000-4000-8000-000000000001'),
  ('realtimeinvite', 'b2000000-0000-4000-8000-000000000002');
INSERT INTO public.study_subject (id, study_id, user_id, selected_intervention_ids, invite_code) VALUES
  ('b2000000-0000-4000-8000-000000000003', 'b2000000-0000-4000-8000-000000000001',
    tests.get_supabase_uid('realtime_other'), '{}', 'realtimeopen');
INSERT INTO public.subject_progress (subject_id, intervention_id, task_id, result_type, result) VALUES
  ('b2000000-0000-4000-8000-000000000003', 'test', 'task', 'test', '{}');

SELECT tests.authenticate_as('realtime_owner');
SELECT is(public.publish_realtime_study_design('b2000000-0000-4000-8000-000000000001', 3, 'open', true),
  false, 'A stale revision prevents publication');
SELECT is(public.publish_realtime_study_design('b2000000-0000-4000-8000-000000000001', 4, 'invite', true),
  false, 'Stale participation prevents publication');
SELECT ok(EXISTS (
  SELECT 1 FROM public.study_subject WHERE study_id = 'b2000000-0000-4000-8000-000000000001'
), 'A rejected publish preserves draft subjects');
SELECT is(public.publish_realtime_study_design('b2000000-0000-4000-8000-000000000001', 4, 'open', true),
  true, 'An owner can publish a current draft');
SELECT ok(status = 'running' AND design_revision = 5 AND registry_published AND results = '[]',
  'Publishing advances the revision, sets the registry option, and clears draft results')
FROM public.study WHERE id = 'b2000000-0000-4000-8000-000000000001';
SELECT is(public.get_realtime_study_design('b2000000-0000-4000-8000-000000000001'), NULL::jsonb,
  'The draft RPC cannot read a published study');
SELECT throws_ok(
  $$SELECT public.save_realtime_study_design('b2000000-0000-4000-8000-000000000001', '{}', '{}')$$,
  '42501', 'A draft and edit access are required', 'The owner cannot use the draft RPC after publish'
);
SELECT ok(NOT pg_temp.can_read_design_topic('study-design:b2000000-0000-4000-8000-000000000001'),
  'New notification subscriptions require a draft');

SELECT is(public.publish_realtime_study_design('b2000000-0000-4000-8000-000000000002', 0, 'invite', false),
  true, 'An owner can publish an invite-only draft');
SELECT is(public.publish_realtime_study_design('b2000000-0000-4000-8000-000000000001', 5, 'open', false),
  false, 'A running study cannot be published again');

RESET ROLE;
SELECT ok(NOT EXISTS (
  SELECT 1 FROM public.study_subject WHERE id = 'b2000000-0000-4000-8000-000000000003'
), 'Publishing deletes draft subjects');
SELECT ok(NOT EXISTS (
  SELECT 1 FROM public.subject_progress WHERE subject_id = 'b2000000-0000-4000-8000-000000000003'
), 'Publishing deletes draft subject progress');
SELECT ok((SELECT revoked_at IS NOT NULL FROM public.study_invite WHERE code = 'realtimeopen'),
  'Publishing an open study revokes draft invite codes');
SELECT ok((SELECT revoked_at IS NULL FROM public.study_invite WHERE code = 'realtimeinvite'),
  'Publishing an invite-only study preserves invite codes');

SELECT ok(EXISTS (
  SELECT 1 FROM pg_policies
  WHERE schemaname = 'realtime' AND tablename = 'messages'
    AND policyname = 'Only the server can send study design notifications'
    AND permissive = 'RESTRICTIVE' AND cmd = 'INSERT'
), 'The notification policy restricts client broadcasts');

-- Realtime can start without partitions until the first WebSocket connection.
-- Check the payload when this database has a partition that accepts messages.
SELECT CASE WHEN EXISTS (
  SELECT 1 FROM pg_inherits WHERE inhparent = 'realtime.messages'::regclass
) THEN
  ok(EXISTS (
    SELECT 1 FROM realtime.messages
    WHERE topic = 'study-design:b2000000-0000-4000-8000-000000000001'
      AND event = 'design_changed' AND extension = 'broadcast' AND private
      AND payload - 'id' = '{"revision":5}'::jsonb
      AND (NOT payload ? 'id' OR payload ->> 'id' = id::text)
  ), 'Publish sends only a revision on the private channel')
ELSE
  skip('Realtime partitions require a WebSocket connection', 1)
END;

SELECT CASE WHEN EXISTS (
  SELECT 1 FROM pg_inherits WHERE inhparent = 'realtime.messages'::regclass
) THEN
  ok(EXISTS (
    SELECT 1 FROM realtime.messages
    WHERE topic = 'study-design:b2000000-0000-4000-8000-000000000001'
      AND event = 'access_changed' AND extension = 'broadcast' AND private
      AND payload - 'id' = '{}'::jsonb
      AND (NOT payload ? 'id' OR payload ->> 'id' = id::text)
  ), 'Membership changes send no member data on the private channel')
ELSE
  skip('Realtime partitions require a WebSocket connection', 1)
END;

SELECT * FROM finish();
ROLLBACK;
