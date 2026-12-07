BEGIN;

-- Keep the backfill and removal in one transaction. Preserve account UUIDs.
LOCK TABLE auth.users, public."user" IN SHARE ROW EXCLUSIVE MODE;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM auth.users
    WHERE raw_user_meta_data IS NOT NULL
      AND jsonb_typeof(raw_user_meta_data) <> 'object'
  ) THEN
    RAISE EXCEPTION 'Auth metadata must be a JSON object before migrating account languages';
  END IF;
END;
$$;

-- A temporary helper keeps normalization identical for both old locations.
CREATE FUNCTION pg_temp.account_language(value jsonb)
RETURNS text
LANGUAGE sql IMMUTABLE
SET search_path = ''
AS $$
  SELECT CASE WHEN jsonb_typeof(value) = 'string' THEN
    CASE lower(split_part(replace(btrim(value #>> '{}'), '_', '-'), '-', 1))
      WHEN 'en' THEN 'en'
      WHEN 'de' THEN 'de'
      WHEN 'ko' THEN 'ko'
    END
  END;
$$;

-- Preserve an existing supported Auth preference before using the old value.
-- Merge one key so unrelated metadata stays unchanged.
UPDATE auth.users AS account
SET raw_user_meta_data = coalesce(account.raw_user_meta_data, '{}'::jsonb)
  || jsonb_build_object('locale', coalesce(
    pg_temp.account_language(account.raw_user_meta_data -> 'locale'),
    pg_temp.account_language(profile.preferences -> 'lang'),
    'en'
  ))
FROM public."user" AS profile
WHERE profile.id = account.id;

UPDATE public."user"
SET preferences = preferences - 'lang'
WHERE preferences ? 'lang';

-- Old clients must not recreate a second account language.
ALTER TABLE public."user"
  ADD CONSTRAINT user_preferences_no_lang CHECK (NOT preferences ? 'lang');

DROP FUNCTION pg_temp.account_language(jsonb);

COMMIT;
