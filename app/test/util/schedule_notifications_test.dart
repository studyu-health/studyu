import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/util/notifications.dart';
import 'package:studyu_app/util/schedule_notifications.dart';
import 'package:studyu_core/core.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class _Notifications() extends Fake implements StudyNotifications {
  @override
  final _Plugin flutterLocalNotificationsPlugin = _Plugin();
}

class _Plugin() extends Fake implements FlutterLocalNotificationsPlugin {
  int cancellations = 0;
  int reminders = 0;

  @override
  Future<void> cancelAll() async {
    cancellations++;
  }

  @override
  Future<void> zonedSchedule({
    required int id,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    String? title,
    String? body,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    reminders++;
  }
}

void main() {
  setUpAll(tz.initializeTimeZones);
  for (final status in [StudyStatus.running, StudyStatus.draft]) {
    testWidgets('preview only replaces reminders when tracked ($status)', (
      tester,
    ) async {
      final task = CheckmarkTask.withId()
        ..title = 'Drink tea'
        ..schedule.reminders = [StudyUTimeOfDay(hour: 12)];
      final study = Study('study', 'owner')
        ..status = status
        ..schedule.includeBaseline = false
        ..interventions = [
          Intervention('a', 'Tea')..tasks = [task],
          Intervention('b', 'Coffee'),
        ];
      final notifications = _Notifications();
      final state = AppState()
        ..activeSubject = (StudySubject.fromStudy(study, 'user', [
          'a',
          'b',
        ], null)..startedAt = DateTime.now().toUtc())
        ..studyNotifications = notifications;
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: const MaterialApp(
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Placeholder(),
          ),
        ),
      );
      final context = tester.element(find.byType(Placeholder));
      final plugin = notifications.flutterLocalNotificationsPlugin;
      await scheduleNotifications(context);
      expect(plugin.cancellations, 1);
      expect(plugin.reminders, isPositive);
      final original = plugin.reminders;

      state.updatePreviewMode(true);
      await scheduleNotifications(context);
      expect(plugin.cancellations, study.isRunning ? 1 : 2);
      expect(
        plugin.reminders,
        study.isRunning ? original : greaterThan(original),
      );
    });
  }
}
