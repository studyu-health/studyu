import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/screens/study/dashboard/dashboard.dart';
import 'package:studyu_app/screens/study/dashboard/task_overview_tab/task_overview.dart';
import 'package:studyu_core/core.dart';
import 'package:supabase/supabase.dart';

Widget _dashboardWith(
  int interventionCount, {
  bool withTask = false,
  bool preview = true,
  StudyStatus status = StudyStatus.running,
  CheckmarkTask? nextDayTask,
  DateTime? startedAt,
}) {
  final study = Study('study', 'user')
    ..status = status
    ..interventions = List.generate(
      interventionCount,
      (index) => Intervention('intervention-$index', 'Intervention $index'),
    );
  if (nextDayTask != null) {
    study.schedule.phaseDuration = 1;
    study.interventions.first.tasks = [nextDayTask];
  }
  if (withTask) {
    study.interventions.single.tasks = [
      CheckmarkTask.withId()..title = 'Ignored task',
    ];
  }

  final subject = StudySubject.fromStudy(
    study,
    'user',
    study.interventions.map((intervention) => intervention.id).toList(),
    null,
  )..startedAt = startedAt ?? DateTime.now().add(const Duration(days: 1));
  final appState = AppState()..activeSubject = subject;
  appState.updatePreviewMode(preview);

  return ChangeNotifierProvider.value(
    value: appState,
    child: const MaterialApp(
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      locale: Locale('en'),
      home: DashboardScreen(),
    ),
  );
}

void main() {
  final writes = <http.Request>[];
  setUp(writes.clear);
  setUpAll(() {
    const url = 'https://example.supabase.co';
    setEnv(
      url,
      'test-anon-key',
      supabaseClient: SupabaseClient(
        url,
        'test',
        httpClient: MockClient((request) async {
          if (request.method == 'GET') return http.Response('{}', 404);
          writes.add(request);
          return http.Response(
            request.method == 'PATCH' ? '[${request.body}]' : '[]',
            200,
            request: request,
          );
        }),
      ),
    );
  });

  for (final status in [StudyStatus.running, StudyStatus.draft]) {
    testWidgets('Next Day updates the preview schedule for $status', (
      tester,
    ) async {
      final task = CheckmarkTask.withId()..title = 'Drink tea';
      await tester.pumpWidget(
        _dashboardWith(
          2,
          startedAt: DateTime.now().toUtc(),
          status: status,
          nextDayTask: task,
        ),
      );
      TaskOverview overview() =>
          tester.widget<TaskOverview>(find.byType(TaskOverview));
      final subject = overview().subject!;
      expect(subject.getDayOfStudyFor(DateTime.now()), 0);
      expect(overview().scheduleToday, isEmpty);
      await tester.tap(find.byIcon(Icons.fast_forward_rounded));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(subject.getDayOfStudyFor(DateTime.now()), 1);
      expect(overview().scheduleToday!.single.task.id, task.id);
      expect(
        writes.map((request) => request.method),
        status == StudyStatus.running ? isEmpty : ['DELETE', 'POST', 'PATCH'],
      );
    });
  }

  testWidgets('Next Day in debug preview leaves the live subject unchanged', (
    tester,
  ) async {
    const storage = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    final messenger = tester.binding.defaultBinaryMessenger;
    final values = {'dashboard_showcase_completed': 'true'};
    messenger.setMockMethodCallHandler(storage, (call) async {
      final key = (call.arguments as Map)['key'] as String;
      switch (call.method) {
        case 'read':
          return values[key];
        case 'containsKey':
          return values.containsKey(key);
        case 'write':
          values[key] = (call.arguments as Map)['value'] as String;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(storage, null));
    final start = DateTime.now().toUtc();
    final task = CheckmarkTask.withId()..title = 'Drink tea';
    await tester.pumpWidget(
      _dashboardWith(2, preview: false, startedAt: start, nextDayTask: task),
    );
    final state = tester.element(find.byType(DashboardScreen)).read<AppState>();
    final live = state.activeSubject!;
    final completed = start.add(const Duration(minutes: 5));
    live.progress.add(
      SubjectProgress(
          subjectId: live.id,
          interventionId: 'intervention-0',
          taskId: task.id,
          resultType: 'bool',
          result: Result<bool>.app(
            type: 'bool',
            periodId: 'period',
            result: true,
          ),
        )
        ..startedAt = start
        ..completedAt = completed,
    );
    state.initCache();
    TaskOverview overview() =>
        tester.widget<TaskOverview>(find.byType(TaskOverview));
    state.updatePreviewMode(true);
    await tester.pumpAndSettle();
    expect(state.selectedStudy, same(state.activeSubject!.study));
    await tester.tap(find.byIcon(Icons.fast_forward_rounded));
    await tester.pumpAndSettle();
    expect(overview().scheduleToday!.single.task.id, task.id);
    expect(
      overview().subject!.progress.single.startedAt,
      start.subtract(const Duration(days: 1)),
    );
    expect(
      overview().subject!.progress.single.completedAt,
      completed.subtract(const Duration(days: 1)),
    );
    final copy = state.activeSubject;
    state.updatePreviewMode(true);
    expect(state.activeSubject, same(copy));
    state.updatePreviewMode(false);
    await tester.pumpAndSettle();
    expect(state.activeSubject, same(live));
    expect(state.selectedStudy, same(live.study));
    expect(overview().subject, same(live));
    await state.activeSubject!.save(onlyUpdate: true);
    await tester.pumpAndSettle();
    expect(writes.single.method, 'PATCH');
    final body = jsonDecode(writes.single.body) as Map<String, dynamic>;
    expect(body['started_at'], start.toIso8601String());
    expect(body, isNot(contains('subject_progress')));
    expect(live.startedAt, start);
    expect(live.progress.single.startedAt, start);
    expect(live.progress.single.completedAt, completed);
    expect(overview().scheduleToday, isEmpty);
    final cache = jsonDecode(values['cache_subject']!) as Map<String, dynamic>;
    expect(cache['started_at'], start.toIso8601String());
    expect(cache['subject_progress'], [live.progress.single.toJson()]);
  });

  testWidgets('study with one intervention stays unavailable despite tasks', (
    tester,
  ) async {
    await tester.pumpWidget(_dashboardWith(1, withTask: true));

    expect(
      find.text('This study is not available for testing yet.'),
      findsOneWidget,
    );
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(TaskOverview), findsNothing);
    expect(find.text('Dashboard'), findsNothing);
  });

  testWidgets('study with two interventions shows dashboard', (tester) async {
    await tester.pumpWidget(_dashboardWith(2));

    expect(
      find.text('This study is not available for testing yet.'),
      findsNothing,
    );
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('Dashboard'), findsOneWidget);
  });
}
