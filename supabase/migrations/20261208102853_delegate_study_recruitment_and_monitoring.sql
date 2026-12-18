BEGIN;

ALTER TABLE public.study_invite ADD COLUMN revoked_at timestamptz;

ALTER TABLE public.study_subject
  DROP CONSTRAINT "study_subject_loginCode_fkey",
  ADD CONSTRAINT "study_subject_loginCode_fkey"
    FOREIGN KEY (invite_code) REFERENCES public.study_invite(code);

CREATE POLICY "Clients can read active invite codes"
ON public.study_invite AS RESTRICTIVE FOR SELECT TO authenticated
USING (revoked_at IS NULL);

CREATE INDEX study_subject_invite_code_idx ON public.study_subject(invite_code)
WHERE invite_code IS NOT NULL;

CREATE INDEX study_subject_monitor_idx ON public.study_subject(study_id, started_at, id)
WHERE started_at IS NOT NULL;

CREATE INDEX subject_progress_subject_completed_idx
ON public.subject_progress(subject_id, completed_at);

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
  WHERE si.code = lower(trim(invite_code)) AND si.revoked_at IS NULL;
$$;

CREATE FUNCTION private.can_delegate_study_operation(study_uuid uuid, capability text)
RETURNS boolean
LANGUAGE sql STABLE
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.study s
    WHERE s.id = study_uuid AND s.user_id = (SELECT auth.uid())
  ) OR EXISTS (
    SELECT 1 FROM public.study_membership m
    WHERE m.study_id = study_uuid AND m.account_id = (SELECT auth.uid())
      AND CASE capability
        WHEN 'invites' THEN m.manage_invites
        WHEN 'monitor' THEN m.monitor_progress
        ELSE false
      END
  );
$$;

CREATE FUNCTION public.list_delegated_study_invites(
  study_uuid uuid, page_offset integer DEFAULT 0, page_size integer DEFAULT 50,
  search_query text DEFAULT NULL, sort_by_enrolled boolean DEFAULT false,
  ascending boolean DEFAULT true
)
RETURNS TABLE (
  code text, preselected_intervention_ids text[], study_invite_participant_count integer
)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.can_delegate_study_operation(study_uuid, 'invites') THEN
    RAISE EXCEPTION 'Invite management access is required' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT invites.code, invites.preselected_intervention_ids, invites.enrolled
  FROM (
    SELECT si.code, si.preselected_intervention_ids, (
      SELECT count(*)::integer FROM public.study_subject ss
      WHERE ss.study_id = si.study_id AND ss.invite_code = si.code AND NOT ss.is_deleted
    ) AS enrolled
    FROM public.study_invite si
    WHERE si.study_id = study_uuid AND si.revoked_at IS NULL
      AND strpos(si.code, coalesce(lower(btrim(search_query)), '')) > 0
  ) AS invites
  ORDER BY
    CASE WHEN sort_by_enrolled AND ascending THEN invites.enrolled END ASC,
    CASE WHEN sort_by_enrolled AND NOT ascending THEN invites.enrolled END DESC,
    CASE WHEN NOT sort_by_enrolled AND NOT ascending THEN invites.code END DESC,
    invites.code ASC
  LIMIT least(greatest(page_size, 1), 100) OFFSET greatest(page_offset, 0);
END;
$$;

CREATE FUNCTION public.count_delegated_study_invites(
  study_uuid uuid, search_query text DEFAULT NULL
)
RETURNS integer
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.can_delegate_study_operation(study_uuid, 'invites') THEN
    RAISE EXCEPTION 'Invite management access is required' USING ERRCODE = '42501';
  END IF;

  RETURN (
    SELECT count(*)::integer FROM public.study_invite si
    WHERE si.study_id = study_uuid AND si.revoked_at IS NULL
      AND strpos(si.code, coalesce(lower(btrim(search_query)), '')) > 0
  );
END;
$$;

