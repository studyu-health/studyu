ALTER TABLE public.study
  ADD COLUMN design_revision bigint NOT NULL DEFAULT 0,
  ADD COLUMN realtime_design_enabled boolean NOT NULL DEFAULT false;

CREATE FUNCTION private.realtime_study_design(s public.study)
RETURNS jsonb
LANGUAGE sql STABLE
SET search_path = ''
RETURN jsonb_build_object(
  'title', s.title,
  'description', s.description,
  'contact', s.contact,
  'icon_name', s.icon_name,
  'questionnaire', s.questionnaire,
  'eligibility_criteria', s.eligibility_criteria,
  'consent', s.consent,
  'interventions', s.interventions,
  'observations', s.observations,
  'schedule', s.schedule,
  'report_specification', s.report_specification
);

CREATE FUNCTION private.get_realtime_study_design(study_uuid uuid)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = ''
RETURN (
  SELECT jsonb_build_object('revision', s.design_revision, 'design', private.realtime_study_design(s))
  FROM public.study s
  WHERE s.id = study_uuid AND s.status = 'draft'
    AND (s.user_id = (SELECT auth.uid()) OR EXISTS (
      SELECT 1 FROM public.study_membership m
      WHERE m.study_id = s.id AND m.account_id = (SELECT private.live_study_membership_account())
    ))
);

-- SQL NULL represents an absent JSON key. A conflict aborts the complete merge.
CREATE TYPE private.study_design_merge_result AS (value jsonb, conflict boolean);

CREATE FUNCTION private.study_design_array_by_id(items jsonb)
RETURNS jsonb
LANGUAGE sql IMMUTABLE
SET search_path = ''
RETURN (
  SELECT CASE WHEN count(*) = count(DISTINCT item ->> 'id')
    AND coalesce(bool_and(jsonb_typeof(item -> 'id') = 'string' AND item ->> 'id' <> ''), true)
    THEN coalesce(jsonb_object_agg(coalesce(item ->> 'id', ''), item), '{}'::jsonb)
  END
  FROM jsonb_array_elements(items) AS elements(item)
);

CREATE FUNCTION private.merge_study_design_array(base jsonb, edited jsonb, latest jsonb)
RETURNS private.study_design_merge_result
LANGUAGE plpgsql IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  base_by_id jsonb := private.study_design_array_by_id(base);
  edited_by_id jsonb := private.study_design_array_by_id(edited);
  latest_by_id jsonb := private.study_design_array_by_id(latest);
  merged_by_id jsonb := '{}'::jsonb;
  result jsonb := '[]'::jsonb;
  dependencies jsonb;
  remaining text[];
  item_id text;
  next_id text;
  item private.study_design_merge_result;
