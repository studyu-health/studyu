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

// Every instant here is UTC, and the tests set the local timezone to UTC as
// well. The phase arithmetic compares a reminder built from `tz.local` against
// the study start date, so a test that mixed the two zones would pass or fail
// depending on the machine it runs on.

/// A Monday at noon. Every phase therefore starts at 12:00.
final DateTime start = DateTime.utc(2026, 1, 5, 12);

/// A day in the second phase, which starts on 12 January at 12:00.
final DateTime secondPhaseDay = DateTime.utc(2026, 1, 12, 13);

StudySubject buildSubject({required bool blinded}) {
  final study = Study('study', 'owner')
    ..interventions = [Intervention('a', 'Coffee'), Intervention('b', 'Tea')]
    ..schedule.blindInterventions = blinded
    ..schedule.includeBaseline = false
    ..schedule.phaseDuration = 7;
  return StudySubject('subject', study.id, 'user', ['a', 'b'])
    ..study = study
    ..startedAt = start;
}

Task buildTask(Task task, List<int> reminderHours) => task
  ..title = 'Drink coffee'
  ..schedule.reminders = [
    for (final hour in reminderHours) StudyUTimeOfDay(hour: hour),
  ];

StudyNotification notificationFor(Task task, DateTime date) =>
    StudyNotification(
      TaskInstance(task, task.schedule.completionPeriods.single.id),
      date,
    );

void main() {
  group('reminderTitleFor', () {
    test('hides the first intervention before the study starts', () {
      final task = buildTask(CheckmarkTask.withId(), [8]);
      expect(
        reminderTitleFor(
          buildSubject(blinded: true),
          notificationFor(task, start),
          start.subtract(const Duration(minutes: 1)),
          'New task',
        ),
        'New task',
      );
    });

    test('hides an intervention title before its phase starts', () {
      final task = buildTask(CheckmarkTask.withId(), [8]);
      expect(
        reminderTitleFor(
          buildSubject(blinded: true),
          notificationFor(task, secondPhaseDay),
          DateTime.utc(2026, 1, 12, 8),
          'New task',
        ),
        'New task',
      );
    });

    test('shows an intervention title once its phase has started', () {
      final task = buildTask(CheckmarkTask.withId(), [14]);
      expect(
        reminderTitleFor(
          buildSubject(blinded: true),
          notificationFor(task, secondPhaseDay),
          DateTime.utc(2026, 1, 12, 14),
          'New task',
        ),
        'Drink coffee',
      );
    });

    test('shows an intervention title when blinding is off', () {
      final task = buildTask(CheckmarkTask.withId(), [8]);
      expect(
        reminderTitleFor(
          buildSubject(blinded: false),
          notificationFor(task, secondPhaseDay),
          DateTime.utc(2026, 1, 12, 8),
          'New task',
        ),
        'Drink coffee',
      );
    });

    test('shows an observation title, because every phase shares it', () {
      final task = buildTask(QuestionnaireTask.withId(), [8]);
      expect(
        reminderTitleFor(
          buildSubject(blinded: true),
          notificationFor(task, secondPhaseDay),
          DateTime.utc(2026, 1, 12, 8),
          'New task',
        ),
        'Drink coffee',
      );
    });
  });

  group('scheduleReminderForDate', () {
    late _RecordingNotifications recorder;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      tzdata.initializeTimeZones();
      final oldLocation = tz.local;
      final oldTarget = debugDefaultTargetPlatformOverride;
      tz.setLocalLocation(tz.getLocation('UTC'));
      recorder = _RecordingNotifications();
      FlutterLocalNotificationsPlatform.instance = recorder;
      final previous = StudyNotifications.scheduledNotificationsDebug;
      StudyNotifications.scheduledNotificationsDebug = null;
      addTearDown(() {
        StudyNotifications.scheduledNotificationsDebug = previous;
        tz.setLocalLocation(oldLocation);
        debugDefaultTargetPlatformOverride = oldTarget;
      });
    });

    testWidgets('schedules the active subject with a German fallback', (
      tester,
    ) async {
      final subject = buildSubject(blinded: true);
      final task = CheckmarkTask.withId();
      buildTask(task, [8, 14]);
      subject.study.interventions.last.tasks.add(task);
      final state = AppState()
        ..activeSubject = subject
        ..studyNotifications = _Notifications();
      const key = ValueKey('scheduler');
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: const MaterialApp(
            locale: Locale('de'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SizedBox(key: key),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await scheduleNotifications(tester.element(find.byKey(key)), now: start);
      expect(recorder.titles, ['Neue Aufgabe', 'Drink coffee']);
    }, skip: kIsWeb);

    test('only names the intervention from the phase start onwards', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final task = buildTask(CheckmarkTask.withId(), [8, 14]);
      final nextId = await scheduleReminderForDate(
        FlutterLocalNotificationsPlugin(),
        0,
        'body',
        notificationFor(task, secondPhaseDay),
        notificationDetails,
        subject: buildSubject(blinded: true),
        blindedTitle: 'New task',
      );
      expect(nextId, 2);
      expect(recorder.titles, ['New task', 'Drink coffee']);
      expect(StudyNotifications.scheduledNotificationsDebug, contains('#0: '));
      expect(StudyNotifications.scheduledNotificationsDebug, contains('#1: '));
    });

    test('names the intervention in both reminders without blinding', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final task = buildTask(CheckmarkTask.withId(), [8, 14]);
      await scheduleReminderForDate(
        FlutterLocalNotificationsPlugin(),
        0,
        'body',
        notificationFor(task, secondPhaseDay),
        notificationDetails,
        subject: buildSubject(blinded: false),
        blindedTitle: 'New task',
      );
      expect(recorder.titles, ['Drink coffee', 'Drink coffee']);
    });
  });
}

class _Notifications() extends Fake implements StudyNotifications {
  @override
  FlutterLocalNotificationsPlugin get flutterLocalNotificationsPlugin =>
      FlutterLocalNotificationsPlugin();
}

class _RecordingNotifications() extends AndroidFlutterLocalNotificationsPlugin {
  final List<String?> titles = [];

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
    titles.add(title);
  }
}