CREATE FUNCTION public.save_delegated_study_invite(
  study_uuid uuid, requested_code text, intervention_ids text[] DEFAULT NULL,
  edit_existing boolean DEFAULT false
)
RETURNS text
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  target public.study;
  new_code text;
BEGIN
  -- Lock the study before the membership so a concurrent close waits.
  SELECT s.* INTO target FROM public.study s WHERE s.id = study_uuid FOR SHARE;
  IF target.user_id IS DISTINCT FROM (SELECT auth.uid()) THEN
    PERFORM 1 FROM public.study_membership m
    WHERE m.study_id = study_uuid AND m.account_id = (SELECT auth.uid())
      AND m.manage_invites
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Invite management access is required' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF target.id IS NULL OR target.participation <> 'invite'
    OR (target.status = 'closed' AND edit_existing IS NOT TRUE)
  THEN
    RAISE EXCEPTION 'This study does not accept invite code changes' USING ERRCODE = '42501';
  END IF;

  IF intervention_ids IS NOT NULL AND (
    cardinality(intervention_ids) <> 2
    OR array_ndims(intervention_ids) <> 1
    OR EXISTS (
      SELECT 1 FROM unnest(intervention_ids) AS selected(id)
      WHERE NOT EXISTS (
        SELECT 1 FROM jsonb_array_elements(target.interventions) AS intervention
        WHERE intervention->>'id' = selected.id
      )
    )
  ) THEN
    RAISE EXCEPTION 'Select two interventions from this study' USING ERRCODE = '22023';
  END IF;

  IF edit_existing THEN
    -- Preserve the exact code for existing records, including legacy codes.
    UPDATE public.study_invite si
    SET preselected_intervention_ids = intervention_ids
    WHERE si.study_id = study_uuid AND si.code = requested_code AND si.revoked_at IS NULL
    RETURNING si.code INTO new_code;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Active invite code not found' USING ERRCODE = 'P0002';
    END IF;
  ELSE
    new_code := lower(btrim(requested_code));
    IF new_code IS NULL OR char_length(new_code) NOT BETWEEN 8 AND 24 THEN
      RAISE EXCEPTION 'Invite codes must have 8 to 24 characters' USING ERRCODE = '22023';
    END IF;
    INSERT INTO public.study_invite (code, study_id, preselected_intervention_ids)
    VALUES (new_code, study_uuid, intervention_ids);
  END IF;
  RETURN new_code;
END;
$$;

CREATE FUNCTION public.revoke_delegated_study_invite(
  study_uuid uuid, invite_code text DEFAULT NULL
)
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  owner_id uuid;
BEGIN
  SELECT s.user_id INTO owner_id FROM public.study s WHERE s.id = study_uuid FOR SHARE;
  IF owner_id IS DISTINCT FROM (SELECT auth.uid()) THEN
    IF invite_code IS NULL THEN
      RAISE EXCEPTION 'Owner access is required to revoke all codes' USING ERRCODE = '42501';
    END IF;
    PERFORM 1 FROM public.study_membership m
    WHERE m.study_id = study_uuid AND m.account_id = (SELECT auth.uid())
      AND m.manage_invites
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Invite management access is required' USING ERRCODE = '42501';
    END IF;
  END IF;

  UPDATE public.study_invite si
  SET revoked_at = statement_timestamp()
  WHERE si.study_id = study_uuid AND si.revoked_at IS NULL
    AND (invite_code IS NULL OR si.code = invite_code);
  RETURN FOUND;
END;
$$;

