BEGIN;

-- Prevent writes between the data check and the column removal.
LOCK TABLE public.study IN ACCESS EXCLUSIVE MODE;

-- Require a review of existing collaborator lists before removing them.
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
    'results', CASE WHEN s.result_sharing = 'public' OR s.user_id = auth.uid()
      THEN s.results ELSE '[]'::jsonb END,
    'registry_published', s.registry_published,
    'preselected_intervention_ids', si.preselected_intervention_ids
  )
  FROM public.study s
  JOIN public.study_invite si ON si.study_id = s.id
  WHERE si.code = lower(trim(invite_code));
$$;

ALTER TABLE public.study DROP COLUMN collaborator_emails;

CREATE SCHEMA IF NOT EXISTS private;

CREATE TABLE public.study_membership (
  study_id uuid NOT NULL REFERENCES public.study(id) ON DELETE CASCADE,
  account_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('viewer', 'editor')),
  manage_invites boolean NOT NULL DEFAULT false,
  monitor_progress boolean NOT NULL DEFAULT false,
  PRIMARY KEY (study_id, account_id)
);

CREATE INDEX study_membership_account_idx ON public.study_membership(account_id);
ALTER TABLE public.study_membership ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.study_membership FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.study_membership TO authenticated;

CREATE FUNCTION private.owns_study(study_uuid uuid)
RETURNS boolean
LANGUAGE sql STABLE
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.study s
    WHERE s.id = study_uuid AND s.user_id = (SELECT auth.uid())
  );
$$;

REVOKE ALL ON FUNCTION private.owns_study(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.owns_study(uuid) TO authenticated;

CREATE POLICY "Owners and members can read permissions"
ON public.study_membership FOR SELECT TO authenticated
USING (account_id = (SELECT auth.uid()) OR private.owns_study(study_id));

CREATE POLICY "Owners can grant study access"
ON public.study_membership FOR INSERT TO authenticated
WITH CHECK (account_id <> (SELECT auth.uid()) AND private.owns_study(study_id));

CREATE POLICY "Owners can change study access"
ON public.study_membership FOR UPDATE TO authenticated
USING (private.owns_study(study_id))
WITH CHECK (account_id <> (SELECT auth.uid()) AND private.owns_study(study_id));

CREATE POLICY "Owners can revoke study access"
ON public.study_membership FOR DELETE TO authenticated
USING (private.owns_study(study_id));

CREATE FUNCTION private.grant_study_access_by_email(
  study_uuid uuid, recipient_email text, member_role text,
  can_manage_invites boolean, can_monitor_progress boolean
)
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  recipient_id uuid;
BEGIN
  IF NOT private.owns_study(study_uuid) THEN
    RAISE EXCEPTION 'Study owner access is required' USING ERRCODE = '42501';
  END IF;

  BEGIN
    SELECT u.id INTO STRICT recipient_id
    FROM auth.users u
    WHERE lower(u.email) = lower(btrim(recipient_email))
      AND u.deleted_at IS NULL
      AND length(btrim(recipient_email)) > 0;
  EXCEPTION
    WHEN no_data_found THEN RETURN false;
    WHEN too_many_rows THEN
      RAISE EXCEPTION 'More than one account uses this email' USING ERRCODE = '21000';
  END;

  IF recipient_id = (SELECT auth.uid()) THEN
    RAISE EXCEPTION 'The owner already has access' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.study_membership (study_id, account_id, role, manage_invites, monitor_progress)
  VALUES (study_uuid, recipient_id, member_role, can_manage_invites, can_monitor_progress);

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION private.grant_study_access_by_email(uuid, text, text, boolean, boolean)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.grant_study_access_by_email(uuid, text, text, boolean, boolean)
  TO authenticated;

CREATE FUNCTION public.grant_study_access_by_email(
  study_uuid uuid, recipient_email text, member_role text,
  can_manage_invites boolean, can_monitor_progress boolean
)
RETURNS boolean
LANGUAGE sql SECURITY INVOKER
SET search_path = ''
RETURN private.grant_study_access_by_email(
  study_uuid, recipient_email, member_role, can_manage_invites, can_monitor_progress
);

REVOKE ALL ON FUNCTION public.grant_study_access_by_email(uuid, text, text, boolean, boolean)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.grant_study_access_by_email(uuid, text, text, boolean, boolean)
  TO authenticated;

-- Include only the fields needed to design and preview a study.
CREATE FUNCTION private.study_design(s public.study, m public.study_membership)
RETURNS jsonb
LANGUAGE sql STABLE
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'id', s.id,
    'user_id', s.user_id,
    'title', s.title,
    'description', s.description,
    'contact', s.contact,
    'icon_name', s.icon_name,
    'status', s.status,
    'participation', s.participation,
    'registry_published', s.registry_published,
    'result_sharing', s.result_sharing,
    'questionnaire', s.questionnaire,
    'eligibility_criteria', s.eligibility_criteria,
    'consent', s.consent,
    'interventions', s.interventions,
    'observations', s.observations,
    'schedule', s.schedule,
    'report_specification', s.report_specification,
    'membership_role', m.role,
    'manage_invites', m.manage_invites,
    'monitor_progress', m.monitor_progress
  );
