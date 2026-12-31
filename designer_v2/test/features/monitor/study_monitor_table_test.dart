import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study_monitoring.dart';
import 'package:studyu_designer_v2/features/monitor/study_monitor_table.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/localization/locale_providers.dart';
import 'package:studyu_designer_v2/repositories/user_repository.dart';

class _FakeUserState() extends UserState {
  @override
  Future<StudyUUser> build() async =>
      StudyUUser(id: 'user-1', email: 'owner@example.org');
}

StudyMonitorItem _buildItem(String id, String? inviteCode) {
  final startedAt = DateTime.utc(2026, 12);
  return StudyMonitorItem(
    studySubject: StudySubject(id, 'study-1', 'user-$id', const [])
      ..inviteCode = inviteCode
      ..startedAt = startedAt,
    participantId: id,
    inviteCode: inviteCode,
    startedAt: startedAt,
    lastActivityAt: startedAt,
    currentDayOfStudy: 0,
    studyDurationInDays: 7,
    completedInterventions: 0,
    missedInterventions: 0,
    completedSurveys: 0,
    missedSurveys: 0,
    droppedOut: false,
    missedTasksPerDay: const [],
    completedTasksPerDay: const [],
    totalInterventionTasks: 7,
    totalSurveyTasks: 7,
  );
}

void main() {
  setUpAll(() {
    AppTranslation.setForTesting(lookupAppLocalizations(const Locale('en')));
  });

  Future<void> pumpTable(WidgetTester tester, List<StudyMonitorItem> items) {
    return tester.pumpWidget(
      ProviderScope(
        overrides: [
          localeProvider.overrideWithValue(const Locale('en')),
          userStateProvider.overrideWith(_FakeUserState.new),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => SingleChildScrollView(
                child: StudyMonitorTable(
                  ref: ref,
                  studyMonitorItems: items,
                  onSelectItem: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('sorts mixed active and detached invite codes without crashing', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final items = [
      _buildItem('participant-b', 'CODE-B'),
      _buildItem('participant-detached', null),
      _buildItem('participant-a', 'CODE-A'),
    ];

    await pumpTable(tester, items);
    await tester.pumpAndSettle();

    expect(find.text('N/A'), findsOneWidget);

    final inviteHeader = find.text(tr.monitoring_table_column_invite_code);

    // Ascending: CODE-A < CODE-B < N/A
    await tester.tap(inviteHeader);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final ascA = tester.getTopLeft(find.text('CODE-A')).dy;
    final ascB = tester.getTopLeft(find.text('CODE-B')).dy;
    final ascNull = tester.getTopLeft(find.text('N/A')).dy;
    expect(ascA, lessThan(ascB));
    expect(ascB, lessThan(ascNull));

    // Descending: N/A < CODE-B < CODE-A
    await tester.tap(inviteHeader);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final descNull = tester.getTopLeft(find.text('N/A')).dy;
    final descB = tester.getTopLeft(find.text('CODE-B')).dy;
    final descA = tester.getTopLeft(find.text('CODE-A')).dy;
    expect(descNull, lessThan(descB));
    expect(descB, lessThan(descA));

    // Third click resets to default order without throwing.
    await tester.tap(inviteHeader);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('sorts multiple detached participants deterministically', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final items = [
      _buildItem('participant-1', null),
      _buildItem('participant-2', null),
      _buildItem('participant-a', 'CODE-A'),
    ];

    await pumpTable(tester, items);
    await tester.pumpAndSettle();

    await tester.tap(find.text(tr.monitoring_table_column_invite_code));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('N/A'), findsNWidgets(2));
    expect(find.text('CODE-A'), findsOneWidget);
    final ascA = tester.getTopLeft(find.text('CODE-A')).dy;
    final ascNull0 = tester.getTopLeft(find.text('N/A').at(0)).dy;
    final ascNull1 = tester.getTopLeft(find.text('N/A').at(1)).dy;
    expect(ascA, lessThan(ascNull0));
    expect(ascA, lessThan(ascNull1));
  });
}
