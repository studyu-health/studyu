BEGIN;
SELECT plan(9);

SELECT tests.create_supabase_user('locale_owner', 'locale@studyu.test', NULL,
  '{"locale":"de","display_name":"Example"}'::jsonb);
SELECT tests.create_supabase_user('locale_unset', 'locale-unset@studyu.test', NULL,
  '{"display_name":"Unset","optional":null}'::jsonb);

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
SELECT ok(
  NOT (SELECT raw_user_meta_data ? 'locale' FROM auth.users
    WHERE id = tests.get_supabase_uid('locale_unset')),
  'An account can leave its language unset for UI and email fallback'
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

SELECT tests.authenticate_as('locale_unset');
SELECT public.patch_user_preferences(auth.uid(), '{"time_format":"h24"}');

RESET ROLE;
SELECT ok(
  NOT (SELECT raw_user_meta_data ? 'locale' FROM auth.users
    WHERE id = tests.get_supabase_uid('locale_unset')),
  'Profile updates do not create an explicit account language'
);
SELECT is(
  (SELECT raw_user_meta_data -> 'optional' FROM auth.users
   WHERE id = tests.get_supabase_uid('locale_unset')),
  'null'::jsonb, 'Unrelated null metadata stays unchanged'
);
SELECT is(
  (SELECT raw_user_meta_data ->> 'display_name' FROM auth.users
   WHERE id = tests.get_supabase_uid('locale_owner')),
  'Example', 'Profile updates preserve unrelated Auth metadata'
);

SELECT * FROM finish();
ROLLBACK;