$$;

CREATE FUNCTION public.get_shared_study_design(study_uuid uuid)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT private.study_design(s, m)
  FROM public.study s
  JOIN public.study_membership m ON m.study_id = s.id
  WHERE s.id = study_uuid AND m.account_id = (SELECT auth.uid());
$$;

CREATE FUNCTION public.save_shared_study_design(study_uuid uuid, design jsonb)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  membership public.study_membership;
  saved public.study;
BEGIN
  PERFORM 1
  FROM public.study s
  JOIN public.study_membership m ON m.study_id = s.id
  WHERE s.id = study_uuid AND s.status = 'draft'
    AND m.account_id = (SELECT auth.uid()) AND m.role = 'editor'
  FOR NO KEY UPDATE OF s;

  SELECT m.* INTO membership
  FROM public.study_membership m
  WHERE m.study_id = study_uuid AND m.account_id = (SELECT auth.uid())
    AND m.role = 'editor'
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Editor access is required' USING ERRCODE = '42501';
  END IF;

  UPDATE public.study s SET
    title = draft.title,
    description = draft.description,
    contact = draft.contact,
    icon_name = draft.icon_name,
    questionnaire = draft.questionnaire,
    eligibility_criteria = draft.eligibility_criteria,
    consent = draft.consent,
    interventions = draft.interventions,
    observations = draft.observations,
    schedule = draft.schedule,
    report_specification = draft.report_specification
  FROM jsonb_populate_record(NULL::public.study, design) draft
  WHERE s.id = study_uuid AND s.status = 'draft' AND s.user_id <> membership.account_id
  RETURNING s.* INTO saved;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Only a draft study can be edited' USING ERRCODE = '42501';
  END IF;

  RETURN private.study_design(saved, membership);
END;
$$;

REVOKE ALL ON FUNCTION private.study_design(public.study, public.study_membership)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_shared_study_design(uuid),
  public.save_shared_study_design(uuid, jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_shared_study_design(uuid),
  public.save_shared_study_design(uuid, jsonb) TO authenticated;

CREATE FUNCTION private.shared_study_cards()
RETURNS TABLE (
  id uuid, user_id uuid, title text, description text, contact jsonb,
  participation public.participation, result_sharing public.result_sharing,
  status public.study_status, registry_published boolean, created_at timestamptz,
  membership_role text, manage_invites boolean, monitor_progress boolean
)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT s.id, s.user_id, s.title, s.description, s.contact,
    s.participation, s.result_sharing, s.status, s.registry_published, s.created_at,
    m.role, m.manage_invites, m.monitor_progress
  FROM public.study_membership m
  JOIN public.study s ON s.id = m.study_id
  WHERE m.account_id = (SELECT auth.uid());
$$;

REVOKE ALL ON FUNCTION private.shared_study_cards() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.shared_study_cards() TO authenticated;

CREATE VIEW public.designer_study_cards WITH (security_invoker = true) AS
SELECT
  coalesce(s.id, shared.id) AS id,
  coalesce(s.user_id, shared.user_id) AS user_id,
  coalesce(s.title, shared.title) AS title,
  coalesce(s.description, shared.description) AS description,
  coalesce(s.contact, shared.contact) AS contact,
  coalesce(s.participation, shared.participation) AS participation,
  coalesce(s.result_sharing, shared.result_sharing) AS result_sharing,
  coalesce(s.status, shared.status) AS status,
  coalesce(s.registry_published, shared.registry_published) AS registry_published,
  coalesce(s.created_at, shared.created_at) AS created_at,
  CASE WHEN s.id IS NOT NULL THEN public.study_participant_count(s) END AS study_participant_count,
  CASE WHEN s.id IS NOT NULL THEN public.study_ended_count(s) END AS study_ended_count,
  CASE WHEN s.id IS NOT NULL THEN public.active_subject_count(s) END AS active_subject_count,
  shared.membership_role,
  shared.manage_invites,
  shared.monitor_progress
FROM public.study s
FULL JOIN private.shared_study_cards() shared ON shared.id = s.id;

REVOKE ALL ON public.designer_study_cards FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.designer_study_cards TO authenticated;

COMMIT;
