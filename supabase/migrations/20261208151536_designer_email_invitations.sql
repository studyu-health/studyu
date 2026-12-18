BEGIN;

DROP FUNCTION public.grant_study_access_by_email(uuid, text, text, boolean, boolean);
DROP FUNCTION private.grant_study_access_by_email(uuid, text, text, boolean, boolean);
DROP POLICY "Owners can grant study access" ON public.study_membership;
REVOKE INSERT, UPDATE ON public.study_membership FROM authenticated;
GRANT UPDATE (role, manage_invites, monitor_progress) ON public.study_membership TO authenticated;
ALTER TABLE public.study_membership ADD COLUMN grant_id uuid NOT NULL DEFAULT gen_random_uuid();

CREATE TABLE private.designer_email_proof (
  account_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  email text NOT NULL,
  PRIMARY KEY (account_id, email)
);

CREATE TABLE private.designer_email_verification (
  account_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email text NOT NULL,
  token_hash bytea NOT NULL,
  sent_at timestamptz NOT NULL,
  expires_at timestamptz NOT NULL
);

CREATE TABLE private.designer_email_change (
  account_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  old_email text NOT NULL,
  new_email text NOT NULL,
  password_hash bytea NOT NULL,
  token_hash bytea NOT NULL,
  sent_at timestamptz NOT NULL,
  expires_at timestamptz NOT NULL,
  approved_until timestamptz,
  approved_session uuid,
  consumed_at timestamptz
);

CREATE TABLE private.designer_email_limits (
  account_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  action text NOT NULL,
  window_start timestamptz NOT NULL,
  attempts integer NOT NULL,
  PRIMARY KEY (account_id, action)
);

CREATE TABLE private.study_sharing_invitation (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  study_id uuid NOT NULL REFERENCES public.study(id) ON DELETE CASCADE,
  email text NOT NULL,
  role text NOT NULL CHECK (role IN ('viewer', 'editor')),
  manage_invites boolean NOT NULL,
  monitor_progress boolean NOT NULL,
  token_hash bytea NOT NULL UNIQUE,
  requested_at timestamptz NOT NULL DEFAULT now(),
  sent_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  delivery_failed boolean NOT NULL DEFAULT false,
  response text CHECK (response IN ('accepted', 'declined', 'cancelled')),
  accepted_grant_id uuid
);

CREATE UNIQUE INDEX study_sharing_invitation_pending_idx
  ON private.study_sharing_invitation(study_id, email) WHERE response IS NULL;
CREATE INDEX study_sharing_invitation_recipient_idx
  ON private.study_sharing_invitation(email, requested_at DESC) WHERE response IS NULL;
CREATE INDEX study_sharing_invitation_study_idx ON private.study_sharing_invitation(study_id);

ALTER TABLE private.study_sharing_invitation ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.designer_email_proof ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.designer_email_verification ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.designer_email_change ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.designer_email_limits ENABLE ROW LEVEL SECURITY;

CREATE FUNCTION private.designer_email_valid(address text)
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path = ''
RETURN coalesce(length(address) <= 254 AND address ~
  '^[a-z0-9!#$%&''*+/=?^_`{|}~-]+([.][a-z0-9!#$%&''*+/=?^_`{|}~-]+)*@[a-z0-9]([a-z0-9-]*[a-z0-9])?([.][a-z0-9]([a-z0-9-]*[a-z0-9])?)*$', false);

CREATE FUNCTION private.designer_email_eligible(address text)
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path = ''
RETURN private.designer_email_valid(address) AND address NOT LIKE '%@fake-studyu-email-domain.com';

CREATE FUNCTION private.take_designer_email_quota(account uuid, operation text, max_attempts int, duration interval)
RETURNS boolean LANGUAGE sql SET search_path = '' AS $$
  WITH attempt AS (
    INSERT INTO private.designer_email_limits AS limits VALUES (account, operation, now(), 1)
    ON CONFLICT (account_id, action) DO UPDATE
    SET window_start = CASE WHEN limits.window_start <= now() - duration THEN now() ELSE limits.window_start END,
        attempts = CASE WHEN limits.window_start <= now() - duration THEN 1 ELSE limits.attempts + 1 END
    WHERE limits.window_start <= now() - duration OR limits.attempts < max_attempts
    RETURNING 1
  ) SELECT EXISTS (SELECT 1 FROM attempt);
$$;

