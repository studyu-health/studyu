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

### Coordinate the database and client release

Older clients require `public.user.email` when they read a profile. They also
use profile upserts. Updated clients require the patch RPC to save preferences.
This migration requires a cutover window. If older clients must keep working
during the release, ship an additive RPC and compatible clients in a separate
release before removing the old column and write path.

1. Prepare the compatible App and Designer builds. Confirm that the compatible
   App update is approved and ready to release in the intended distribution
   channel. A successful upload to an internal track or to TestFlight does not
   make an update available to all users.
2. Rehearse on a copy of the target database. Check for legacy collaborators,
   orphan profiles, and non-object preferences. Apply the migrations in order.
   Verify sign-in, date and time formats, study pins, filter presets, and sorting
   with the updated App and Designer. Test an older App and an open Designer tab
   so the upgrade instructions cover their actual behavior.
3. Before merging into a branch that publishes web builds, coordinate the
   database cutover with the deployment operator. During the cutover, pause
   traffic, take a database backup, and apply the reviewed migrations. Make the
   compatible clients available and have users reload existing Designer tabs.
   Repeat the sign-in and preference checks before resuming traffic.
4. If the deployment uses `app_min_version`, set it only after users can install
   the compatible App. The App compares major and minor versions. A patch or
   build-number change cannot distinguish compatible and older clients.

Keep the database and client versions paired during rollback. Deploying the
older clients alone cannot restore the removed column or write path. Test the
recovery plan on the snapshot before the cutover.

The restrictive foreign key blocks hard deletion of an Auth account while its
profile exists, including deletion through the Auth admin API. Account deletion,
study withdrawal, research retention, and ownership transfer require the policy
and UI work in
[issue #1069](https://github.com/studyu-health/studyu/issues/1069).
