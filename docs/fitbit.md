# Fitbit questions with Google Health

StudyU uses the [Google Health API](https://developers.google.com/health/about)
for manual questionnaire sync. The Fitbit Web API and Fitbit OAuth stopped
working on November 2, 2026. Participants must grant access through Google.

## Configure a StudyU installation

The operator registers the app. Each study team selects the data types in
Designer. Each participant selects the Google account linked to their tracker.
StudyU keeps the study login separate from Google authorization.

1. [Set up Google Cloud and OAuth](https://developers.google.com/health/get-started).
   Enable the Google Health API. Configure consent and add test users.
   Review the [developer checklist](https://developers.google.com/health/developer-checklist)
   before production use.
2. Register a Web OAuth client. Add the exact origins of the web app, including
   the development origin if applicable (for example, `http://localhost:8080`).
3. Set `GOOGLE_HEALTH_WEB_CLIENT_ID` in the selected StudyU client environment
   file under `flutter_common/lib/envs/`. Alternatively, pass
   `--dart-define=GOOGLE_HEALTH_WEB_CLIENT_ID=<web-client-id>` to Flutter.
   The build flag takes precedence. Native builds also use this public ID.
4. For Android, register package `health.studyu.app` and the SHA-1 fingerprint
   of each signing certificate in the same project. Include Play App Signing
   for builds that Google Play distributes.
5. For iOS, register bundle ID `health.studyu.app`. Create
   `app/ios/Flutter/GoogleHealth.xcconfig` on the build host.
   Set `GOOGLE_HEALTH_IOS_PREFIX = <prefix>` using the part before
   `.apps.googleusercontent.com` in the iOS client ID. Xcode uses it for the
   client ID and reversed URL scheme. Resolve native dependencies on macOS.
6. Rebuild the app. Never put a client secret or participant token in the
   environment file, the app, or Designer.

The app ignores existing Fitbit application credentials. This change does
not delete database records. It does not migrate old Fitbit tokens.

## Data and limits

The app requests the [read scopes](https://developers.google.com/health/scopes)
for the current question. Each scope includes a group of metrics. StudyU
queries only the selected metrics.

| Metric | Scope suffix after `googlehealth.` | Value |
| --- | --- | --- |
| Steps | `activity_and_fitness.readonly` | Steps per minute |
| Heart rate | `health_metrics_and_measurements.readonly` | Mean beats per minute in each minute |
| Sleep | `sleep.readonly` | Stage and start time for each reconciled sleep stage |

The `google-wearables` filter includes Fitbit and Pixel Watch. It excludes
phone-only and manual entries. It cannot verify a particular tracker model.
StudyU stores sleep stage transitions, without separate short awakening
overlays. The sleep date uses the local date when the session ended.

The first sync for each metric starts at local midnight or study start,
whichever is later. Later syncs repeat the last recorded day and include
subsequent days through the last complete minute. StudyU skips timestamps
already saved for the subject, task, question, and metric. Prior days can
still miss late uploads. Existing samples are not overwritten.

## Verify with a test study

1. Select one Fitbit metric in Designer. Save and reopen the questionnaire.
2. Sync a tracker with Google Health. Open the question in a development build.
3. Cancel authorization. Check that the question stays unanswered. Retry with
   the linked Google account and grant access.
4. Submit the questionnaire. Compare the times and values with Google Health.
5. Repeat after reloading the study and after a missed day. Check for duplicate
   minutes and verify that the current day is included.
6. Repeat for all metrics. Revoke access and verify that the participant can
   authorize again. Never include personal data or tokens in test reports.
