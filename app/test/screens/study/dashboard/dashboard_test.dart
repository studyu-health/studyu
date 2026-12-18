import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/screens/study/dashboard/dashboard.dart';
import 'package:studyu_app/screens/study/dashboard/task_overview_tab/task_overview.dart';
import 'package:studyu_core/core.dart';

Widget _dashboardWith(
  int interventionCount, {
  bool withTask = false,
  bool preview = true,
  DateTime? startedAt,
  AppState? appState,
}) {
  final study = Study('study', 'user')
    ..status = StudyStatus.running
    ..interventions = List.generate(
      interventionCount,
      (index) => Intervention('intervention-$index', 'Intervention $index'),
    );
  if (withTask) {
    study.interventions.first.tasks = [
      CheckmarkTask.withId()..title = 'Ignored task',
    ];
  }

  final subject = StudySubject.fromStudy(
    study,
    'user',
    study.interventions.map((intervention) => intervention.id).toList(),
    null,
  )..startedAt = startedAt ?? DateTime.now().add(const Duration(days: 1));
  final state = (appState ?? AppState())..activeSubject = subject;
  state.updatePreviewMode(preview);

  return ChangeNotifierProvider.value(
    value: state,
    child: const MaterialApp(
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      locale: Locale('en'),
      home: DashboardScreen(),
    ),
  );
}

void main() {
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

  testWidgets('an isolated preview advances only the simulated subject', (
    tester,
  ) async {
    final start = DateTime.now().toUtc().add(const Duration(days: 3));
    final completed = start.add(const Duration(hours: 1));
    final appState = AppState()..isIsolatedPreview = true;
    addTearDown(appState.dispose);
    await tester.pumpWidget(
      _dashboardWith(2, withTask: true, startedAt: start, appState: appState),
    );

    final subject = appState.activeSubject!;
    subject.progress = [
      SubjectProgress(
        subjectId: subject.id,
        interventionId: 'intervention-0',
        taskId: subject.study.interventions.first.tasks.single.id,
        resultType: 'bool',
        result: Result<bool>('bool')..result = true,
      )..completedAt = completed,
    ];

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.byType(PopupMenuButton<OverflowMenuItem>), findsNothing);
    await tester.tap(find.text('Next day'));
    await tester.pump();

    expect(subject.startedAt, start.subtract(const Duration(days: 1)));
    expect(
      subject.progress.single.completedAt,
      completed.subtract(const Duration(days: 1)),
    );
    expect(subject.progress.single.result.result, isTrue);
  });

  testWidgets('the participant menu opens the app information dialog', (
    tester,
  ) async {
    PackageInfo.setMockInitialValues(
      appName: 'StudyU',
      packageName: 'health.studyu.app',
      version: '2.14.0',
      buildNumber: '42',
      buildSignature: '',
    );
    await tester.pumpWidget(_dashboardWith(2, preview: false));

    await tester.tap(find.byType(PopupMenuButton<OverflowMenuItem>));
    await tester.pumpAndSettle();
    expect(find.text('Report history'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();

    expect(find.byType(AboutDialog), findsOneWidget);
    expect(find.text('2.14.0 - 42'), findsOneWidget);
  });
}
