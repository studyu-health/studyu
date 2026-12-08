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
-- Leave an absent preference unset. The email template supplies its fallback.
WITH account_languages AS (
  SELECT account.id, coalesce(
    pg_temp.account_language(account.raw_user_meta_data -> 'locale'),
    pg_temp.account_language(profile.preferences -> 'lang')
  ) AS locale
  FROM auth.users AS account
  JOIN public."user" AS profile ON profile.id = account.id
)
UPDATE auth.users AS account
SET raw_user_meta_data = CASE WHEN account_languages.locale IS NULL
  THEN coalesce(account.raw_user_meta_data, '{}'::jsonb) - 'locale'
  ELSE coalesce(account.raw_user_meta_data, '{}'::jsonb)
    || jsonb_build_object('locale', account_languages.locale)
  END
FROM account_languages
WHERE account_languages.id = account.id;

UPDATE public."user"
SET preferences = preferences - 'lang'
WHERE preferences ? 'lang';

-- Old clients must not recreate a second account language.
ALTER TABLE public."user"
  ADD CONSTRAINT user_preferences_no_lang CHECK (NOT preferences ? 'lang');

DROP FUNCTION pg_temp.account_language(jsonb);

COMMIT;
