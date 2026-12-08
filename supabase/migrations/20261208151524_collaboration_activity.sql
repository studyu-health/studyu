CREATE TABLE private.collaboration_event (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  study_id uuid NOT NULL,
  actor_id uuid,
  account_id uuid,
  occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  kind text NOT NULL,
  before_values jsonb,
  after_values jsonb
);

CREATE INDEX collaboration_event_study_idx
  ON private.collaboration_event (study_id, id DESC);
CREATE INDEX collaboration_event_account_idx
  ON private.collaboration_event (study_id, account_id, id DESC);
CREATE INDEX collaboration_event_actor_idx
  ON private.collaboration_event (study_id, actor_id, id DESC);

CREATE TABLE private.collaboration_notice (
  event_id bigint PRIMARY KEY REFERENCES private.collaboration_event(id),
  recipient_id uuid NOT NULL,
  read_at timestamptz
);

CREATE INDEX collaboration_notice_recipient_idx
  ON private.collaboration_notice (recipient_id, event_id DESC);
CREATE INDEX collaboration_notice_unread_idx
  ON private.collaboration_notice (recipient_id) WHERE read_at IS NULL;

ALTER TABLE private.collaboration_event ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.collaboration_notice ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.collaboration_event, private.collaboration_notice
  FROM PUBLIC, anon, authenticated;

CREATE FUNCTION private.record_membership_activity()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  old_values jsonb;
  new_values jsonb;
  same_member boolean := false;
BEGIN
  IF TG_OP <> 'INSERT' THEN
    old_values := jsonb_build_object(
      'role', OLD.role, 'manage_invites', OLD.manage_invites,
      'monitor_progress', OLD.monitor_progress
    );
  END IF;
  IF TG_OP <> 'DELETE' THEN
    new_values := jsonb_build_object(
      'role', NEW.role, 'manage_invites', NEW.manage_invites,
      'monitor_progress', NEW.monitor_progress
    );
  END IF;
  IF TG_OP = 'UPDATE' THEN
    same_member := (OLD.study_id, OLD.account_id) = (NEW.study_id, NEW.account_id);
    IF same_member AND old_values = new_values THEN
      RETURN NULL;
    END IF;
  END IF;

  -- A change to the membership key revokes the old access and grants new access.
  WITH events AS (
    INSERT INTO private.collaboration_event
      (study_id, actor_id, account_id, kind, before_values, after_values)
    SELECT OLD.study_id, auth.uid(), OLD.account_id, 'access_revoked', old_values, NULL
    WHERE old_values IS NOT NULL AND NOT same_member
    UNION ALL
    SELECT NEW.study_id, auth.uid(), NEW.account_id,
      CASE WHEN same_member THEN 'access_changed' ELSE 'access_granted' END,
      CASE WHEN same_member THEN old_values END, new_values
    WHERE new_values IS NOT NULL
    RETURNING id, account_id
  )
  INSERT INTO private.collaboration_notice (event_id, recipient_id)
  SELECT id, account_id FROM events;

  RETURN NULL;
END;
$$;

CREATE FUNCTION private.record_invite_activity()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  old_values jsonb;
  new_values jsonb;
  event_kind text;
BEGIN
  IF TG_OP <> 'INSERT' THEN
    old_values := jsonb_build_object(
      'preselected_intervention_ids', OLD.preselected_intervention_ids,
      'revoked', OLD.revoked_at IS NOT NULL
    );
  END IF;
  IF TG_OP <> 'DELETE' THEN
    new_values := jsonb_build_object(
      'preselected_intervention_ids', NEW.preselected_intervention_ids,
      'revoked', NEW.revoked_at IS NOT NULL
    );
  END IF;

  IF TG_OP = 'DELETE' OR (TG_OP = 'UPDATE' AND NEW.study_id <> OLD.study_id) THEN
    IF OLD.revoked_at IS NULL THEN
      INSERT INTO private.collaboration_event
        (study_id, actor_id, kind, before_values, after_values)
      VALUES (OLD.study_id, auth.uid(), 'invite_revoked', old_values,
        old_values || jsonb_build_object('revoked', true));
    END IF;
    IF TG_OP = 'DELETE' THEN
      RETURN NULL;
    END IF;
    old_values := NULL;
  END IF;

  IF old_values = new_values THEN
    RETURN NULL;
  END IF;
  event_kind := CASE
    WHEN old_values IS NULL THEN 'invite_created'
    WHEN OLD.revoked_at IS NULL AND NEW.revoked_at IS NOT NULL THEN 'invite_revoked'
    WHEN OLD.revoked_at IS NOT NULL AND NEW.revoked_at IS NULL THEN 'invite_restored'
    ELSE 'invite_preselection_changed'
  END;
  INSERT INTO private.collaboration_event
    (study_id, actor_id, kind, before_values, after_values)
  VALUES (NEW.study_id, auth.uid(), event_kind, old_values, new_values);
  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.record_membership_activity(), private.record_invite_activity()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER record_membership_activity
