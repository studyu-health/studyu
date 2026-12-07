# User profiles

`auth.users` owns the account UUID and email address. `public.user.id` uses the
same UUID. Do not generate a second UUID or copy account email into the profile.

Auth creates profiles through `handle_new_user`. Clients can read only their own
profile. Clients cannot insert, delete, or directly update profile rows.

Use `StudyUUser.patchPreferences(userId, patch)` to update preferences. The RPC
checks `expected_user_id` against `auth.uid()`. It locks the profile row before it
reads and merges the patch. A request from a previous account cannot change the
newly signed-in account.

Send only the keys that the user changed. JSON null removes a top-level key.
The server preserves all omitted keys, including unknown preferences written by
other client versions. Filter patches preserve unrelated filter sections and
other dashboard pages. Each page selection, pin list, and custom preset list is
one setting. Concurrent edits to the same setting use the last committed value.

## Upgrade requirements

Apply `20261207221000_remove_email_collaboration.sql` first. The profile migration
then removes the email column, changes grants, and introduces the patch RPC.
Historical migrations stay unchanged.

The migration stops if a profile has no Auth account or preferences are not a
JSON object. Review these rows before deployment. It does not delete or reassign
these records. It converts SQL NULL preferences to `{}` and creates missing
profiles with their existing Auth UUIDs.

This change requires a coordinated backend and client release. Older clients
that require `public.user.email` or use profile upserts are incompatible after
the migration. The updated clients require the patch RPC. Test an upgraded
snapshot and the App and Designer before deployment. This PR does not deploy
migrations or change a production database.

Auth deletion uses a restrictive foreign key. It cannot cascade through a
profile into research records. Account deletion, study withdrawal, research
retention, and ownership transfer require the policy and UI work in
[issue #1069](https://github.com/studyu-health/studyu/issues/1069).