BEGIN
  IF base_by_id IS NULL OR edited_by_id IS NULL OR latest_by_id IS NULL THEN
    RETURN ROW(NULL::jsonb, true);
  END IF;

  FOR item_id IN SELECT jsonb_object_keys(edited_by_id || latest_by_id) LOOP
    item := private.merge_study_design(
      base_by_id -> item_id, edited_by_id -> item_id, latest_by_id -> item_id
    );
    IF item.conflict THEN
      RETURN item;
    END IF;
    IF item.value IS NOT NULL THEN
      merged_by_id := merged_by_id || jsonb_build_object(item_id, item.value);
    END IF;
  END LOOP;

  -- Merge each pair's order. Use either side's order when only that side has the pair.
  -- If both sides have the pair, use the order that differs from the base.
  WITH base_positions AS (
    SELECT element ->> 'id' AS id, position
    FROM jsonb_array_elements(base) WITH ORDINALITY AS items(element, position)
  ), edited_positions AS (
    SELECT element ->> 'id' AS id, position
    FROM jsonb_array_elements(edited) WITH ORDINALITY AS items(element, position)
  ), latest_positions AS (
    SELECT element ->> 'id' AS id, position
    FROM jsonb_array_elements(latest) WITH ORDINALITY AS items(element, position)
  ), positions AS (
    SELECT k.id, b.position AS base_position, e.position AS edited_position, l.position AS latest_position
    FROM jsonb_object_keys(merged_by_id) AS k(id)
    LEFT JOIN base_positions b USING (id)
    LEFT JOIN edited_positions e USING (id)
    LEFT JOIN latest_positions l USING (id)
  ), pair_orders AS (
    SELECT a.id AS first_id, b.id AS second_id,
      a.base_position < b.base_position AS base_first,
      a.edited_position < b.edited_position AS edited_first,
      a.latest_position < b.latest_position AS latest_first
    FROM positions a JOIN positions b ON a.id < b.id
  ), choices AS (
    SELECT first_id, second_id, CASE
      WHEN edited_first IS NULL THEN latest_first
      WHEN latest_first IS NULL THEN edited_first
      WHEN edited_first = latest_first THEN edited_first
      WHEN edited_first = base_first THEN latest_first
      WHEN latest_first = base_first THEN edited_first
    END AS first_precedes_second,
    base_first IS NULL AND edited_first <> latest_first AS order_conflict
    FROM pair_orders
  ), prerequisites AS (
    SELECT
      CASE WHEN first_precedes_second THEN second_id ELSE first_id END AS id,
      jsonb_agg(CASE WHEN first_precedes_second THEN first_id ELSE second_id END) AS earlier
    FROM choices
    WHERE first_precedes_second IS NOT NULL
    GROUP BY 1
  )
  SELECT
    (SELECT array_agg(id ORDER BY latest_position NULLS LAST, edited_position, id) FROM positions),
    CASE WHEN NOT EXISTS (SELECT 1 FROM choices WHERE order_conflict)
      THEN coalesce((SELECT jsonb_object_agg(id, earlier) FROM prerequisites), '{}'::jsonb)
    END
  INTO remaining, dependencies;

  IF dependencies IS NULL THEN
    RETURN ROW(NULL::jsonb, true);
  END IF;

  -- No available item means the combined order contains a cycle.
  WHILE cardinality(remaining) > 0 LOOP
    SELECT id INTO next_id
    FROM unnest(remaining) WITH ORDINALITY AS candidates(id, priority)
    WHERE NOT coalesce((dependencies -> id) ?| remaining, false)
    ORDER BY priority
    LIMIT 1;
    IF NOT FOUND THEN
      RETURN ROW(NULL::jsonb, true);
    END IF;
    result := result || jsonb_build_array(merged_by_id -> next_id);
    remaining := array_remove(remaining, next_id);
  END LOOP;

  RETURN ROW(result, false);
END;
$$;

CREATE FUNCTION private.merge_study_design(base jsonb, edited jsonb, latest jsonb)
RETURNS private.study_design_merge_result
LANGUAGE plpgsql IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  result jsonb := '{}'::jsonb;
  field text;
  item private.study_design_merge_result;
BEGIN
  IF edited IS NOT DISTINCT FROM base THEN
    RETURN ROW(latest, false);
  END IF;
  IF latest IS NOT DISTINCT FROM base OR latest IS NOT DISTINCT FROM edited THEN
    RETURN ROW(edited, false);
  END IF;

  IF jsonb_typeof(base) = 'object' AND jsonb_typeof(edited) = 'object'
    AND jsonb_typeof(latest) = 'object' THEN
    -- A type change can replace the schema of a question or task.
    IF base -> 'type' IS DISTINCT FROM edited -> 'type'
      OR base -> 'type' IS DISTINCT FROM latest -> 'type' THEN
      RETURN ROW(NULL::jsonb, true);
    END IF;

    FOR field IN SELECT jsonb_object_keys(edited || latest) LOOP
      item := private.merge_study_design(base -> field, edited -> field, latest -> field);
      IF item.conflict THEN
        RETURN item;
      END IF;
      IF item.value IS NOT NULL THEN
        result := result || jsonb_build_object(field, item.value);
      END IF;
    END LOOP;
    RETURN ROW(result, false);
  END IF;

  IF jsonb_typeof(base) = 'array' AND jsonb_typeof(edited) = 'array'
    AND jsonb_typeof(latest) = 'array' THEN
    RETURN private.merge_study_design_array(base, edited, latest);
  END IF;

  RETURN ROW(NULL::jsonb, true);
END;
$$;