CREATE FUNCTION private.sharing_invitation_preview(invitation private.study_sharing_invitation)
RETURNS jsonb LANGUAGE sql STABLE SET search_path = '' AS $$
  SELECT jsonb_build_object('id', invitation.id, 'title', s.title, 'role', invitation.role,
    'manage_invites', invitation.manage_invites, 'monitor_progress', invitation.monitor_progress)
  FROM public.study s WHERE s.id = invitation.study_id;
$$;

-- Cancel native requests issued before the guard took effect.
UPDATE auth.users SET email_change = '', email_change_token_new = '', email_change_token_current = '',
  email_change_confirm_status = 0
WHERE coalesce(email_change, '') <> '';

CREATE FUNCTION private.guard_designer_email_change()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  old_address text := lower(btrim(OLD.email));
  new_address text := lower(btrim(NEW.email));
BEGIN
  IF coalesce(NEW.email_change, '') <> '' AND (
    NEW.email_change IS DISTINCT FROM OLD.email_change OR
    NEW.email_change_token_new IS DISTINCT FROM OLD.email_change_token_new OR
    NEW.email_change_token_current IS DISTINCT FROM OLD.email_change_token_current
  ) THEN
    RAISE EXCEPTION 'Use Designer to request an email change' USING ERRCODE = '42501';
  END IF;

  IF old_address IS NOT DISTINCT FROM new_address OR NEW.deleted_at IS NOT NULL THEN
    RETURN NEW;
  END IF;

  UPDATE private.designer_email_change c SET consumed_at = now(), approved_until = NULL, approved_session = NULL
  WHERE c.account_id = OLD.id AND c.old_email = old_address AND c.new_email = new_address
    AND c.consumed_at IS NULL AND c.expires_at > now() AND c.approved_until > now()
    AND c.password_hash = extensions.digest(OLD.encrypted_password, 'sha256')
    AND EXISTS (SELECT 1 FROM auth.sessions s WHERE s.id = c.approved_session AND s.user_id = OLD.id
      AND (s.not_after IS NULL OR s.not_after > now()));
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Email change requires password and inbox proof' USING ERRCODE = '42501';
  END IF;

  DELETE FROM private.designer_email_proof WHERE account_id = OLD.id;
  DELETE FROM private.designer_email_verification WHERE account_id = OLD.id;
  INSERT INTO private.designer_email_proof VALUES (OLD.id, new_address);
  NEW.recovery_token := '';
  NEW.recovery_sent_at := NULL;
  RETURN NEW;
END;
$$;

CREATE TRIGGER guard_designer_email_change
BEFORE UPDATE OF email, email_change, email_change_token_new, email_change_token_current ON auth.users
FOR EACH ROW EXECUTE FUNCTION private.guard_designer_email_change();

