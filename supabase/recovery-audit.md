# Recovery audit metadata

The `studyu_recovery.audit_event` table records successful changes to recovery records. The event types distinguish creation of a recovery phrase, explicit rotation, and a new credential reset. A credential reset does not establish that the participant completed login.

Each record contains the affected StudyU user ID, event type, and event time. It does not contain a recovery phrase, password, token, email address, IP address, or attempt ID. The table is not exposed through the public Data API. Account deletion removes associated records.

Operators should define an appropriate retention period in their data protection and backup policies. This migration does not select a retention period or schedule deletion. Privileged database administrators can remove events older than their approved cutoff; application clients must not receive direct access.

This migration adds audit metadata only. It does not move the existing recovery identifier table or change the recovery API. Hash-only storage requires a separate product decision because the app currently retrieves and redisplays existing recovery phrases. Review that change with the recovery authorization migration before deploying.

## Verification

Run the recovery database tests against a disposable local Supabase stack. Confirm that duplicate attempts do not create duplicate events and that account deletion removes the associated metadata.
