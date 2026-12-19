import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/util/notifications.dart';
import 'package:studyu_app/util/schedule_notifications.dart';
import 'package:studyu_core/core.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

StudySubject buildSubject(DateTime start, {required bool blinded}) {
  final study = Study('study', 'owner')
    ..interventions = [Intervention('a', 'Coffee'), Intervention('b', 'Tea')]
    ..schedule.blindInterventions = blinded
    ..schedule.includeBaseline = false
    ..schedule.phaseDuration = 7;
  return StudySubject('subject', study.id, 'user', ['a', 'b'])
    ..study = study
    ..startedAt = start;
}

CheckmarkTask buildTask(String title) => CheckmarkTask.withId()
  ..title = title
  ..schedule.reminders = [
    for (final hour in [8, 12, 14]) StudyUTimeOfDay(hour: hour),
  ];

void main() {
  group('scheduleNotifications', () {
    late _RecordingNotifications recorder;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      tzdata.initializeTimeZones();
      final oldLocation = tz.local;

      tz.setLocalLocation(tz.getLocation('UTC'));
      recorder = _RecordingNotifications();
      FlutterLocalNotificationsPlatform.instance = recorder;
      final previous = StudyNotifications.scheduledNotificationsDebug;
      StudyNotifications.scheduledNotificationsDebug = null;
      addTearDown(() {
        StudyNotifications.scheduledNotificationsDebug = previous;
        tz.setLocalLocation(oldLocation);
      });
    });

    for (final hour in [0, 12]) {
      for (final blinded in [true, false]) {
        testWidgets(
          'uses active titles for start hour $hour and blinding = $blinded',
          (tester) async {
            final start = DateTime.utc(2026, 1, 5, hour);
            final subject = buildSubject(start, blinded: blinded);
            subject.study.interventions.first.tasks.add(
              buildTask('Drink coffee'),
            );
            subject.study.interventions.last.tasks.add(buildTask('Drink tea'));
            final state = AppState()
              ..activeSubject = subject
              ..studyNotifications = _Notifications();
            const key = ValueKey('scheduler');
            await tester.pumpWidget(
              ChangeNotifierProvider<AppState>.value(
                value: state,
                child: const MaterialApp(
                  locale: Locale('de'),
                  localizationsDelegates:
                      AppLocalizations.localizationsDelegates,
                  supportedLocales: AppLocalizations.supportedLocales,
                  home: SizedBox(key: key),
                ),
              ),
            );
            await tester.pumpAndSettle();
            await scheduleNotifications(
              tester.element(find.byKey(key)),
              now: start,
            );
            expect(recorder.titles.first, 'Drink coffee');
            expect(
              recorder.times.first,
              tz.TZDateTime(tz.local, 2026, 1, 5, hour == 0 ? 8 : 14),
            );
            expect(recorder.times, hasLength(hour == 0 ? 24 : 22));
            final lastDay = recorder.times.length - 3;
            expect(recorder.times.skip(lastDay).map((t) => t.hour), [
              8,
              12,
              14,
            ]);
            expect(recorder.titles.skip(lastDay), [
              if (hour == 0) 'Drink tea' else 'Drink coffee',
              'Drink tea',
              'Drink tea',
            ]);
          },
          skip: kIsWeb,
        );
      }
    }
  });
}

class _Notifications() extends Fake implements StudyNotifications {
  @override
  FlutterLocalNotificationsPlugin get flutterLocalNotificationsPlugin =>
      FlutterLocalNotificationsPlugin();
}

class _RecordingNotifications() extends AndroidFlutterLocalNotificationsPlugin {
  final List<String?> titles = [];
  final List<DateTime> times = [];

  @override
  Future<void> cancelAll() async => titles.clear();

  @override
  Future<void> zonedSchedule({
    required int id,
    required tz.TZDateTime scheduledDate,
    String? title,
    String? body,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
    AndroidNotificationDetails? notificationDetails,
    AndroidScheduleMode scheduleMode = AndroidScheduleMode.exact,
  }) async {
    times.add(scheduledDate);
    titles.add(title);
  }
}