-- A visibility condition can only use an answer from an earlier question in its questionnaire.
CREATE FUNCTION private.invalid_study_design_question_targets(design jsonb)
RETURNS TABLE(survey_id text, question_id text, target jsonb)
LANGUAGE sql IMMUTABLE
SET search_path = ''
AS $$
  WITH questionnaires(survey_id, questions) AS (
    SELECT '', design -> 'questionnaire'
    UNION ALL
    SELECT observation ->> 'id', observation -> 'questions'
    FROM jsonb_array_elements(
      CASE WHEN jsonb_typeof(design -> 'observations') = 'array' THEN design -> 'observations' END
    ) AS observations(observation)
    WHERE observation ->> 'type' = 'questionnaire'
  ), questions AS (
    SELECT survey_id, question, position
    FROM questionnaires
    CROSS JOIN LATERAL jsonb_array_elements(
      CASE WHEN jsonb_typeof(questions) = 'array' THEN questions END
    ) WITH ORDINALITY AS entries(question, position)
  )
  SELECT dependent.survey_id, dependent.question ->> 'id', reference.target
  FROM questions AS dependent
  CROSS JOIN LATERAL jsonb_path_query(
    dependent.question #> '{conditional,condition}', 'strict $.**.target', '{}'::jsonb, true
  ) AS reference(target)
  WHERE jsonb_typeof(reference.target) = 'string' AND reference.target <> '""'::jsonb
    AND NOT EXISTS (
      SELECT 1 FROM questions AS prerequisite
      WHERE prerequisite.survey_id = dependent.survey_id
        AND prerequisite.position < dependent.position
        AND prerequisite.question -> 'id' = reference.target
    );
$$;

REVOKE ALL ON FUNCTION private.invalid_study_design_question_targets(jsonb) FROM PUBLIC, anon, authenticated;

CREATE FUNCTION private.save_realtime_study_design(study_uuid uuid, base_design jsonb, edited_design jsonb)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  account uuid := auth.uid();
  draft public.study;
  latest_design jsonb;
  design_keys text[];
  merged private.study_design_merge_result;
BEGIN
  SELECT s.* INTO draft
  FROM public.study s
  WHERE s.id = study_uuid AND s.status = 'draft'
    AND (s.user_id = account OR EXISTS (
      SELECT 1 FROM public.study_membership m
      WHERE m.study_id = s.id AND m.account_id = (SELECT private.live_study_membership_account())
        AND m.role = 'editor'
    ))
  FOR NO KEY UPDATE OF s;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'A draft and edit access are required' USING ERRCODE = '42501';
  END IF;

  IF draft.user_id <> account THEN
    PERFORM 1 FROM public.study_membership m
    WHERE m.study_id = study_uuid AND m.account_id = (SELECT private.live_study_membership_account())
      AND m.role = 'editor'
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'A draft and edit access are required' USING ERRCODE = '42501';
    END IF;
  END IF;

  latest_design := private.realtime_study_design(draft);
  SELECT array_agg(key) INTO design_keys FROM jsonb_object_keys(latest_design) AS keys(key);
  IF jsonb_typeof(base_design) IS DISTINCT FROM 'object'
    OR jsonb_typeof(edited_design) IS DISTINCT FROM 'object'
    OR NOT (base_design ?& design_keys AND edited_design ?& design_keys) THEN
    RAISE EXCEPTION 'Supply all study design fields' USING ERRCODE = '22023';
  END IF;

  merged := private.merge_study_design(
    (SELECT jsonb_object_agg(key, base_design -> key) FROM unnest(design_keys) AS keys(key)),
    (SELECT jsonb_object_agg(key, edited_design -> key) FROM unnest(design_keys) AS keys(key)),
    latest_design
  );

  IF merged.conflict OR EXISTS (
    SELECT * FROM private.invalid_study_design_question_targets(merged.value)
    EXCEPT
    SELECT * FROM private.invalid_study_design_question_targets(latest_design)
  ) THEN
    RETURN jsonb_build_object('revision', draft.design_revision, 'design', latest_design, 'conflict', true);
  END IF;

  IF merged.value IS DISTINCT FROM latest_design OR NOT draft.realtime_design_enabled THEN
    UPDATE public.study s SET
      title = merged_row.title,
      description = merged_row.description,
      contact = merged_row.contact,
      icon_name = merged_row.icon_name,
      questionnaire = merged_row.questionnaire,
      eligibility_criteria = merged_row.eligibility_criteria,
      consent = merged_row.consent,
      interventions = merged_row.interventions,
      observations = merged_row.observations,
      schedule = merged_row.schedule,
      report_specification = merged_row.report_specification,
      realtime_design_enabled = true
    FROM jsonb_populate_record(NULL::public.study, merged.value) AS merged_row
    WHERE s.id = study_uuid
    RETURNING s.* INTO draft;
  END IF;

  RETURN jsonb_build_object(
    'revision', draft.design_revision,
    'design', private.realtime_study_design(draft),
    'conflict', false
  );