CREATE FUNCTION private.designer_email_action(account uuid, session_uuid uuid, operation text, args jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  address text;
  eligible boolean;
  verified boolean;
  password_hash bytea;
  account_locale text;
  invitation private.study_sharing_invitation;
  verification private.designer_email_verification;
  change_request private.designer_email_change;
  study_uuid uuid;
  invitation_uuid uuid;
  target text;
  link_hash bytea;
  membership_grant uuid;
BEGIN
  -- Lock the current Auth address and session until the operation completes.
  SELECT lower(btrim(u.email)), NOT u.is_anonymous AND NOT u.is_sso_user AND coalesce(u.encrypted_password, '') <> '',
    extensions.digest(u.encrypted_password, 'sha256'), u.raw_user_meta_data->>'locale'
  INTO address, eligible, password_hash, account_locale
  FROM auth.users u WHERE u.id = account AND u.deleted_at IS NULL FOR NO KEY UPDATE;
  PERFORM 1 FROM auth.sessions s WHERE s.id = session_uuid AND s.user_id = account
    AND (s.not_after IS NULL OR s.not_after > now()) FOR KEY SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sign in again' USING ERRCODE = '42501';
  END IF;

  eligible := coalesce(eligible, false) AND private.designer_email_eligible(address);
  verified := eligible AND EXISTS (
    SELECT 1 FROM private.designer_email_proof p WHERE p.account_id = account AND p.email = address
  );
  link_hash := decode(args->>'token_hash', 'hex');
  IF link_hash IS NOT NULL AND octet_length(link_hash) <> 32 THEN
    RAISE EXCEPTION 'Invalid link' USING ERRCODE = '22023';
  END IF;

  CASE operation
  WHEN 'inbox' THEN
    RETURN jsonb_build_object('eligible', eligible, 'verified', verified, 'invitations', coalesce((
      SELECT jsonb_agg(private.sharing_invitation_preview(i) ORDER BY i.requested_at DESC, i.id)
      FROM private.study_sharing_invitation i
      WHERE verified AND i.email = address AND i.response IS NULL AND i.expires_at > now()
    ), '[]'::jsonb));
  WHEN 'verification_first', 'verification_resend' THEN
    IF NOT eligible OR verified THEN RETURN '{}'::jsonb; END IF;
    SELECT * INTO verification FROM private.designer_email_verification WHERE account_id = account;
    IF FOUND AND verification.email = address AND operation = 'verification_first' THEN RETURN '{}'::jsonb; END IF;
    IF verification.sent_at > now() - interval '1 minute' OR
       NOT private.take_designer_email_quota(account, 'verification', 5, interval '1 day') THEN
      RETURN jsonb_build_object('limited', true);
    END IF;
    INSERT INTO private.designer_email_verification VALUES (account, address, link_hash, now(), now() + interval '30 minutes')
    ON CONFLICT (account_id) DO UPDATE SET email = excluded.email, token_hash = excluded.token_hash,
      sent_at = excluded.sent_at, expires_at = excluded.expires_at;
    RETURN jsonb_build_object('to', address, 'locale', account_locale);
  WHEN 'verification_confirm' THEN
    IF eligible AND EXISTS (SELECT 1 FROM private.designer_email_verification v
      WHERE v.account_id = account AND v.email = address AND v.token_hash = link_hash AND v.expires_at > now()) THEN
      INSERT INTO private.designer_email_proof VALUES (account, address) ON CONFLICT DO NOTHING;
      RETURN jsonb_build_object('verified', true);
    END IF;
  WHEN 'change_password_check' THEN
    IF eligible THEN
      RETURN jsonb_build_object('allowed', private.take_designer_email_quota(account, 'password_check', 5, interval '15 minutes'));
    END IF;
  WHEN 'change_request' THEN
    target := lower(btrim(args->>'email'));
    IF NOT eligible OR NOT private.designer_email_eligible(target) OR target = address THEN
      RAISE EXCEPTION 'Enter a different email address' USING ERRCODE = '22023';
    END IF;
    -- Auth issued this separate session when the Edge Function checked the password.
    PERFORM 1 FROM auth.sessions s WHERE s.user_id = account AND s.id = (args->>'password_session')::uuid
      AND s.id <> session_uuid AND s.created_at > now() - interval '1 minute' FOR KEY SHARE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Check the current password again' USING ERRCODE = '42501'; END IF;
    SELECT * INTO change_request FROM private.designer_email_change WHERE account_id = account;
    IF change_request.sent_at > now() - interval '1 minute' OR change_request.approved_until > now() OR
       NOT private.take_designer_email_quota(account, 'change', 5, interval '1 day') THEN
      RETURN jsonb_build_object('limited', true);
    END IF;
    INSERT INTO private.designer_email_change VALUES (account, address, target, password_hash, link_hash,
      now(), now() + interval '30 minutes', NULL, NULL, NULL)
    ON CONFLICT (account_id) DO UPDATE SET old_email = excluded.old_email, new_email = excluded.new_email,
      password_hash = excluded.password_hash, token_hash = excluded.token_hash, sent_at = excluded.sent_at,
      expires_at = excluded.expires_at, approved_until = NULL, approved_session = NULL, consumed_at = NULL;
    RETURN jsonb_build_object('to', target, 'locale', account_locale);
  WHEN 'change_confirm' THEN
    SELECT * INTO change_request FROM private.designer_email_change c
      WHERE c.account_id = account AND c.token_hash = link_hash AND c.expires_at > now();
    IF FOUND AND eligible THEN
      IF change_request.consumed_at IS NOT NULL AND address = change_request.new_email AND verified THEN
        RETURN jsonb_build_object('changed', true);
      END IF;
      IF change_request.consumed_at IS NULL AND address = change_request.old_email AND
         password_hash = change_request.password_hash THEN
        UPDATE private.designer_email_change SET approved_until = now() + interval '1 minute', approved_session = session_uuid
        WHERE account_id = account;
        RETURN jsonb_build_object('new_email', change_request.new_email);
      END IF;
    END IF;
  WHEN 'owner_list', 'invite_send', 'invite_resend', 'invite_cancel', 'invite_delivery_failed' THEN
    study_uuid := (args->>'study_id')::uuid;
    PERFORM 1 FROM public.study s WHERE s.id = study_uuid AND s.user_id = account FOR SHARE;
    IF NOT FOUND OR NOT eligible THEN
      RAISE EXCEPTION 'Study owner access is required' USING ERRCODE = '42501';
    END IF;
    IF operation = 'owner_list' THEN
      RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('id', i.id, 'email', i.email,
        'role', i.role, 'manage_invites', i.manage_invites, 'monitor_progress', i.monitor_progress,
        'expired', i.expires_at <= now(), 'delivery_failed', i.delivery_failed) ORDER BY i.requested_at DESC, i.id)
        FROM private.study_sharing_invitation i WHERE i.study_id = study_uuid AND i.response IS NULL), '[]'::jsonb);
    END IF;
    IF operation = 'invite_send' THEN
      target := lower(btrim(args->>'email'));
      IF NOT private.designer_email_valid(target) THEN
        RAISE EXCEPTION 'Enter an email address' USING ERRCODE = '22023';
      END IF;
      SELECT * INTO invitation FROM private.study_sharing_invitation i
        WHERE i.study_id = study_uuid AND i.email = target AND i.response IS NULL FOR UPDATE;
      IF FOUND THEN RETURN '{}'::jsonb; END IF;
    ELSE
      invitation_uuid := (args->>'id')::uuid;
      SELECT * INTO invitation FROM private.study_sharing_invitation i
        WHERE i.id = invitation_uuid AND i.study_id = study_uuid AND i.response IS NULL FOR UPDATE;
      IF NOT FOUND THEN RETURN '{}'::jsonb; END IF;
      target := invitation.email;
    END IF;
    IF operation = 'invite_cancel' THEN
      UPDATE private.study_sharing_invitation SET response = 'cancelled' WHERE id = invitation.id;
      RETURN '{}'::jsonb;
    END IF;
    IF operation = 'invite_delivery_failed' THEN
      UPDATE private.study_sharing_invitation SET delivery_failed = true
      WHERE id = invitation.id AND token_hash = link_hash;
      RETURN '{}'::jsonb;
    END IF;
    IF (invitation.sent_at > now() - interval '1 minute' AND NOT invitation.delivery_failed) OR
       NOT private.take_designer_email_quota(account, 'invite', 30, interval '1 day') THEN
      RETURN jsonb_build_object('limited', true);
    END IF;
    IF operation = 'invite_send' THEN
      INSERT INTO private.study_sharing_invitation (study_id, email, role, manage_invites, monitor_progress, token_hash, expires_at)
      VALUES (study_uuid, target, args->>'role', (args->>'manage_invites')::boolean, (args->>'monitor_progress')::boolean,
        link_hash, now() + interval '7 days') RETURNING id INTO invitation_uuid;
    ELSE
      UPDATE private.study_sharing_invitation SET token_hash = link_hash, sent_at = now(),
        expires_at = now() + interval '7 days', delivery_failed = false WHERE id = invitation_uuid;
    END IF;
    RETURN jsonb_build_object('to', target, 'id', invitation_uuid);
  WHEN 'invite_preview', 'invite_accept', 'invite_decline' THEN
    IF eligible THEN
      SELECT * INTO invitation FROM private.study_sharing_invitation i
      WHERE i.email = address AND (
        (link_hash IS NOT NULL AND i.token_hash = link_hash) OR
        (link_hash IS NULL AND verified AND i.id = (args->>'id')::uuid)
      ) FOR UPDATE;
      IF FOUND THEN
        IF invitation.response = 'accepted' AND operation <> 'invite_decline'
          AND EXISTS (SELECT 1 FROM public.study_membership m
          WHERE m.study_id = invitation.study_id AND m.account_id = account AND m.grant_id = invitation.accepted_grant_id) THEN
          RETURN jsonb_build_object('study_id', invitation.study_id);
        END IF;
        IF invitation.response IS NULL AND invitation.expires_at > now() THEN
          IF operation = 'invite_preview' THEN RETURN private.sharing_invitation_preview(invitation); END IF;
          IF operation = 'invite_decline' THEN
            UPDATE private.study_sharing_invitation SET response = 'declined' WHERE id = invitation.id;
            RETURN jsonb_build_object('declined', true);
          END IF;
          IF EXISTS (SELECT 1 FROM public.study s WHERE s.id = invitation.study_id AND s.user_id = account) THEN
            RAISE EXCEPTION 'The owner already has study access' USING ERRCODE = '22023';
          END IF;
          INSERT INTO public.study_membership (study_id, account_id, role, manage_invites, monitor_progress)
          VALUES (invitation.study_id, account, invitation.role, invitation.manage_invites, invitation.monitor_progress)
          ON CONFLICT (study_id, account_id) DO NOTHING;
          SELECT m.grant_id INTO STRICT membership_grant FROM public.study_membership m
          WHERE m.study_id = invitation.study_id AND m.account_id = account FOR KEY SHARE;
          INSERT INTO private.designer_email_proof VALUES (account, address) ON CONFLICT DO NOTHING;
          UPDATE private.study_sharing_invitation SET response = 'accepted', accepted_grant_id = membership_grant WHERE id = invitation.id;
          RETURN jsonb_build_object('study_id', invitation.study_id);
        END IF;
      END IF;
    END IF;
  ELSE
    RAISE EXCEPTION 'Invalid action' USING ERRCODE = '22023';
  END CASE;
  RETURN NULL;