CREATE FUNCTION public.list_delegated_study_progress(
  study_uuid uuid, page_offset integer DEFAULT 0, page_size integer DEFAULT 50
)
RETURNS TABLE (
  participant_id uuid, started_at timestamptz, dropped_out boolean,
  selected_intervention_ids text[], completed_tasks jsonb
)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.can_delegate_study_operation(study_uuid, 'monitor') THEN
    RAISE EXCEPTION 'Progress monitoring access is required' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT ss.id, ss.started_at, ss.is_deleted, ss.selected_intervention_ids,
    coalesce(progress.completed_tasks, '[]'::jsonb)
  FROM (
    SELECT subject.id, subject.started_at, subject.is_deleted, subject.selected_intervention_ids
    FROM public.study_subject subject
    WHERE subject.study_id = study_uuid AND subject.started_at IS NOT NULL
    ORDER BY subject.started_at, subject.id
    LIMIT least(greatest(page_size, 1), 100) OFFSET greatest(page_offset, 0)
  ) ss
  LEFT JOIN LATERAL (
    SELECT jsonb_agg(
      jsonb_build_object('task_id', p.task_id, 'completed_at', p.completed_at)
      ORDER BY p.completed_at, p.task_id
    ) AS completed_tasks
    FROM public.subject_progress p
    WHERE p.subject_id = ss.id
  ) progress ON true
  ORDER BY ss.started_at, ss.id;
END;
$$;

CREATE FUNCTION public.count_delegated_study_monitor_status(
  study_uuid uuid, study_duration_days integer, inactive_days integer, dropout_days integer
)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.can_delegate_study_operation(study_uuid, 'monitor') THEN
    RAISE EXCEPTION 'Progress monitoring access is required' USING ERRCODE = '42501';
  END IF;

  IF study_duration_days IS NULL OR study_duration_days < 0
    OR inactive_days IS NULL OR inactive_days < 0
    OR dropout_days IS NULL OR dropout_days < inactive_days
  THEN
    RAISE EXCEPTION 'Invalid monitoring durations' USING ERRCODE = '22023';
  END IF;

  RETURN (
    WITH activity AS (
      SELECT ss.is_deleted,
        ss.started_at > statement_timestamp() - study_duration_days * interval '24 hours' AS ongoing,
        coalesce(progress.completed_at, ss.started_at) AS last_activity
      FROM public.study_subject ss
      LEFT JOIN LATERAL (
        SELECT p.completed_at
        FROM public.subject_progress p
        WHERE p.subject_id = ss.id
        ORDER BY p.completed_at DESC
        LIMIT 1
      ) progress ON true
      WHERE ss.study_id = study_uuid AND ss.started_at IS NOT NULL
    ), classified AS (
      SELECT CASE
        WHEN is_deleted THEN 'dropout'
        WHEN NOT ongoing THEN 'completed'
        WHEN last_activity < statement_timestamp() - dropout_days * interval '24 hours' THEN 'dropout'
        WHEN last_activity < statement_timestamp() - inactive_days * interval '24 hours'
          AND last_activity > statement_timestamp() - dropout_days * interval '24 hours' THEN 'inactive'
        ELSE 'active'
      END AS status
      FROM activity
    )
    SELECT jsonb_build_object(
      'active', count(*) FILTER (WHERE status = 'active'),
      'inactive', count(*) FILTER (WHERE status = 'inactive'),
      'dropout', count(*) FILTER (WHERE status = 'dropout'),
      'completed', count(*) FILTER (WHERE status = 'completed')
    )
    FROM classified
  );
END;
$$;

REVOKE ALL ON FUNCTION private.can_delegate_study_operation(uuid, text),
  public.list_delegated_study_invites(uuid, integer, integer, text, boolean, boolean),
  public.count_delegated_study_invites(uuid, text),
  public.save_delegated_study_invite(uuid, text, text[], boolean),
  public.revoke_delegated_study_invite(uuid, text),
  public.list_delegated_study_progress(uuid, integer, integer),
  public.count_delegated_study_monitor_status(uuid, integer, integer, integer)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.list_delegated_study_invites(uuid, integer, integer, text, boolean, boolean),
  public.count_delegated_study_invites(uuid, text),
  public.save_delegated_study_invite(uuid, text, text[], boolean),
  public.revoke_delegated_study_invite(uuid, text),
  public.list_delegated_study_progress(uuid, integer, integer),
  public.count_delegated_study_monitor_status(uuid, integer, integer, integer)
  TO authenticated;

COMMIT;
