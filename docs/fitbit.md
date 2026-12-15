# Wearable measurements

Add a wearable question to a measurement. Select steps, heart rate or sleep.
Existing Fitbit questions keep their IDs. If a study has no wearable settings,
the app uses the Google Health API.

## Select the integration and devices

| Integration | Eligible sources |
| --- | --- |
| Google Health API | Fitbit and Google Pixel Watch |
| Health Connect / Apple Health | Local data available on Android or iOS through Flutter `health` |
| Participant choice | Either integration, subject to the study rules and the platform |

Select all supported devices or select device families. The Designer disables
incompatible options and removes them from the selection. If no selection
remains, choose a replacement or cancel the change.

Google Health can combine Fitbit and Pixel Watch data. For restricted studies,
StudyU requests individual data points and checks the device metadata. The
local integration checks the recording app and device model. A writer app alone
cannot identify a tracker. A restriction can exclude all records if the service
omits the model. Test each tracker and metric before recruitment.

By default, the app locks the connection on this installation for this
participant. It excludes identifiable manual entries. You can allow manual
entries for the local integration. A source identifies an account or a
writer and model, where available. Devices with the same model can share a
source. If the study permits a change, the new source covers the period after
the previous sync. The app does not combine two sources for the same interval.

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

For local access on iOS, enable HealthKit in the signing profile and run
CocoaPods on macOS. Android builds require API level 26 or higher. Check
Health Connect availability on the test device. Grant history and background
access if available. The app requests read access only.

## Upgrade the database

Review remaining credentials and revoke them at the provider before you
apply `20261215090000_wearable_config.sql`. The migration adds
`study.wearable_config` and drops `study_fitbit_credentials`, its contents
and its access policies. Coordinate the release with clients that still
query this table. StudyU removes keys with the prefix `fitbit_credentials_`
from secure storage on launch. Participants must grant new access.

## Check the data

The app requests the [read scopes](https://developers.google.com/health/scopes)
for the selected measurements. Each scope includes a group of metrics. StudyU
queries only the selected metrics.

| Metric | Scope suffix after `googlehealth.` | Value |
| --- | --- | --- |
| Steps | `activity_and_fitness.readonly` | Steps per minute |
| Heart rate | `health_metrics_and_measurements.readonly` | Mean beats per minute in each minute |
| Sleep | `sleep.readonly` | Stage and start time for each reconciled sleep stage |

The table describes Google rollups and reconciled sleep. For device filters
and local data, the app keeps the available step intervals and sleep stages.
Heart rate is the mean of the available samples in each minute. A missing
minute is not a zero. The app does not add short awakening overlays to the
sleep stages. Compare intervals and device metadata before you combine
data across integrations.

## Verify the participant workflow

1. Save a study with a wearable question and reopen it. Switch between
   integration methods. Check the disabled devices and the saved selection.
2. Start the study with no tracker. Decline access and check that other
   tasks remain available. Connect later from the dashboard.
3. Check the last sync and latest measurement. Compare the first import
   with available data from the participant's study start. Verify that it
   excludes earlier records. Check a Fitbit-only study with a Pixel Watch.
4. Resume the app, restore the network and use **Sync now**. Check for
   duplicates, late uploads and corrected values. Automatic sync repeats
   three days and checks the full history weekly. Manual sync checks the
   full available history. A failed import keeps the previous cursor.
5. On each mobile platform, check a daily background attempt and a missed
   run. The operating system controls execution. Check recovery after you
   revoke and restore access. The browser requires an active page.
6. Export a mixed questionnaire. Check that wearable records have their
   own period ID and leave scheduled task completion unchanged. A submitted
   questionnaire acknowledges the import without copying the measurements.
   Conditional questions require an explicit sync when they are visible.

The provider can limit history. Repeated imports replace values with the
same metric and timestamp. They do not propagate deletions at the provider.
Keep participant data and authorization tokens out of test reports.
