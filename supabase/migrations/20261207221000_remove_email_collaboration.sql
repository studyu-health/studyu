BEGIN;

-- Prevent writes between the data check and the column removal.
LOCK TABLE public.study IN ACCESS EXCLUSIVE MODE;

-- Fail closed rather than silently revoke access if an installation used the
-- legacy field despite the disabled collaboration UI.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.study WHERE cardinality(collaborator_emails) > 0) THEN
    RAISE EXCEPTION 'Legacy collaborator emails exist; review and resolve study access before upgrading';
  END IF;
END;
$$;

-- Keep the signature used by existing RLS policies and computed queries.
CREATE OR REPLACE FUNCTION public.can_edit(user_id uuid, study_param public.study)
RETURNS boolean
LANGUAGE sql STABLE
SET search_path = ''
AS $$
  SELECT study_param.user_id = user_id;
$$;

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
    'registry_published', s.registry_published,
    'preselected_intervention_ids', si.preselected_intervention_ids
  )
  FROM public.study s
  JOIN public.study_invite si ON si.study_id = s.id
  WHERE invite_code = si.code;
$$;

ALTER TABLE public.study DROP COLUMN collaborator_emails;

COMMIT;
