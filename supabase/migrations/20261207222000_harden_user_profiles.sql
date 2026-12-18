BEGIN;

-- Keep Auth signups and profile writes outside the migration transaction.
LOCK TABLE auth.users IN SHARE ROW EXCLUSIVE MODE;
LOCK TABLE public."user" IN ACCESS EXCLUSIVE MODE;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public."user" p
    LEFT JOIN auth.users a ON a.id = p.id WHERE a.id IS NULL
  ) THEN
    RAISE EXCEPTION 'User profiles without Auth accounts exist; resolve them before upgrading';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public."user"
    WHERE preferences IS NOT NULL AND jsonb_typeof(preferences) <> 'object'
  ) THEN
    RAISE EXCEPTION 'Non-object user preferences exist; review them before upgrading';
  END IF;
END;
$$;

UPDATE public."user" SET preferences = '{}'::jsonb WHERE preferences IS NULL;
ALTER TABLE public."user"
  ALTER COLUMN preferences SET DEFAULT '{}'::jsonb,
  ALTER COLUMN preferences SET NOT NULL,
  ADD CONSTRAINT user_preferences_object CHECK (jsonb_typeof(preferences) = 'object'),
  ADD CONSTRAINT user_auth_id_fkey FOREIGN KEY (id)
    REFERENCES auth.users(id) ON UPDATE RESTRICT ON DELETE RESTRICT;

-- Restore missing profiles with the existing Auth UUID. Do not copy identity data.
INSERT INTO public."user" (id)
SELECT a.id FROM auth.users a
WHERE NOT EXISTS (SELECT 1 FROM public."user" p WHERE p.id = a.id);

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public."user" (id) VALUES (NEW.id);
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated;

ALTER TABLE public."user" DROP COLUMN email;

DROP POLICY "Allow users to manage their own user" ON public."user";
CREATE POLICY "Users can read their own profile" ON public."user"
  FOR SELECT TO authenticated USING ((SELECT auth.uid()) = id);
REVOKE ALL ON TABLE public."user" FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public."user" TO authenticated;

CREATE FUNCTION public.patch_user_preferences(
  expected_user_id uuid,
  preferences_patch jsonb
)
RETURNS public."user"
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  account_id uuid := auth.uid();
  profile public."user";
  entry record;
  filtering jsonb;
  section text;
BEGIN
  IF account_id IS NULL OR expected_user_id IS DISTINCT FROM account_id THEN
    RAISE EXCEPTION 'The authenticated account does not match the profile'
      USING ERRCODE = '42501';
  END IF;
  IF preferences_patch IS NULL OR jsonb_typeof(preferences_patch) <> 'object' THEN
    RAISE EXCEPTION 'Preferences patch must be a JSON object' USING ERRCODE = '22023';
  END IF;
  FOR entry IN SELECT * FROM jsonb_each(preferences_patch) LOOP
    IF entry.key NOT IN ('lang', 'date_format', 'time_format', 'pinned_studies', 'study_filtering') THEN
      RAISE EXCEPTION 'Unknown preference key: %', entry.key USING ERRCODE = '22023';
    END IF;
    IF entry.value = 'null'::jsonb THEN CONTINUE; END IF;
    IF (entry.key = 'lang' AND jsonb_typeof(entry.value) <> 'string')
      OR (entry.key = 'date_format' AND entry.value NOT IN ('"iso"', '"european"', '"us"', '"german"'))
      OR (entry.key = 'time_format' AND entry.value NOT IN ('"h24"', '"h12"'))
      OR (entry.key = 'pinned_studies' AND jsonb_typeof(entry.value) <> 'array')
      OR (entry.key = 'study_filtering' AND jsonb_typeof(entry.value) <> 'object') THEN
      RAISE EXCEPTION 'Invalid value for preference: %', entry.key USING ERRCODE = '22023';
    END IF;
    IF entry.key = 'pinned_studies' THEN
      IF EXISTS (SELECT 1 FROM jsonb_array_elements(entry.value) AS elements(item) WHERE jsonb_typeof(item) <> 'string') THEN
        RAISE EXCEPTION 'Pinned study IDs must be strings' USING ERRCODE = '22023';
      END IF;
    END IF;
  END LOOP;

  -- Lock before reading, so concurrent patches start with the latest values.
  SELECT * INTO profile FROM public."user" WHERE id = account_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'User profile does not exist' USING ERRCODE = 'P0002';
  END IF;
  FOR entry IN SELECT * FROM jsonb_each(preferences_patch) LOOP
    IF entry.value = 'null'::jsonb THEN
      profile.preferences := profile.preferences - entry.key;
    ELSIF entry.key = 'study_filtering' THEN
      filtering := COALESCE(profile.preferences -> 'study_filtering', '{}'::jsonb);
      IF jsonb_typeof(filtering) <> 'object' THEN filtering := '{}'::jsonb; END IF;
      -- Each dashboard page is one setting. Replace its complete filter/sort.
      -- Preserve other pages and the unrelated custom preset list.
      FOREACH section IN ARRAY ARRAY['active_filters', 'active_sort'] LOOP
        IF entry.value ? section AND jsonb_typeof(entry.value -> section) = 'object' THEN
          entry.value := jsonb_set(entry.value, ARRAY[section],
            CASE WHEN jsonb_typeof(filtering -> section) = 'object'
              THEN filtering -> section ELSE '{}'::jsonb END || (entry.value -> section));
        END IF;
      END LOOP;
      profile.preferences := jsonb_set(profile.preferences, ARRAY[entry.key], filtering || entry.value);
    ELSE
      profile.preferences := jsonb_set(profile.preferences, ARRAY[entry.key], entry.value);
    END IF;
  END LOOP;
  UPDATE public."user" SET preferences = profile.preferences
  WHERE id = account_id RETURNING * INTO profile;
  RETURN profile;
END;
$$;
REVOKE ALL ON FUNCTION public.patch_user_preferences(uuid, jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.patch_user_preferences(uuid, jsonb) TO authenticated;

COMMENT ON FUNCTION public.patch_user_preferences(uuid, jsonb) IS
  'Patch the signed-in account preferences. Null removes a top-level key. Arrays and each dashboard page use last-writer-wins.';

COMMIT;
