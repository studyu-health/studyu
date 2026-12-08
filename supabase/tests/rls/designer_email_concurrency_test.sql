BEGIN;
CREATE EXTENSION IF NOT EXISTS dblink WITH SCHEMA extensions;
SELECT plan(4);

-- Use the test database network address so PostgreSQL checks the password.
SELECT extensions.dblink_connect(connection_name, format(
  'hostaddr=%L port=%s dbname=%L user=%L password=postgres',
  host(inet_server_addr()), inet_server_port(), current_database(), current_user
)) FROM (VALUES ('invite_first'), ('invite_second')) AS connections(connection_name);

-- Keep fixtures visible to both sessions and use unique values for each run.
CREATE TEMP TABLE invite_race_fixture AS
SELECT gen_random_uuid() AS owner_id, gen_random_uuid() AS recipient_id,
  gen_random_uuid() AS study_id, encode(extensions.gen_random_bytes(32), 'hex') AS token_hash;

SELECT extensions.dblink_exec('invite_first', format($setup$
  INSERT INTO auth.users (id, email, encrypted_password) VALUES
    (%1$L, %1$L || '@race.test', 'test-hash'),
    (%2$L, %2$L || '@race.test', 'test-hash');
  INSERT INTO auth.sessions (id, user_id, created_at)
    VALUES (%1$L, %1$L, now()), (%2$L, %2$L, now());
  INSERT INTO public.study (
    id, user_id, title, description, contact, icon_name, questionnaire,
    eligibility_criteria, observations, interventions, consent, schedule, report_specification, results
  ) VALUES (%3$L, %1$L, 'Concurrent invitation', '', '{}', 'accountHeart', '[]', '[]', '[]', '[]', '[]',
    '{"phaseDuration":7,"numberOfCycles":1,"includeBaseline":false}', '{}', '[]');
  INSERT INTO private.study_sharing_invitation
    (study_id, email, role, manage_invites, monitor_progress, token_hash, expires_at)
  VALUES (%3$L, %2$L || '@race.test', 'viewer', false, false, decode(%4$L, 'hex'), now() + interval '7 days');
$setup$, owner_id, recipient_id, study_id, token_hash))
FROM invite_race_fixture;

CREATE TEMP VIEW invite_race_request AS
SELECT study_id, format(
  'SELECT public.designer_email_action(%1$L, %1$L, ''invite_accept'', jsonb_build_object(''token_hash'', %2$L)) ->> ''study_id''',
  recipient_id, token_hash
) AS sql FROM invite_race_fixture;

SELECT extensions.dblink_exec('invite_first', 'BEGIN');
SELECT is(r.result, study_id::text, 'The first session accepts the invitation')
FROM invite_race_request, LATERAL extensions.dblink('invite_first', sql) AS r(result text);

SELECT extensions.dblink_send_query('invite_second', sql) FROM invite_race_request;
SELECT pg_sleep(0.1);
SELECT is(extensions.dblink_is_busy('invite_second'), 1, 'A concurrent acceptance waits for the first transaction');
SELECT extensions.dblink_exec('invite_first', 'COMMIT');
SELECT is(r.result, study_id::text, 'The concurrent acceptance returns the same study')
FROM invite_race_request, LATERAL extensions.dblink_get_result('invite_second') AS r(result text);
SELECT is(count(*)::int, 1, 'Concurrent acceptance creates one membership')
FROM public.study_membership m JOIN invite_race_fixture f USING (study_id) WHERE m.account_id = f.recipient_id;

SELECT extensions.dblink_disconnect('invite_second');
SELECT extensions.dblink_exec('invite_first', format($cleanup$
  DELETE FROM public.study WHERE id = %3$L;
  DELETE FROM public."user" WHERE id IN (%1$L, %2$L);
  DELETE FROM auth.users WHERE id IN (%1$L, %2$L);
$cleanup$, owner_id, recipient_id, study_id)) FROM invite_race_fixture;
SELECT extensions.dblink_disconnect('invite_first');

SELECT * FROM finish();
ROLLBACK;
