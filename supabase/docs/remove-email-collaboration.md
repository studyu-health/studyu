# Upgrade to UUID-based study sharing

Study owners grant access with **Manage access** in Designer. Each member has
one role. **View and test** can read the design and run a preview. **Editor**
can also save draft design changes.

Owners can give either role permission to manage invite codes, monitor
participant progress, or both. Revoking a code preserves the participant and
their progress. The participant record no longer references the revoked code.

## Check existing access

Before the upgrade, use an authorized database session to check for legacy
collaborator lists.

```sql
SELECT id, cardinality(collaborator_emails) AS collaborator_count
FROM public.study
WHERE cardinality(collaborator_emails) > 0;
```

The migration locks the study table and stops if any list still has entries.
For each affected study, confirm the intended accounts with its owner. Record
each verified account UUID, role, and permission in the approved access list.
After this review, remove the legacy entries in the scheduled upgrade window.
After the migration, grant access from the approved list.

## Release together

Apply the UUID membership and delegation migrations with compatible Designer
and participant App builds. Older Designer sessions can send the removed
`collaborator_emails` column. Reload those sessions during the rollout.

Preview uses the participant App in the browser. The Designer sends the study
design and the App keeps simulated enrollment and responses in memory. Users
can reset the preview to start again.
