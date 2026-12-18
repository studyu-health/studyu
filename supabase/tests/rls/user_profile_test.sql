BEGIN;
SELECT plan(31);

SELECT tests.create_supabase_user('profile_owner', 'profile-owner@studyu.test');
SELECT tests.create_supabase_user('profile_other', 'profile-other@studyu.test');

SELECT is(
  (SELECT preferences FROM public."user" WHERE id = tests.get_supabase_uid('profile_owner')),
  '{}'::jsonb, 'Auth creates a profile with empty preferences'
);
SELECT hasnt_column('public', 'user', 'email', 'Auth is the only account email store');
SELECT col_not_null('public', 'user', 'preferences', 'Preferences cannot be SQL NULL');
SELECT throws_ok(
  $$INSERT INTO public."user" (id) VALUES ('00000000-0000-4000-8000-000000000099')$$,
  '23503', NULL, 'Profiles require an existing Auth UUID'
);
SELECT throws_ok(
  $$UPDATE public."user" SET preferences = '[]'::jsonb WHERE id = tests.get_supabase_uid('profile_owner')$$,
  '23514', NULL, 'Preferences must be an object'
);
SELECT throws_ok(
  $$DELETE FROM auth.users WHERE id = (SELECT tests.get_supabase_uid('profile_owner'))$$,
  '23503', NULL, 'Auth deletion cannot cascade into research profiles'
);

UPDATE public."user" SET preferences = '{"future_preference":{"keep":true}}'
WHERE id = tests.get_supabase_uid('profile_owner');

SELECT tests.authenticate_as('profile_owner');
SELECT is((SELECT count(*) FROM public."user"), 1::bigint, 'Only the current profile is visible');
SELECT is((SELECT id FROM public."user"), auth.uid(), 'The visible UUID matches Auth');
SELECT throws_ok(
  $$INSERT INTO public."user" (id) VALUES (auth.uid())$$,
  '42501', 'permission denied for table user', 'Clients cannot create profiles'
);
SELECT throws_ok(
  $$DELETE FROM public."user" WHERE id = auth.uid()$$,
  '42501', 'permission denied for table user', 'Clients cannot delete profiles'
);
SELECT throws_ok(
  $$UPDATE public."user" SET preferences = '{}' WHERE id = auth.uid()$$,
  '42501', 'permission denied for table user', 'Clients cannot replace all preferences'
);
SELECT throws_ok(
  $$UPDATE public."user" SET id = tests.get_supabase_uid('profile_other') WHERE id = auth.uid()$$,
  '42501', 'permission denied for table user', 'Clients cannot change the profile UUID'
);
SELECT throws_ok(
  $$SELECT public.patch_user_preferences(tests.get_supabase_uid('profile_other'), '{"lang":"de"}')$$,
  '42501', 'The authenticated account does not match the profile', 'A patch cannot target another account'
);
SELECT throws_ok(
  $$SELECT public.patch_user_preferences(auth.uid(), '[]')$$,
  '22023', 'Preferences patch must be a JSON object', 'Array patches are rejected'
);
SELECT throws_ok(
  $$SELECT public.patch_user_preferences(auth.uid(), '{"email":"attacker@example.com"}')$$,
  '22023', 'Unknown preference key: email', 'Identity fields are not preferences'
);
SELECT throws_ok(
  $$SELECT public.patch_user_preferences(auth.uid(), '{"date_format":"invalid"}')$$,
  '22023', 'Invalid value for preference: date_format', 'Invalid enum values are rejected'
);
SELECT throws_ok(
  $$SELECT public.patch_user_preferences(auth.uid(), '{"pinned_studies":[42]}')$$,
  '22023', 'Pinned study IDs must be strings', 'Pinned study IDs have the expected type'
);
SELECT throws_ok(
  $$SELECT public.patch_user_preferences(auth.uid(), '{"study_filtering":false}')$$,
  '22023', 'Invalid value for preference: study_filtering', 'Filter settings must be an object'
);

SELECT is(
  (public.patch_user_preferences(auth.uid(), '{"date_format":"german"}')).preferences ->> 'date_format',
  'german', 'A valid patch updates the requested preference'
);
SELECT is(
  (public.patch_user_preferences(auth.uid(), '{"time_format":"h12"}')).preferences ->> 'date_format',
  'german', 'A separate patch preserves the previous date format'
);
SELECT is(
  (SELECT preferences -> 'future_preference' FROM public."user"),
  '{"keep":true}'::jsonb, 'Patches preserve unknown existing preferences'
);
SELECT ok(
  NOT ((public.patch_user_preferences(auth.uid(), '{"date_format":null}')).preferences ? 'date_format'),
  'JSON null resets a preference to its default'
);
SELECT is(
  (SELECT preferences ->> 'time_format' FROM public."user"),
  'h12', 'Resetting one preference preserves unrelated values'
);
SELECT public.patch_user_preferences(auth.uid(),
  '{"study_filtering":{"active_filters":{"owned":{"preset_id":"first"}},"custom_presets":[]}}');
SELECT public.patch_user_preferences(auth.uid(),
  '{"study_filtering":{"active_sort":{"owned":{"sort_column":"title","sort_ascending":true}}}}');
SELECT public.patch_user_preferences(auth.uid(),
  '{"study_filtering":{"active_filters":{"public":{"preset_id":"second"}}}}');
SELECT is(
  (SELECT preferences #>> '{study_filtering,active_filters,owned,preset_id}' FROM public."user"),
  'first', 'An update on another page preserves the current filter'
);
SELECT is(
  (SELECT preferences #>> '{study_filtering,active_sort,owned,sort_column}' FROM public."user"),
  'title', 'Filter updates preserve sorting'
);
SELECT public.patch_user_preferences(auth.uid(),
  '{"study_filtering":{"active_filters":{"owned":{"preset_id":null,"filter_group":null}}}}');
SELECT is(
  (SELECT preferences #> '{study_filtering,active_filters,owned}' FROM public."user"),
  '{"preset_id":null,"filter_group":null}'::jsonb, 'A complete page selection can be cleared'
);

SELECT tests.authenticate_as('profile_other');
SELECT is((SELECT preferences FROM public."user"), '{}'::jsonb, 'Another profile remains unchanged');

SELECT tests.clear_authentication();
SELECT throws_ok('SELECT * FROM public."user"', '42501', 'permission denied for table user',
  'Anonymous clients cannot read profiles');
SELECT throws_ok(
  $$SELECT public.patch_user_preferences(NULL, '{}')$$,
  '42501', 'permission denied for function patch_user_preferences', 'Anonymous clients cannot patch preferences'
);
SELECT set_config('role', 'authenticated', true);
SELECT throws_ok(
  $$SELECT public.patch_user_preferences(NULL, '{}')$$,
  '42501', 'The authenticated account does not match the profile', 'An authenticated role still needs an account claim'
);

SELECT set_config('role', 'postgres', true);
DELETE FROM public."user" WHERE id = tests.get_supabase_uid('profile_other');
SELECT tests.authenticate_as('profile_other');
SELECT throws_ok(
  $$SELECT public.patch_user_preferences(auth.uid(), '{}')$$,
  'P0002', 'User profile does not exist', 'The RPC does not create missing profiles'
);

SELECT * FROM finish();
ROLLBACK;
