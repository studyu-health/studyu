# Remove email-based study collaboration

Migration `20261207221000_remove_email_collaboration.sql` removes
`study.collaborator_emails`. Only the account whose UUID matches `study.user_id`
can edit the study. Public study access still permits reading.

## Before deployment

Deploy the updated Designer and prevent older Designer clients from writing studies
before applying this migration. Older clients can query or send the removed column.
Reload existing Designer sessions as part of the rollout.

Check whether the installation uses the legacy field:

```sql
SELECT id, cardinality(collaborator_emails) AS collaborator_count
FROM public.study
WHERE cardinality(collaborator_emails) > 0;
```

The migration stops if any list contains an entry. Review those access requirements
before proceeding. Do not clear the lists only to bypass the migration check.
The migration locks the study table during the check and removal.

## Result

Study owner UUIDs and research data remain unchanged. The disabled **Shared With Me**
navigation entry remains available for future UUID-based study membership.
Existing editor filters match no studies. Their inverse matches otherwise accessible
studies. Authorization still applies to every query.

Account deletion and data retention are tracked separately in
[issue #1069](https://github.com/studyu-health/studyu/issues/1069).
