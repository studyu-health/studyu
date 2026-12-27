BEGIN;

CREATE FUNCTION public.normalize_invite_code(code text)
RETURNS text
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
    SELECT upper(btrim(code, E' \t\n\r\f\013'));
$$;

REVOKE EXECUTE ON FUNCTION public.normalize_invite_code(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.normalize_invite_code(text) TO authenticated, service_role;

-- Keep the existing foreign key and its delete action during the conversion.
LOCK TABLE public.study_invite, public.study_subject IN ACCESS EXCLUSIVE MODE;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM public.study_invite
        GROUP BY public.normalize_invite_code(code)
        HAVING count(*) > 1
    ) THEN
        RAISE EXCEPTION 'Resolve duplicate invite codes before converting them to uppercase';
    END IF;
END;
$$;

ALTER TABLE public.study_subject
    ALTER CONSTRAINT "study_subject_loginCode_fkey" DEFERRABLE;
SET CONSTRAINTS public."study_subject_loginCode_fkey" DEFERRED;

UPDATE public.study_invite
SET code = public.normalize_invite_code(code)
WHERE code <> public.normalize_invite_code(code);

UPDATE public.study_subject
SET invite_code = public.normalize_invite_code(invite_code)
WHERE invite_code <> public.normalize_invite_code(invite_code);

SET CONSTRAINTS public."study_subject_loginCode_fkey" IMMEDIATE;
ALTER TABLE public.study_subject
    ALTER CONSTRAINT "study_subject_loginCode_fkey" NOT DEFERRABLE;

-- Older clients can send the original input again when they save a subject.
CREATE FUNCTION public.set_normalized_invite_code()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
    IF TG_TABLE_NAME = 'study_invite' THEN
        NEW.code := public.normalize_invite_code(NEW.code);
    ELSE
        NEW.invite_code := public.normalize_invite_code(NEW.invite_code);
    END IF;
    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.set_normalized_invite_code() FROM PUBLIC, anon, authenticated;

CREATE TRIGGER normalize_invite_code
BEFORE INSERT OR UPDATE OF code ON public.study_invite
FOR EACH ROW EXECUTE FUNCTION public.set_normalized_invite_code();

CREATE TRIGGER normalize_invite_code
BEFORE INSERT OR UPDATE OF invite_code ON public.study_subject
FOR EACH ROW EXECUTE FUNCTION public.set_normalized_invite_code();

CREATE OR REPLACE FUNCTION public.get_study_record_from_invite(invite_code text)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'id', s.id,
    -- Study.fromJson requires user_id, but invite callers do not need the
    -- owner UUID. Return a neutral UUID instead of leaking editor identity.
    'user_id', '00000000-0000-0000-0000-000000000000',
    'title', s.title,
    'description', s.description,
    'participation', s.participation,
    'result_sharing', s.result_sharing,
    'contact', s.contact,
    'icon_name', s.icon_name,
    'published', s.published,
    'status', s.status,
    'questionnaire', s.questionnaire,
    'eligibility_criteria', s.eligibility_criteria,
    'consent', s.consent,
    'interventions', s.interventions,
    'observations', s.observations,
    'schedule', s.schedule,
    'report_specification', s.report_specification,
    'results', s.results,
    -- Editor emails are not participant-facing invite data.
    'collaborator_emails', '[]'::jsonb,
    'registry_published', s.registry_published,
    'preselected_intervention_ids', si.preselected_intervention_ids
  )
  FROM public.study s
  JOIN public.study_invite si ON si.study_id = s.id
  WHERE si.code = public.normalize_invite_code(invite_code);
$$;

COMMIT;
