BEGIN;

CREATE POLICY "Users can only enroll themselves" ON public.study_subject
AS RESTRICTIVE FOR INSERT TO authenticated
WITH CHECK ((SELECT auth.uid()) = user_id);

-- The insert policy cannot see updates, so an enrollment must keep its user.
CREATE FUNCTION public.reject_subject_user_change()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
    RAISE EXCEPTION 'An enrollment cannot move to another user'
        USING ERRCODE = 'insufficient_privilege';
END;
$$;

REVOKE EXECUTE ON FUNCTION public.reject_subject_user_change()
FROM PUBLIC, anon, authenticated;

CREATE TRIGGER reject_subject_user_change
BEFORE UPDATE OF user_id ON public.study_subject
FOR EACH ROW
WHEN (OLD.user_id IS DISTINCT FROM NEW.user_id)
EXECUTE FUNCTION public.reject_subject_user_change();

COMMIT;
