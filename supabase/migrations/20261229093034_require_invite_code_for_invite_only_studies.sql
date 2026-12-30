BEGIN;

-- Editors enroll without a code when they preview their own study.
-- Upserts also run this check, so save an existing enrollment with UPDATE.
ALTER POLICY "Invite code must match study_id" ON public.study_subject
WITH CHECK (
    (
        invite_code IS NULL
        AND EXISTS (
            SELECT 1
            FROM public.study
            WHERE study.id = study_subject.study_id
              AND (
                  study.participation = 'open'::public.participation
                  OR public.can_edit((SELECT auth.uid()), study.*)
              )
        )
    )
    OR study_id IN (
        SELECT (
            public.get_study_record_from_invite(study_subject.invite_code)
            ->> 'id'
        )::uuid
    )
);

-- The insert policy cannot see updates, so an enrollment must keep its study.
CREATE FUNCTION public.reject_subject_study_change()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
    RAISE EXCEPTION 'An enrollment cannot move to another study'
        USING ERRCODE = 'insufficient_privilege';
END;
$$;

REVOKE EXECUTE ON FUNCTION public.reject_subject_study_change()
FROM PUBLIC, anon, authenticated;

CREATE TRIGGER reject_subject_study_change
BEFORE UPDATE OF study_id ON public.study_subject
FOR EACH ROW
WHEN (OLD.study_id IS DISTINCT FROM NEW.study_id)
EXECUTE FUNCTION public.reject_subject_study_change();

COMMIT;
