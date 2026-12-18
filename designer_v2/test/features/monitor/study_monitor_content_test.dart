@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study_monitoring.dart';
import 'package:studyu_designer_v2/features/monitor/participant/participant_details_view.dart';
import 'package:studyu_designer_v2/features/monitor/study_monitor_content.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/localization/locale_providers.dart';
import 'package:studyu_designer_v2/repositories/user_repository.dart';

class _UserState() extends UserState {
  @override
  Future<StudyUUser> build() async => StudyUUser(id: 'test');
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en_US');
    AppTranslation.setForTesting(lookupAppLocalizations(const Locale('en')));
  });

  test('delegated progress reads the enrollment ID and completion events', () {
    final study = Study('study', 'owner');
    final enrollment = StudyMonitorEnrollment.fromDelegatedJson({
      'participant_id': '12345678-1000-4000-8000-012345678900',
      'started_at': '2026-01-01T10:00:00Z',
      'selected_intervention_ids': ['intervention-a', 'intervention-b'],
      'dropped_out': true,
      'completed_tasks': [
        {'task_id': 'survey-1', 'completed_at': '2026-01-02T10:00:00Z'},
      ],
    });
    final item = study.monitorDataFor([
      enrollment,
    ], now: DateTime.utc(2026, 1, 4)).single;

    expect(item.participantId, enrollment.participantId);
    expect(item.inviteCode, isNull);
    expect(item.droppedOut, isTrue);
    expect(item.lastActivityAt, DateTime.utc(2026, 1, 2, 10));
    expect(item.currentDayOfStudy, 2);
    expect(item.studyDurationInDays, study.schedule.length);
    expect(StudyMonitorCounts.fromItems([item]).dropout, 1);
  });

  for (final showInviteCodes in [true, false]) {
    testWidgets(
      'invite code visibility in table and details ($showInviteCodes)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1500, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        const participantId = '12345678-1000-4000-8000-012345678900';
        const inviteCode = 'owner-only-code';
        final study = Study('study', 'owner');
        final enrollments = [
          StudyMonitorEnrollment(
            participantId,
            DateTime.now().toUtc(),
            const ['intervention-a', 'intervention-b'],
            false,
            const [],
            inviteCode: inviteCode,
          ),
        ];
        final items = study.monitorDataFor(enrollments);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localeProvider.overrideWithValue(const Locale('en', 'US')),
              userStateProvider.overrideWith(_UserState.new),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: StudyMonitorContent(
                  study: study,
                  items: items,
                  counts: StudyMonitorCounts.fromItems(items),
                  showInviteCodes: showInviteCodes,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final inviteFinder = showInviteCodes ? findsOneWidget : findsNothing;
        expect(find.text(tr.monitoring_table_column_invite_code), inviteFinder);
        expect(find.text(inviteCode), inviteFinder);
        expect(
          find.text(tr.monitoring_table_column_completed_surveys),
          findsOneWidget,
        );

        await tester.tap(find.text(participantId.split('-').first));
        await tester.pumpAndSettle();

        expect(find.byType(ParticipantDetailsView), findsOneWidget);
        final panel = find.byType(ParticipantDetailsView);
        expect(
          find.descendant(of: panel, matching: find.text(participantId)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: panel, matching: find.text(inviteCode)),
          inviteFinder,
        );
        expect(
          find.descendant(
            of: panel,
            matching: find.text('${tr.monitoring_table_column_invite_code}: '),
          ),
          inviteFinder,
        );
      },
    );
  }
}
