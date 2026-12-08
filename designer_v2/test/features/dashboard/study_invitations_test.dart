@TestOn('browser')
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_designer_v2/features/dashboard/dashboard_scaffold.dart';
import 'package:studyu_designer_v2/features/email/study_invitations.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/repositories/designer_email_repository.dart';
import 'package:studyu_designer_v2/routing/router.dart';

const _account = (id: 'recipient', email: 'recipient@example.test');
const _invitation = {
  'id': 'invitation',
  'title': 'Sleep study',
  'role': 'editor',
  'manage_invites': true,
  'monitor_progress': true,
};

class _EmailRepository() implements DesignerEmailRepository {
  final response = Completer<Map<String, dynamic>>();
  String? action;
  bool pending = true;

  @override
  Future<Map<String, dynamic>> request(
    String action, [
    Map<String, Object> args = const {},
  ]) async {
    if (action == 'inbox') {
      return {
        'eligible': true,
        'verified': true,
        'invitations': [if (pending) _invitation],
      };
    }
    this.action = action;
    final result = await response.future;
    pending = false;
    return result;
  }

  @override
  Future<void> refreshEmail() async {}

  @override
  Future<List<Map<String, dynamic>>> ownerInvitations(String studyId) async =>
      [];
}

Widget _app(_EmailRepository repository, Widget home) => ProviderScope(
  overrides: [
    designerEmailAccountProvider.overrideWithValue(_account),
    designerEmailRepositoryProvider.overrideWithValue(repository),
  ],
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: home,
  ),
);

void main() {
  test(
    'auth preserves local email links and rejects external destinations',
    () {
      expect(
        authReturnLocation('/email/invite?token=abc'),
        '/email/invite?token=abc',
      );
      expect(authReturnLocation('//external.test/email/invite'), isNull);
      expect(authReturnLocation('https://external.test'), isNull);
      expect(authReturnLocation(r'/\external.test'), isNull);
    },
  );

  testWidgets('the hamburger has an accessible invitation count', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    addTearDown(semantics.dispose);
    await tester.pumpWidget(
      _app(_EmailRepository(), const DashboardScaffold(body: SizedBox())),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('1 pending invitation'), findsOneWidget);
    expect(find.byType(DrawerButton), findsOneWidget);
  });

  testWidgets(
    'the keyboard opens the pending invitation and decline clears it',
    (tester) async {
      final repository = _EmailRepository();
      await tester.pumpWidget(
        _app(
          repository,
          Consumer(
            builder: (context, ref, _) {
              final inbox = ref.watch(currentDesignerInboxProvider)?.value;
              return Scaffold(
                body: StudyInvitations(invitations: inbox?.invitations ?? []),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.mail_outline), findsOneWidget);
      expect(find.text('Pending invitation'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(StudyInvitationDialog), findsOneWidget);
      expect(find.text('Editor'), findsOneWidget);
      await tester.tap(find.text('Decline'));
      await tester.pump();
      expect(repository.action, 'invite_decline');
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Accept'))
            .onPressed,
        isNull,
      );
      repository.response.complete({'declined': true});
      await tester.pumpAndSettle();
      expect(find.text('Pending invitation'), findsNothing);
    },
  );

  testWidgets('accept returns the study', (tester) async {
    final repository = _EmailRepository();
    String? studyId;
    await tester.pumpWidget(
      _app(
        repository,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                studyId = await showDialog<String>(
                  context: context,
                  builder: (_) => StudyInvitationDialog(
                    invitation: DesignerStudyInvitation.fromJson(_invitation),
                  ),
                );
              },
              child: const Text('Review'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accept'));
    await tester.pump();
    expect(repository.action, 'invite_accept');
    repository.response.complete({'study_id': 'study'});
    await tester.pumpAndSettle();
    expect(studyId, 'study');
  });
}
