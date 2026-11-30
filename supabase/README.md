# Supabase CLI for StudyU

This guide describes how to run the [Supabase CLI](https://supabase.com/docs/guides/cli)
for StudyU for development purposes. It assumes that you have already cloned the StudyU
repository and are familiar with the process of how to run command line instructions.

**It is strongly advised that the following instructions should only be followed for developing
and testing the StudyU platform and __not__ for running live studies with actual participants.
The setup should only be run on a local machine and the containers from the Supabase CLI is not
meant to be exposed to a network or the Internet, as no means of security measurements are
implemented.**

Interested in running a study in a live and secure setting with StudyU? Head to the
[Contact page](https://www.studyu.health/contact) of our website and send us a message. We are
looking forward to support your research.

## Why Supabase?

StudyU uses a self-hosted instance of [Supabase](https://supabase.com/) as its
Backend-as-a-Service provider. Supabase provides a database, API, authentication,
and storage service built on PostgreSQL and other open-source software. Because
Supabase is open-source, StudyU hosts its own instance to keep participant data
private and secure.

## Database workflow

- Create new migrations with `supabase migration new <migration_name>` — commit the generated SQL under `supabase/migrations/`.

- `supabase/migrations/`: canonical schema and production-safe database changes.
- `supabase/seeds/dev/`: local development data loaded by normal `supabase db reset`.
- `supabase/seeds/test/`: deterministic baseline loaded by `scripts/reset-test-db.sh` before database tests.
- `supabase/tests/_helpers/`: test-only SQL helpers.

### Production deployments

Production applies migrations only — never development or test seeds:

```bash
supabase link --project-ref "$PROJECT_REF"
supabase db push
```

## Getting Started

1. Install [Docker](https://www.docker.com/).
1. Follow the Supabase CLI [Getting Started](https://supabase.com/docs/guides/cli/getting-started) installation instructions.
1. Open a command line and `cd` to the root directory of the studyu repository.
1. Prepare the local environment by executing `cp flutter_common/lib/envs/.env.local.example flutter_common/lib/envs/.env.local`
1. Run `supabase start`.
1. Run `supabase db reset` to apply migrations and local development seed data.

This will spin up a local environment of Supabase for development. Run `supabase stop` to stop the
Supabase stack.

## Connect to the local Supabase Instance

Run `fvm dart run melos local:designer_v2` or `fvm dart run melos local:app` to launch the respective StudyU
component with the self-hosted environment of the Supabase CLI.  The database will come seeded
with testing data. You can log into the StudyU Designer by using the credentials
`user1@studyu.health` and `user1pass`.

Open [Supabase Studio](http://localhost:54323) to access the graphical interface of Supabase to
manage the local instance.

### Local invite codes

Development seeds include the **Invite code test study** with these reusable codes:

| Code | Intervention selection |
| --- | --- |
| `join2026` | Choose two interventions |
| `study.2026` | Choose two interventions |
| `studie /2026+#%2f` | Willow-Bark tea and Arnika |

The app lowercases invite codes before lookup, so stored keys are lowercase. Enter `JOIN2026` or
`Studie /2026+#%2F` to test the same codes.

Use synthetic participant data. For the eligibility questions, select back pain, no pregnancy,
and none of the listed conditions.

To add these fixtures to an existing local database, apply only the invite seed:

```bash
psql 'postgresql://postgres:postgres@127.0.0.1:54322/postgres' \
  -v ON_ERROR_STOP=1 -f supabase/seeds/dev/40_invite_codes.sql
```

The seed requires the demo study from `30_dev_studies.sql`. Reapplying the invite seed preserves existing studies, codes, and enrollments.

For an Android emulator, forward the local API port before launching the app with `.env.local`:

```bash
adb reverse tcp:8082 tcp:8082
fvm dart run melos exec --scope studyu_app -- \
  "fvm flutter run -d emulator-5554 --dart-define=STUDYU_ENV=.env.local"
```

## Database tests

Database tests use a clean test baseline instead of development seed data. The reset command wipes
the local Supabase database before applying test seeds.

```bash
./scripts/reset-test-db.sh
supabase test db supabase/tests
```

Use `./scripts/reset-test-db.sh --yes` in CI or other non-interactive environments.

## What's more?

Run `supabase db reset` to revert to the default local development database state. Find out more commands and
features of the Supabase CLI on the [CLI reference](https://supabase.com/docs/reference/cli/introduction)
pages.