END;
$$;

CREATE FUNCTION public.designer_email_action(account uuid, session_uuid uuid, operation text, args jsonb)
RETURNS jsonb LANGUAGE sql SET search_path = ''
RETURN private.designer_email_action(account, session_uuid, operation, args);

REVOKE ALL ON FUNCTION private.designer_email_valid(text), private.designer_email_eligible(text),
  private.take_designer_email_quota(uuid, text, int, interval),
  private.sharing_invitation_preview(private.study_sharing_invitation),
  private.guard_designer_email_change(), private.designer_email_action(uuid, uuid, text, jsonb),
  public.designer_email_action(uuid, uuid, text, jsonb) FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA private TO service_role;
GRANT EXECUTE ON FUNCTION private.designer_email_action(uuid, uuid, text, jsonb),
  public.designer_email_action(uuid, uuid, text, jsonb) TO service_role;

-- Check the session each time its JWT authorizes access through a membership.
CREATE FUNCTION private.live_study_membership_account()
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT s.user_id FROM auth.sessions s
  WHERE s.id = nullif(auth.jwt()->>'session_id', '')::uuid AND s.user_id = auth.uid()
    AND (s.not_after IS NULL OR s.not_after > now());
$$;
REVOKE ALL ON FUNCTION private.live_study_membership_account() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.live_study_membership_account() TO authenticated;

