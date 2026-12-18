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

See [User profiles](user-profiles.md) for the profile API, account UUIDs, and
client upgrade requirements.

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

## Designer email and study sharing

Release the migration, the `designer-email` Edge Function, and Designer together.
The migration keeps existing UUID memberships and removes the direct email grant.
Review the legacy collaborator lists before applying the prerequisite membership migration.
The new verification table starts empty. Keep Auth email confirmation disabled for immediate
Designer signup and generated participant accounts.

Set these variables on the Edge Runtime:

| Variable | Value |
| --- | --- |
| `DESIGNER_EMAIL_URL` | Public Designer origin. The host must serve Designer at `/email/*`. |
| `DESIGNER_SMTP_HOST` | Deployment SMTP relay hostname. |
| `DESIGNER_SMTP_PORT` | `587` for STARTTLS or `465` for implicit TLS. |
| `DESIGNER_SMTP_FROM` | Sender address accepted by the relay. |
| `DESIGNER_SMTP_USER`, `DESIGNER_SMTP_PASSWORD` | Relay credentials, when required. |

Use the runtime's protected environment for SMTP credentials and `SUPABASE_SERVICE_ROLE_KEY`.
The function validates each access token with Auth and checks the session in Postgres.
Keep the function available through `/functions/v1/designer-email`.
Redact query strings for `/email/*` and sign-in redirects in web access logs because they can contain email link tokens.

For local tests, set `DESIGNER_EMAIL_URL` to the local Designer origin. Point SMTP at the local mailbox
on port `1025` from the Edge Runtime's Docker network. Set `DESIGNER_SMTP_ALLOW_PLAINTEXT=true` for this
local mailbox. If the runtime cannot resolve the mailbox container name, use the mailbox container IP
from the same Docker network. Open the mailbox web interface on `http://127.0.0.1:54324`.
Start the function from the repository root with `supabase functions serve --env-file <local-env-file>`.

Invitation links expire after seven days. Verification and address change links expire after 30 minutes.
Resending an invitation replaces its last link. When delivery fails, the invitation stays pending and the
owner can resend it. MFA for address changes remains planned.
