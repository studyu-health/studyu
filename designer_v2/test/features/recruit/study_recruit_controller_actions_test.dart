@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/recruit/study_recruit_controller.dart';
import 'package:studyu_designer_v2/features/study/study_controller.dart';
import 'package:studyu_designer_v2/features/study/study_controller_state.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/invite_code_repository.dart';
import 'package:studyu_designer_v2/repositories/model_repository_events.dart';
import 'package:studyu_designer_v2/repositories/study_repository.dart';
import 'package:studyu_designer_v2/routing/router.dart';
import 'package:studyu_designer_v2/utils/model_action.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeInviteCodeRepository() implements InviteCodeRepository {
  @override
  Stream<ModelEvent<StudyInvite>> watchAllChanges() => const Stream.empty();

  @override
  Future<int> count({String? query}) async => 0;

  @override
  List<ModelAction> availableActions(StudyInvite model) => [
    for (final type in const [
      ModelActionType.clipboard,
      ModelActionType.share,
      ModelActionType.copyLink,
      ModelActionType.qrCodeShow,
      ModelActionType.delete,
    ])
      ModelAction(type: type, label: type.name, onExecute: () {}),
  ];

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

class _FakeAuthRepository() implements AuthRepository {
  @override
  User? get currentUser => null;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() {
    AppTranslation.setForTesting(lookupAppLocalizations(const Locale('en')));
  });

  group('StudyRecruitController actions', () {
    const studyId = 'study-id';
    late ProviderContainer container;

    setUp(() {
      final studyRepository = _FakeStudyRepository();
      final router = _FakeRouter();
      container = ProviderContainer(
        overrides: [
          studyRepositoryProvider.overrideWithValue(studyRepository),
          routerProvider.overrideWithValue(router),
          authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
          inviteCodeRepositoryProvider(studyId)
              .overrideWithValue(_FakeInviteCodeRepository()),
          studyControllerProvider(studyId).overrideWithBuild(
            (ref, notifier) => StudyControllerState(
              studyId: studyId,
              studyRepository: studyRepository,
              router: router,
              currentUser: null,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
    });

    List<ModelActionType> types(
      List<ModelAction> Function(StudyRecruitController) select,
    ) {
      final controller = container.read(
        studyRecruitControllerProvider(studyId).notifier,
      );
      return select(controller)
          .map((action) => action.type as ModelActionType)
          .toList();
    }

    test('inline actions contain copy code, copy link and share', () {
      final inline = types(
        (c) => c.availableInlineActions(StudyInvite('code', studyId)),
      );
      expect(
        inline,
        unorderedEquals([
          ModelActionType.clipboard,
          ModelActionType.copyLink,
          ModelActionType.share,
        ]),
      );
    });

    test('overflow menu excludes actions shown inline', () {
      final menu = types(
        (c) => c.availableActions(StudyInvite('code', studyId)),
      );
      expect(menu, isNot(contains(ModelActionType.clipboard)));
      expect(menu, isNot(contains(ModelActionType.copyLink)));
      expect(menu, isNot(contains(ModelActionType.share)));
      expect(menu, contains(ModelActionType.delete));
    });
  });
}