ALTER POLICY "Owners and members can read permissions" ON public.study_membership
USING (account_id = (SELECT private.live_study_membership_account()) OR private.owns_study(study_id));

CREATE OR REPLACE FUNCTION public.get_shared_study_design(study_uuid uuid)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT private.study_design(s, m)
  FROM public.study s
  JOIN public.study_membership m ON m.study_id = s.id
  WHERE s.id = study_uuid AND m.account_id = (SELECT private.live_study_membership_account());
$$;

CREATE OR REPLACE FUNCTION public.save_shared_study_design(study_uuid uuid, design jsonb)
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
    AND m.account_id = (SELECT private.live_study_membership_account()) AND m.role = 'editor'
  FOR NO KEY UPDATE OF s;

  SELECT m.* INTO membership
  FROM public.study_membership m
  WHERE m.study_id = study_uuid AND m.account_id = (SELECT private.live_study_membership_account())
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

CREATE OR REPLACE FUNCTION private.shared_study_cards()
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
  WHERE m.account_id = (SELECT private.live_study_membership_account());
$$;

CREATE OR REPLACE FUNCTION private.can_delegate_study_operation(study_uuid uuid, capability text)
RETURNS boolean
LANGUAGE sql STABLE
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.study s
    WHERE s.id = study_uuid AND s.user_id = (SELECT auth.uid())
  ) OR EXISTS (
    SELECT 1 FROM public.study_membership m
    WHERE m.study_id = study_uuid AND m.account_id = (SELECT private.live_study_membership_account())
      AND CASE capability
        WHEN 'invites' THEN m.manage_invites
        WHEN 'monitor' THEN m.monitor_progress
        ELSE false
      END
  );
$$;

CREATE OR REPLACE FUNCTION public.save_delegated_study_invite(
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
    WHERE m.study_id = study_uuid AND m.account_id = (SELECT private.live_study_membership_account())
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

CREATE OR REPLACE FUNCTION public.revoke_delegated_study_invite(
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
    WHERE m.study_id = study_uuid AND m.account_id = (SELECT private.live_study_membership_account())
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

COMMIT;
