-- Existing studies keep their Google Health workflow until edited.
alter table public.study add column wearable_config jsonb
  check (wearable_config is null or jsonb_typeof(wearable_config) = 'object');

-- Retire the obsolete credential store, including all participant policies.
-- Check and revoke remaining provider credentials before rollout.
drop table if exists public.study_fitbit_credentials;
