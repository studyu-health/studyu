BEGIN;

-- Copy the demo study so invite tests do not change existing development studies.
INSERT INTO public.study (
    id,
    contact,
    title,
    description,
    icon_name,
    status,
    registry_published,
    questionnaire,
    eligibility_criteria,
    observations,
    interventions,
    consent,
    schedule,
    report_specification,
    results,
    user_id,
    participation,
    result_sharing
)
SELECT
    '4a6f696e-2026-4000-8000-000000000001'::uuid,
    contact,
    'Invite code test study',
    'Local test study for invite codes. Use synthetic participant data.',
    icon_name,
    'running'::public.study_status,
    false,
    questionnaire,
    eligibility_criteria,
    observations,
    interventions,
    consent,
    schedule,
    report_specification,
    '[]'::jsonb,
    user_id,
    'invite'::public.participation,
    'private'::public.result_sharing
FROM public.study
WHERE title = 'Public demo study of user1'
    AND user_id = (
        SELECT id FROM auth.users WHERE email = 'user1@studyu.health'
    )
ORDER BY created_at, id
LIMIT 1
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.study_invite (
    code,
    study_id,
    preselected_intervention_ids
)
VALUES
    ('join2026', '4a6f696e-2026-4000-8000-000000000001', NULL),
    ('study.2026', '4a6f696e-2026-4000-8000-000000000001', NULL),
    (
        'studie /2026+#%2f',
        '4a6f696e-2026-4000-8000-000000000001',
        ARRAY['willow_bark_tea', 'arnika']
    )
ON CONFLICT (code) DO NOTHING;

COMMIT;
