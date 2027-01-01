@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_core/env.dart' as env;
import 'package:studyu_designer_v2/features/forms/unsaved_changes_dialog.dart';
import 'package:studyu_designer_v2/features/recruit/invite_code_form_view.dart';
import 'package:studyu_designer_v2/features/recruit/study_recruit_controller.dart';
import 'package:studyu_designer_v2/features/recruit/study_recruit_controller_state.dart';
import 'package:studyu_designer_v2/features/recruit/study_recruit_page.dart';
import 'package:studyu_designer_v2/features/study/study_controller.dart';
import 'package:studyu_designer_v2/features/study/study_controller_state.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/invite_code_repository.dart';
import 'package:studyu_designer_v2/repositories/model_repository.dart';
import 'package:studyu_designer_v2/repositories/study_repository.dart';
import 'package:studyu_designer_v2/utils/model_action.dart';
import 'package:supabase/supabase.dart';

class _FakeInviteCodeRepository() implements InviteCodeRepository {
  @override
  Future<bool> isCodeAlreadyUsed(String code) async => false;

  @override
  List<ModelAction> availableActions(StudyInvite model) => [];

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeStudyRepository() implements StudyRepository {
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRouter() implements GoRouter {
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() {
    AppTranslation.setForTesting(lookupAppLocalizations(const Locale('en')));
    env.setEnv(
      'https://example.supabase.co',
      'test-anon-key',
      supabaseClient: SupabaseClient('https://example.supabase.co', 'test'),
    );
  });

  final panel = find.byType(InviteCodeFormView);
  final discardDialog = find.byType(UnsavedChangesDialog);

  // The QR code keeps the panel from settling, so pump past the animations
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  Future<void> pumpPage(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(2000, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The test font is wider than the real one and overflows at full size
    tester.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final study = Study.withId('user-id')..participation = Participation.invite;
    final studyRepository = _FakeStudyRepository();
    final inviteCodeRepository = _FakeInviteCodeRepository();
    final router = _FakeRouter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          inviteCodeRepositoryProvider(study.id)
              .overrideWithValue(inviteCodeRepository),
          studyControllerProvider(study.id).overrideWithBuild(
            (ref, notifier) => StudyControllerState(
              studyId: study.id,
              studyRepository: studyRepository,
              router: router,
              currentUser: null,
              studyWithMetadata: WrappedModel(study),
            ),
          ),
          studyRecruitControllerProvider(study.id).overrideWithBuild(
            (ref, notifier) => StudyRecruitControllerState(
              studyId: study.id,
              studyRepository: studyRepository,
              router: router,
              currentUser: null,
              studyWithMetadata: WrappedModel(study),
              inviteCodeRepository: inviteCodeRepository,
              invites: AsyncValue.data([
                StudyInvite('EXISTING-CODE', study.id),
              ]),
              inviteCodeCount: 1,
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: StudyRecruitScreen(study.id)),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  for (final (name, openButton, closeButton) in [
    ('existing', 'EXISTING-CODE', 'Close'),
    ('new', 'New code', 'Cancel'),
  ]) {
    testWidgets('$closeButton closes an unchanged $name invite code', (
      tester,
    ) async {
      await pumpPage(tester);
      await tester.tap(find.text(openButton));
      await settle(tester);
      expect(panel, findsOneWidget);

      await tester.tap(find.text(closeButton));
      await settle(tester);

      expect(discardDialog, findsNothing);
      expect(panel, findsNothing);
    });

    testWidgets('$closeButton asks before it discards changes to $name '
        'invite codes', (tester) async {
      await pumpPage(tester);
      await tester.tap(find.text(openButton));
      await settle(tester);
      await tester.tap(find.byType(Switch));
      await settle(tester);

      await tester.tap(find.text(closeButton));
      await settle(tester);

      expect(discardDialog, findsOneWidget);
      expect(panel, findsOneWidget);

      await tester.tap(find.text('Discard changes'));
      await settle(tester);

      expect(panel, findsNothing);
    });
  }
}
