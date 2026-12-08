# Account language and password recovery

The App and Designer store the account language in `auth.users.raw_user_meta_data.locale`.
The supported values are `en`, `de`, and `ko`. The shared Flutter service uses
`auth.updateUser(UserAttributes(data: {'locale': ...}))`. It normalizes regional
language tags before writing. It does not update the Auth table through the Data API.

Date format, time format, pinned studies, and dashboard filters remain in
`public.user.preferences`. Language is user-editable metadata. Never use it to
authorize access to studies or participant data.

## Migration and client rollout

Apply the profile-hardening changes before
`20261207223000_move_account_locale_to_auth.sql`. This migration:

1. Retains an existing supported Auth locale, including a normalized regional tag.
2. Otherwise copies the supported `public.user.preferences.lang` value.
3. Leaves the Auth locale unset when neither value is supported. It removes an
   unsupported locale key without setting a new account preference.
4. Preserves other Auth metadata, account UUIDs, and other preferences.
5. Removes `preferences.lang` and prevents clients from recreating it.

The migration stops if Auth metadata contains a non-object JSON value. Review
that data before deployment. It does not discard metadata or create new accounts.

Coordinate the database and client rollout. Older clients that write `lang`
cannot save that field after this migration. There is no permanent synchronization
trigger or second language store. Clients read Auth through `getUser()` so that
an existing session can see the backfill without waiting for a refreshed JWT.

The clients keep their local/device fallback for UI language. Selecting the
device language in the App clears the explicit Auth preference. Recovery emails
use English when the locale is absent, unsupported, or malformed. Browser and
device defaults and cached UI languages stay local. An explicit choice made
while signed out applies only to the next account to sign in, if that account
has no supported language. If a save fails, only that account can retry it.
An existing account language takes precedence. An authorized study preview
uses a temporary display language and leaves stored preferences unchanged.

## Native mailer configuration

The native GoTrue mailer receives Auth metadata as `.Data`. Both the recovery
subject and body select the same language from `.Data.locale`. The templates
format the metadata value before comparison, so non-string values do not cause
a template comparison error. Every recovery link uses `.ConfirmationURL`.

For local Supabase CLI development, `supabase/config.toml` configures the subject
and reads `supabase/templates/password-recovery.html`.
Before running a browser recovery test, set `auth.site_url` in your local
config to the Designer origin that you open in the browser. The default uses
port 3000. The `local:designer_v2` script uses port 8081. Restart the local
stack to apply the change. Auth uses this URL for the recovery redirect.

Self-hosted StudyU CLI installations need the matching mail Compose override.
It configures `GOTRUE_MAILER_SUBJECTS_RECOVERY` and
`GOTRUE_MAILER_TEMPLATES_RECOVERY`. GoTrue fetches the body over HTTP(S).
Deploy `designer_v2/web/email/password-recovery.html` and the logo before enabling
the override. Use a URL reachable from the Auth container, including when the
Designer is hosted separately. The logo remains relative to `.SiteURL`.

Deploy the subject and body from the same release. The localized subject must
not be paired with the English-only template from PR #1060. The copies under
`supabase/templates` and `designer_v2/web/email` must remain identical.

## Verification

- Run `go test scripts/recovery_email_test.go` to render the subject and body
  with Go's native template engine. This checks all three languages, malformed
  metadata, HTML escaping, and unchanged action links.
- Run the shared account-locale tests and Designer email-template test through
  the root Melos commands.
- Run the database tests against a local test instance.
- Request recovery for English, German, and Korean test accounts and an account
  with no locale. Verify the received subject, body, logo, and password reset.
- Verify a normal non-recovery Auth email. This change only configures recovery.

The native behavior is defined in
[GoTrue's recovery mail data](https://github.com/supabase/auth/blob/v2.198.0/internal/mailer/templatemailer/templatemailer.go#L328-L349)
and [template renderer](https://github.com/supabase/auth/blob/v2.198.0/internal/mailer/templatemailer/template.go#L135-L151).
