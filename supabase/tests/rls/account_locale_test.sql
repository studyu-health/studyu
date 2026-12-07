BEGIN;
SELECT plan(6);

SELECT tests.create_supabase_user('locale_owner', 'locale@studyu.test', NULL,
  '{"locale":"de","display_name":"Example"}'::jsonb);

SELECT is(
  (SELECT raw_user_meta_data ->> 'locale' FROM auth.users
   WHERE id = tests.get_supabase_uid('locale_owner')),
  'de', 'New account locale stays in Auth metadata'
);
SELECT is(
  (SELECT preferences FROM public."user" WHERE id = tests.get_supabase_uid('locale_owner')),
  '{}'::jsonb, 'The profile contains no duplicate language'
);
SELECT ok(
  NOT EXISTS (SELECT 1 FROM public."user" WHERE preferences ? 'lang'),
  'No migrated profile retains the legacy language key'
);

SELECT tests.authenticate_as('locale_owner');
SELECT throws_ok(
  $$SELECT public.patch_user_preferences(auth.uid(), '{"lang":"ko"}')$$,
  '23514', NULL, 'Old clients cannot recreate the legacy language'
);
SELECT is(
  (public.patch_user_preferences(auth.uid(), '{"date_format":"german"}')).preferences ->> 'date_format',
  'german', 'Other preferences still use the profile RPC'
);

RESET ROLE;
SELECT is(
  (SELECT raw_user_meta_data ->> 'display_name' FROM auth.users
   WHERE id = tests.get_supabase_uid('locale_owner')),
  'Example', 'Profile updates preserve unrelated Auth metadata'
);

SELECT * FROM finish();
ROLLBACK;