END;
$$;

CREATE FUNCTION private.publish_realtime_study_design(
  study_uuid uuid, expected_revision bigint, expected_participation public.participation, to_registry boolean
)
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  draft public.study;
BEGIN
  -- Keep new participant records from passing the study foreign key check during cleanup.
  SELECT s.* INTO draft FROM public.study s
  WHERE s.id = study_uuid AND s.user_id = (SELECT auth.uid())
  FOR UPDATE OF s;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Owner access is required' USING ERRCODE = '42501';
  END IF;

  IF draft.status <> 'draft' OR draft.design_revision IS DISTINCT FROM expected_revision
    OR draft.participation IS DISTINCT FROM expected_participation THEN
    RETURN false;
  END IF;

  DELETE FROM public.study_subject s WHERE s.study_id = study_uuid;
  IF draft.participation = 'open' THEN
    PERFORM public.revoke_delegated_study_invite(study_uuid);
  END IF;

  UPDATE public.study
  SET status = 'running', registry_published = to_registry, results = '[]'::jsonb,
    realtime_design_enabled = true
  WHERE id = study_uuid;

  RETURN true;
END;
$$;

CREATE FUNCTION public.get_realtime_study_design(study_uuid uuid)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path = ''
RETURN private.get_realtime_study_design(study_uuid);

CREATE FUNCTION public.save_realtime_study_design(study_uuid uuid, base_design jsonb, edited_design jsonb)
RETURNS jsonb
LANGUAGE sql SECURITY INVOKER
SET search_path = ''
RETURN private.save_realtime_study_design(study_uuid, base_design, edited_design);

CREATE FUNCTION public.publish_realtime_study_design(
  study_uuid uuid, expected_revision bigint, expected_participation public.participation, to_registry boolean
)
RETURNS boolean
LANGUAGE sql SECURITY INVOKER
SET search_path = ''
RETURN private.publish_realtime_study_design(study_uuid, expected_revision, expected_participation, to_registry);

REVOKE ALL ON FUNCTION private.realtime_study_design(public.study),
  private.study_design_array_by_id(jsonb),
  private.merge_study_design_array(jsonb, jsonb, jsonb),
  private.merge_study_design(jsonb, jsonb, jsonb),
  private.get_realtime_study_design(uuid),
  private.save_realtime_study_design(uuid, jsonb, jsonb),
  private.publish_realtime_study_design(uuid, bigint, public.participation, boolean),
  public.get_realtime_study_design(uuid),
  public.save_realtime_study_design(uuid, jsonb, jsonb),
  public.publish_realtime_study_design(uuid, bigint, public.participation, boolean)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.get_realtime_study_design(uuid),
  private.save_realtime_study_design(uuid, jsonb, jsonb),
  private.publish_realtime_study_design(uuid, bigint, public.participation, boolean),
  public.get_realtime_study_design(uuid),
  public.save_realtime_study_design(uuid, jsonb, jsonb),
  public.publish_realtime_study_design(uuid, bigint, public.participation, boolean)
  TO authenticated;

CREATE FUNCTION private.advance_study_design_revision()
RETURNS trigger
LANGUAGE plpgsql SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  design_changed boolean;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.design_revision IS DISTINCT FROM 0 OR NEW.realtime_design_enabled IS DISTINCT FROM false THEN
      RAISE EXCEPTION 'The database sets the draft revision and editing mode' USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;

  IF NEW.design_revision IS DISTINCT FROM OLD.design_revision
    OR (OLD.realtime_design_enabled AND NEW.realtime_design_enabled IS DISTINCT FROM true)
    OR (current_user IN ('anon', 'authenticated')
      AND NEW.realtime_design_enabled IS DISTINCT FROM OLD.realtime_design_enabled) THEN
    RAISE EXCEPTION 'The database sets the draft revision and editing mode' USING ERRCODE = '42501';
  END IF;

  IF OLD.status <> 'draft' AND NEW.status <> 'draft' THEN
    RETURN NEW;
  END IF;

  design_changed := ROW(
    NEW.title, NEW.description, NEW.contact, NEW.icon_name, NEW.questionnaire,
    NEW.eligibility_criteria, NEW.consent, NEW.interventions, NEW.observations,
    NEW.schedule, NEW.report_specification
  ) IS DISTINCT FROM ROW(
    OLD.title, OLD.description, OLD.contact, OLD.icon_name, OLD.questionnaire,
    OLD.eligibility_criteria, OLD.consent, OLD.interventions, OLD.observations,
    OLD.schedule, OLD.report_specification
  );

  IF OLD.realtime_design_enabled AND current_user IN ('anon', 'authenticated')
    AND (design_changed OR (OLD.status = 'draft' AND NEW.status = 'running')) THEN
    RAISE EXCEPTION 'Reload Designer to edit this draft' USING ERRCODE = '42501';
  END IF;

  IF design_changed OR NEW.status IS DISTINCT FROM OLD.status THEN
    NEW.design_revision := OLD.design_revision + 1;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.advance_study_design_revision() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER advance_study_design_revision