AFTER INSERT OR UPDATE OR DELETE ON public.study_membership
FOR EACH ROW EXECUTE FUNCTION private.record_membership_activity();

CREATE TRIGGER record_invite_activity
AFTER INSERT OR UPDATE OR DELETE ON public.study_invite
FOR EACH ROW EXECUTE FUNCTION private.record_invite_activity();

CREATE FUNCTION private.list_collaboration_activity(study_uuid uuid, before_id bigint, page_size integer)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = ''
AS $$
  WITH viewer AS (
    SELECT u.account_id,
      private.owns_study(study_uuid) AS owns_study,
      EXISTS (
        SELECT 1 FROM public.study_membership m
        WHERE m.study_id = study_uuid AND m.account_id = u.account_id
      ) AS is_member
    FROM (SELECT auth.uid() AS account_id) u
    WHERE u.account_id IS NOT NULL
  )
  SELECT coalesce(jsonb_agg(to_jsonb(page) ORDER BY page.id DESC), '[]'::jsonb)
  FROM (
    SELECT e.id, e.kind, e.occurred_at, e.account_id,
      CASE WHEN v.owns_study OR v.is_member THEN e.actor_id END AS actor_id,
      CASE WHEN v.owns_study OR v.is_member THEN e.before_values END AS before_values,
      CASE WHEN v.owns_study OR v.is_member THEN e.after_values END AS after_values
    FROM viewer v
    JOIN private.collaboration_event e ON e.study_id = study_uuid
    WHERE (before_id IS NULL OR e.id < before_id)
      AND (v.owns_study OR e.account_id = v.account_id OR (v.is_member AND e.actor_id = v.account_id))
    ORDER BY e.id DESC
    LIMIT least(greatest(coalesce(page_size, 25), 1), 100)
  ) page;
$$;

CREATE FUNCTION private.get_collaboration_inbox()
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'unread_count', (
      SELECT count(*) FROM private.collaboration_notice
      WHERE recipient_id = (SELECT auth.uid()) AND read_at IS NULL
    ),
    'notices', coalesce((
      SELECT jsonb_agg(to_jsonb(recent) ORDER BY recent.id DESC)
      FROM (
        SELECT n.event_id AS id, e.kind, e.occurred_at, n.read_at IS NOT NULL AS is_read,
          s.id AS study_id, s.title AS study_title
        FROM private.collaboration_notice n
        JOIN private.collaboration_event e ON e.id = n.event_id
        LEFT JOIN public.study s ON s.id = e.study_id
          AND (
            s.user_id = n.recipient_id OR EXISTS (
              SELECT 1 FROM public.study_membership m
              WHERE m.study_id = s.id AND m.account_id = n.recipient_id
            )
          )
        WHERE n.recipient_id = (SELECT auth.uid())
        ORDER BY n.event_id DESC
        LIMIT 25
      ) recent
    ), '[]'::jsonb)
  );
$$;

CREATE FUNCTION private.read_collaboration_notices(notice_id bigint)
RETURNS void
LANGUAGE sql SECURITY DEFINER
SET search_path = ''
AS $$
  UPDATE private.collaboration_notice
  SET read_at = statement_timestamp()
  WHERE recipient_id = (SELECT auth.uid()) AND read_at IS NULL
    AND (notice_id IS NULL OR event_id = notice_id);
$$;

CREATE FUNCTION public.list_collaboration_activity(
  study_uuid uuid, before_id bigint DEFAULT NULL, page_size integer DEFAULT 25
)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path = ''
RETURN private.list_collaboration_activity(study_uuid, before_id, page_size);

CREATE FUNCTION public.get_collaboration_inbox()
RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path = ''
RETURN private.get_collaboration_inbox();

CREATE FUNCTION public.read_collaboration_notices(notice_id bigint DEFAULT NULL)
RETURNS void
LANGUAGE sql SECURITY INVOKER
SET search_path = ''
BEGIN ATOMIC
  SELECT private.read_collaboration_notices(notice_id);
END;

REVOKE ALL ON FUNCTION
  private.list_collaboration_activity(uuid, bigint, integer), private.get_collaboration_inbox(),
  private.read_collaboration_notices(bigint), public.list_collaboration_activity(uuid, bigint, integer),
  public.get_collaboration_inbox(), public.read_collaboration_notices(bigint)
FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION
  private.list_collaboration_activity(uuid, bigint, integer), private.get_collaboration_inbox(),
  private.read_collaboration_notices(bigint), public.list_collaboration_activity(uuid, bigint, integer),
  public.get_collaboration_inbox(), public.read_collaboration_notices(bigint)
TO authenticated;
