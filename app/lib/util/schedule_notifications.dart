import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/util/notifications.dart';
import 'package:studyu_core/core.dart';
import 'package:timezone/timezone.dart' as tz;

/// The title to use for [studyNotification] when it is due at [reminderTime].
///
/// A phase starts at the time of day the participant started the study, but a
/// reminder is due at its own time of day. The first reminder of a phase can
/// therefore arrive hours before the dashboard reveals that phase. In a
/// blinded study the task title would then name the next intervention too
/// early, so the reminder falls back to [blindedTitle].
///
/// The rule matches the dashboard: hide the title while the dashboard still
/// hides the phase it belongs to. Observations keep their title, because every
/// phase shares them.
String? reminderTitleFor(
  StudySubject subject,
  StudyNotification studyNotification,
  DateTime reminderTime,
  String blindedTitle,
) {
  final task = studyNotification.taskInstance.task;
  if (!subject.study.schedule.blindInterventions || task is! InterventionTask) {
    return task.title;
  }
  final start = subject.startedAt;
  if (start == null || reminderTime.isBefore(start)) return blindedTitle;
  final revealedPhase = subject.getInterventionIndexForDate(reminderTime);
  final taskPhase = subject.getInterventionIndexForDate(studyNotification.date);
  return revealedPhase < taskPhase ? blindedTitle : task.title;
}

Future<int> scheduleReminderForDate(
  FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin,
  int id,
  String body,
  StudyNotification studyNotification,
  NotificationDetails notificationDetails, {
  required StudySubject subject,
  required String blindedTitle,
}) async {
  var currentId = id;
  final task = studyNotification.taskInstance.task;
  final date = studyNotification.date;
  for (final reminder in task.schedule.reminders) {
    // unlock time:  ${task.schedule.completionPeriods.firstWhere((cp) => cp.unlockTime.earlierThan(reminder)).lockTime}
    final reminderTime = tz.TZDateTime(
      tz.local,
      date.year,
      date.month,
      date.day,
      reminder.hour,
      reminder.minute,
    );
    if (date.isSameDate(DateTime.now()) &&
        !StudyUTimeOfDay(
          hour: date.hour,
          minute: date.minute,
        ).earlierThan(reminder, exact: true)) {
      /* final String debugStr = 'Skipped #$currentId: $reminderTime, ${task.title}, ${studyNotification.taskInstance.id}';
      // StudyNotifications.scheduledNotificationsDebug += '\n\n$debugStr';
      if (StudyNotifications.debug) {
        print(debugStr);
      } */
      continue;
    }

    // todo we do not support overlapping completion periods, since otherwise we cannot identify the origin of the reminder exactly
    // for now we just filter out all task instances where the reminder is outside of the completionPeriod
    if (!task.schedule.completionPeriods
        .where((element) => element.id == studyNotification.taskInstance.id)
        .single
        .contains(reminder)) {
      continue;
    }

    final title = reminderTitleFor(
      subject,
      studyNotification,
      reminderTime,
      blindedTitle,
    );

    await flutterLocalNotificationsPlugin.zonedSchedule(
      id: currentId,
      title: title,
      body: body,
      scheduledDate: reminderTime,
      notificationDetails: notificationDetails,
      payload: studyNotification.taskInstance.id,
      // exactAllowWhileIdle only works if the exact alarm permission has been granted
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
    // DEBUG: Show test notifications
    /*if (StudyNotifications.debug && (currentId == 0 || currentId == 1 || currentId == 2)) {
        await flutterLocalNotificationsPlugin.show(
          /*******************/
          currentId,
          task.title,
          body,
          /*******************/
          notificationDetails,
          payload: studyNotification.taskInstance.id,
        );
      }*/
    // DEBUG: List scheduled notifications
    final String debugStr =
        'Scheduled #$currentId: $reminderTime, $title, ${studyNotification.taskInstance.id}';
    StudyNotifications.scheduledNotificationsDebug =
        '${StudyNotifications.scheduledNotificationsDebug}\n\n$debugStr';
    if (StudyNotifications.debug) {
      print(debugStr);
    }
    currentId++;
  }
  return currentId;
}

const notificationDetails = NotificationDetails(
  android: AndroidNotificationDetails(
    '0',
    'StudyU',
    icon: '@mipmap/ic_launcher',
    priority: Priority.max,
    importance: Importance.max,
  ),
);

Future<void> scheduleNotifications(
  BuildContext context, {
  DateTime? now,
}) async {
  /*if (StudyNotifications.debug) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Schedule Notifications'),
      ),
    );
    print('Schedule Notifications');
  }*/
  // Notifications not supported on web
  if (kIsWeb) return;
  final appState = context.read<AppState>();
  final subject = appState.activeSubject!;
  final body = AppLocalizations.of(context)!.study_notification_body;
  final blindedTitle = AppLocalizations.of(context)!
      .study_notification_blinded_title;
  context.read<AppState>().studyNotifications ??=
      await StudyNotifications.create(subject, context);
  final notificationsPlugin =
      appState.studyNotifications!.flutterLocalNotificationsPlugin;
  await notificationsPlugin.cancelAll();

  StudyNotifications.scheduledNotificationsDebug =
      "Timestamp: ${DateTime.now()}\nSubject ID: ${subject.id}\n";
  final List<StudyNotification> studyNotificationList = [];

  final anchor = now ?? DateTime.now();
  for (int index = 0; index <= 7; index++) {
    final date = anchor.add(Duration(days: index));
    final tasks = subject.scheduleFor(date);
    studyNotificationList.addAll(_buildNotificationList(subject, date, tasks));
  }
  var id = 0;
  for (final StudyNotification notification in studyNotificationList) {
    final currentId = await scheduleReminderForDate(
      notificationsPlugin,
      id,
      body,
      notification,
      notificationDetails,
      subject: subject,
      blindedTitle: blindedTitle,
    );
    id = currentId;
  }
}

List<StudyNotification> _buildNotificationList(
  StudySubject subject,
  DateTime date,
  List<TaskInstance> tasks,
) {
  final List<StudyNotification> taskNotifications = [];
  for (final TaskInstance taskInstance in tasks) {
    if (taskInstance.task.title == null || taskInstance.task.title!.isEmpty) {
      return [];
    }
    if (!subject.completedTaskInstanceForDay(
      taskInstance.task.id,
      taskInstance.completionPeriod,
      date,
    )) {
      taskNotifications.add(StudyNotification(taskInstance, date));
    } else {
      final String debugStr =
          'TaskInstance already completed: ${taskInstance.completionPeriod}, ${taskInstance.task.title}';
      StudyNotifications.scheduledNotificationsDebug =
          '${StudyNotifications.scheduledNotificationsDebug}\n\n$debugStr';
    }
  }
  return taskNotifications;
}

Future<void> cancelNotificationsForAppState(AppState appState) async {
  if (kIsWeb) return; // Notifications not supported on web
  await appState.studyNotifications?.flutterLocalNotificationsPlugin
      .cancelAll();
  await FlutterLocalNotificationsPlugin().cancelAll();
  StudyNotifications.scheduledNotificationsDebug = 'cleared';
  appState.studyNotifications = null;
  if (StudyNotifications.debug) StudyULogger.debug('Notifications cancelled');
}

Future<void> cancelNotifications(BuildContext context) async {
  await cancelNotificationsForAppState(context.read<AppState>());
}

class StudyNotification(final TaskInstance taskInstance, final DateTime date);
