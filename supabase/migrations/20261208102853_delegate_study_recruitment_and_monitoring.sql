BEGIN;

ALTER TABLE public.study_subject
  DROP CONSTRAINT "study_subject_loginCode_fkey",
  ADD CONSTRAINT "study_subject_loginCode_fkey"
    FOREIGN KEY (invite_code) REFERENCES public.study_invite(code) ON DELETE SET NULL;

CREATE INDEX study_subject_invite_code_idx ON public.study_subject(invite_code)
WHERE invite_code IS NOT NULL;

CREATE INDEX study_subject_monitor_idx ON public.study_subject(study_id, id)
WHERE NOT is_deleted;

CREATE INDEX subject_progress_subject_completed_idx
ON public.subject_progress(subject_id, completed_at);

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
  study_uuid uuid, page_offset integer DEFAULT 0, page_size integer DEFAULT 50
)
RETURNS TABLE (code text, redeemed boolean)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.can_delegate_study_operation(study_uuid, 'invites') THEN
    RAISE EXCEPTION 'Invite management access is required' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT si.code, EXISTS (
    SELECT 1 FROM public.study_subject ss
    WHERE ss.study_id = si.study_id AND ss.invite_code = si.code
  )
  FROM public.study_invite si
  WHERE si.study_id = study_uuid
  ORDER BY si.code
  LIMIT least(greatest(page_size, 1), 100) OFFSET greatest(page_offset, 0);
END;
$$;

CREATE FUNCTION public.create_delegated_study_invite(study_uuid uuid)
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

  IF target.id IS NULL OR target.participation <> 'invite' OR target.status = 'closed' THEN
    RAISE EXCEPTION 'This study does not accept new invite codes' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.study_invite (code, study_id)
  VALUES (replace(gen_random_uuid()::text, '-', ''), study_uuid)
  RETURNING code INTO new_code;
  RETURN new_code;
END;
$$;

CREATE FUNCTION public.revoke_delegated_study_invite(study_uuid uuid, invite_code text)
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  owner_id uuid;
BEGIN
  SELECT s.user_id INTO owner_id FROM public.study s WHERE s.id = study_uuid FOR SHARE;
  IF owner_id IS DISTINCT FROM (SELECT auth.uid()) THEN
    PERFORM 1 FROM public.study_membership m
    WHERE m.study_id = study_uuid AND m.account_id = (SELECT auth.uid())
      AND m.manage_invites
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Invite management access is required' USING ERRCODE = '42501';
    END IF;
  END IF;

  DELETE FROM public.study_invite si
  WHERE si.study_id = study_uuid AND si.code = invite_code;
  RETURN FOUND;
END;
$$;

CREATE FUNCTION public.list_delegated_study_progress(
  study_uuid uuid, page_offset integer DEFAULT 0, page_size integer DEFAULT 50
)
RETURNS TABLE (
  participant_label text, enrollment_date date, latest_activity_date date, completed_tasks integer
)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.can_delegate_study_operation(study_uuid, 'monitor') THEN
    RAISE EXCEPTION 'Progress monitoring access is required' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    substr(md5(ss.study_id::text || ':' || ss.id::text), 1, 16),
    (ss.started_at AT TIME ZONE 'UTC')::date,
    (max(p.completed_at) AT TIME ZONE 'UTC')::date,
    count(p.completed_at)::integer
  FROM (
    SELECT subject.id, subject.study_id, subject.started_at
    FROM public.study_subject subject
    WHERE subject.study_id = study_uuid AND NOT subject.is_deleted
    ORDER BY subject.id
    LIMIT least(greatest(page_size, 1), 100) OFFSET greatest(page_offset, 0)
  ) ss
  LEFT JOIN public.subject_progress p ON p.subject_id = ss.id
  GROUP BY ss.id, ss.study_id, ss.started_at
  ORDER BY ss.id;
END;
$$;

REVOKE ALL ON FUNCTION private.can_delegate_study_operation(uuid, text),
  public.list_delegated_study_invites(uuid, integer, integer),
  public.create_delegated_study_invite(uuid),
  public.revoke_delegated_study_invite(uuid, text),
  public.list_delegated_study_progress(uuid, integer, integer)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.list_delegated_study_invites(uuid, integer, integer),
  public.create_delegated_study_invite(uuid),
  public.revoke_delegated_study_invite(uuid, text),
  public.list_delegated_study_progress(uuid, integer, integer)
  TO authenticated;

COMMIT;
