BEGIN;

-- Run before study_status_update_permissions. Keep the existing guard intact.
CREATE FUNCTION public.preserve_study_blinding() RETURNS trigger
LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
BEGIN
  IF jsonb_typeof(OLD.schedule) <> 'object'
     OR jsonb_typeof(NEW.schedule) <> 'object' THEN
    RETURN NEW;
  END IF;

  -- Old writers cannot express a change to this flag.
  IF OLD.schedule ? 'blindInterventions' AND NOT NEW.schedule ? 'blindInterventions' THEN
    NEW.schedule := NEW.schedule || jsonb_build_object(
      'blindInterventions', OLD.schedule->'blindInterventions');
  ELSIF OLD.status <> 'draft' AND NOT OLD.schedule ? 'blindInterventions'
        AND NEW.schedule->'blindInterventions' = 'false'::jsonb THEN
    NEW.schedule := NEW.schedule - 'blindInterventions';
  END IF;

  -- A legacy whole-row launch must not flip the saved choice.
  IF OLD.status = 'draft' AND NEW.status = 'running'
     AND coalesce(OLD.schedule->'blindInterventions', 'false'::jsonb)
         IS DISTINCT FROM coalesce(NEW.schedule->'blindInterventions', 'false'::jsonb) THEN
    RAISE EXCEPTION 'Blinding changed. Reload the draft before launch.';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER study_preserve_blinding BEFORE UPDATE OF schedule ON public.study
FOR EACH ROW EXECUTE FUNCTION public.preserve_study_blinding();

-- The conditional update locks the draft before any preview data is removed.
CREATE FUNCTION public.launch_study(
  study_key uuid, expected_updated_at timestamptz, to_registry boolean
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE
  launched public.study;
BEGIN
  UPDATE public.study
     SET status = 'running', registry_published = to_registry, results = '[]'::jsonb
   WHERE id = study_key AND status = 'draft' AND updated_at = expected_updated_at
   RETURNING * INTO launched;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Cannot launch this draft. Reload and check access.';
  END IF;
  DELETE FROM public.study_subject WHERE study_id = study_key;
  IF launched.participation = 'open' THEN
    DELETE FROM public.study_invite WHERE study_id = study_key;
  END IF;
  RETURN to_jsonb(launched);
END;
$$;

REVOKE ALL ON FUNCTION public.launch_study(uuid, timestamptz, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.launch_study(uuid, timestamptz, boolean) TO authenticated;
COMMIT;
