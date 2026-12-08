import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_designer_v2/features/collaboration/notifications_entry.dart';
import 'package:studyu_designer_v2/features/collaboration/study_activity_view.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/collaboration_repository.dart';

class _ActivityRepository() implements CollaborationRepository {
  final cursors = <int?>[];

  @override
  Future<List<CollaborationEvent>> listActivity(
    String studyId, {
    int? beforeId,
    required int pageSize,
  }) async {
    cursors.add(beforeId);
    final ids = Iterable.generate(11, (index) => 11 - index);
    return [
      for (final id in ids.where((id) => beforeId == null || id < beforeId))
        CollaborationEvent(
          id: id,
          kind: id == 1
              ? CollaborationEventKind.accessGranted
              : CollaborationEventKind.accessChanged,
          occurredAt: DateTime.utc(2026, 12, 8),
        ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  testWidgets('Activity uses a cursor and preserves the previous page', (
    tester,
  ) async {
    final repository = _ActivityRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          collaborationAccountProvider.overrideWith(
            (ref) => Stream.value('alice'),
          ),
          collaborationRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: SingleChildScrollView(
              child: StudyActivityView(studyId: 'study'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Study access changed'), findsWidgets);
    expect(find.text('Study access granted'), findsNothing);

    final next = find.byTooltip('Next page');
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('Study access granted'), findsOneWidget);
    expect(repository.cursors, [null, 2]);

    await tester.tap(find.byTooltip('Previous page'));
    await tester.pumpAndSettle();
    expect(repository.cursors, [null, 2, null]);
  });

  testWidgets('Switching accounts clears the open inbox and badge', (
    tester,
  ) async {
    final accounts = StreamController<String?>();
    addTearDown(accounts.close);
    var loads = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          collaborationAccountProvider.overrideWith((ref) => accounts.stream),
          collaborationInboxProvider.overrideWith((ref, accountId) {
            if (accountId != 'alice') {
              return Future.value(
                const CollaborationInbox(unreadCount: 0, notices: []),
              );
            }
            loads++;
            return Future.value(
              CollaborationInbox(
                unreadCount: 1,
                notices: [
                  CollaborationNotice(
                    id: 1,
                    kind: CollaborationEventKind.accessGranted,
                    occurredAt: DateTime.utc(2026, 12, 8),
                    isRead: false,
                    studyId: 'study',
                    studyTitle: 'A private title',
                  ),
                ],
              ),
            );
          }),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: NotificationsEntry(
              closeDrawer: false,
              leftPadding: 8,
              openStudy: (_) {},
            ),
          ),
        ),
      ),
    );

    accounts.add('alice');
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();
    expect(find.textContaining('A private title'), findsOneWidget);
    expect(loads, 2);

    accounts.add('bob');
    await tester.pumpAndSettle();
    expect(find.textContaining('A private title'), findsNothing);
    expect(find.text('1'), findsNothing);
  });
}