BEFORE INSERT OR UPDATE ON public.study
FOR EACH ROW EXECUTE FUNCTION private.advance_study_design_revision();

-- Legacy saves use the same row lock as guarded saves. Keep older clients working
-- until the first guarded save succeeds.
CREATE OR REPLACE FUNCTION public.save_shared_study_design(study_uuid uuid, design jsonb)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  membership public.study_membership;
  saved public.study;
  guarded boolean;
BEGIN
  SELECT s.realtime_design_enabled INTO guarded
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
  IF guarded THEN
    RAISE EXCEPTION 'Reload Designer to edit this draft' USING ERRCODE = '42501';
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
    AND NOT s.realtime_design_enabled
  RETURNING s.* INTO saved;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Only a draft study can be edited' USING ERRCODE = '42501';
  END IF;

  RETURN private.study_design(saved, membership);
END;
$$;

CREATE FUNCTION private.can_read_study_design_topic(topic text)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = ''
RETURN EXISTS (
  SELECT 1 FROM public.study s
  WHERE s.id = CASE WHEN topic ~ '^study-design:[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
    THEN substring(topic FROM 14)::uuid END
    AND s.status = 'draft'
    AND (s.user_id = (SELECT auth.uid()) OR EXISTS (
      SELECT 1 FROM public.study_membership m
      WHERE m.study_id = s.id AND m.account_id = (SELECT private.live_study_membership_account())
    ))
);

REVOKE ALL ON FUNCTION private.can_read_study_design_topic(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.can_read_study_design_topic(text) TO authenticated;

CREATE POLICY "Study draft readers can receive design notifications"
ON realtime.messages FOR SELECT TO authenticated
USING (
  extension = 'broadcast' AND topic = (SELECT realtime.topic())
  AND (SELECT private.can_read_study_design_topic(realtime.topic()))
);

CREATE POLICY "Only the server can send study design notifications"
ON realtime.messages AS RESTRICTIVE FOR INSERT TO anon, authenticated
WITH CHECK ((topic LIKE 'study-design:%') IS NOT TRUE);

CREATE FUNCTION private.broadcast_study_design_revision()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  PERFORM realtime.send(
    jsonb_build_object('revision', coalesce(NEW.design_revision, OLD.design_revision + 1)),
    'design_changed',
    'study-design:' || coalesce(NEW.id, OLD.id)::text,
    true
  );
  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.broadcast_study_design_revision() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER broadcast_study_design_revision
AFTER UPDATE ON public.study
FOR EACH ROW WHEN (OLD.design_revision IS DISTINCT FROM NEW.design_revision)
EXECUTE FUNCTION private.broadcast_study_design_revision();

CREATE TRIGGER broadcast_deleted_study_design
AFTER DELETE ON public.study
FOR EACH ROW WHEN (OLD.status = 'draft')
EXECUTE FUNCTION private.broadcast_study_design_revision();

CREATE FUNCTION private.broadcast_study_design_access()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  study_uuid uuid;
BEGIN
  FOR study_uuid IN
    SELECT id FROM public.study WHERE status = 'draft' AND id IN (OLD.study_id, NEW.study_id)
  LOOP
    PERFORM realtime.send('{}'::jsonb, 'access_changed', 'study-design:' || study_uuid::text, true);
  END LOOP;
  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.broadcast_study_design_access() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER broadcast_study_design_access
AFTER INSERT OR UPDATE OR DELETE ON public.study_membership
FOR EACH ROW EXECUTE FUNCTION private.broadcast_study_design_access();
