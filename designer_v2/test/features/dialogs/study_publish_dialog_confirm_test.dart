@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mockito/mockito.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/common_views/primary_button.dart';
import 'package:studyu_designer_v2/features/dialogs/publish/study_publish_dialog_confirm.dart';
import 'package:studyu_designer_v2/features/study/study_controller.dart';
import 'package:studyu_designer_v2/features/study/study_controller_state.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/fitbit_credentials_repository.dart';
import 'package:studyu_designer_v2/repositories/model_repository.dart';
import 'package:studyu_designer_v2/repositories/study_repository.dart';
import 'package:studyu_designer_v2/routing/router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

class _Repository() extends Mock implements StudyRepository {
  Study? launchedStudy;

  @override
  Future<void> launch(Study study) async {
    launchedStudy = study;
  }
}

class _Controller(final StudyControllerState initialState)
    extends StudyController {
  @override
  StudyControllerState build(String studyId) => initialState;

  void emitSaving() =>
      state = state.copyWith(syncState: const AsyncValue.loading());

  /// Like the repository, which changes the study in the same wrapper
  void emitOverlappingSave(Study study) {
    initialState.studyWithMetadata!.model = study;
    emitSaving();
  }

  void emitStudy(Study study) =>
      state = state.copyWith(studyWithMetadata: WrappedModel(study));
}

class _AuthRepository() extends Fake implements AuthRepository {
  @override
  User? get currentUser => const User(
    id: 'owner',
    appMetadata: {},
    userMetadata: {},
    aud: 'authenticated',
    createdAt: '2026-01-01',
  );
}

class _FitbitCredentialsRepository()
    extends Fake
    implements FitbitCredentialsRepository;

/// A draft with all values that a launch requires
Study _completeStudy() => Study('study', 'owner')
  ..title = 'Study'
  ..description = 'Description'
  ..iconName = 'abacus'
  ..participation = Participation.invite
  ..contact = (Contact()
    ..organization = 'Organization'
    ..institutionalReviewBoard = 'Board'
    ..institutionalReviewBoardNumber = '1'
    ..researchers = 'Researcher'
    ..email = 'mail@example.com'
    ..phone = '123')
  ..interventions = [Intervention('a', 'A'), Intervention('b', 'B')]
  ..observations = [
    QuestionnaireTask.withId()
      ..title = 'Survey'
      ..questions.questions = [BooleanQuestion.withId()..prompt = 'Question'],
  ];

Future<(_Controller, _Repository)> _pumpDialog(
  WidgetTester tester,
  Study study,
) async {
  await tester.binding.setSurfaceSize(const Size(1000, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final repository = _Repository();
  final router = GoRouter(routes: []);
  addTearDown(router.dispose);
  final controller = _Controller(
    StudyControllerState(
      studyId: study.id,
      studyRepository: repository,
      router: router,
      currentUser: null,
      studyWithMetadata: WrappedModel(study),
    ),
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        studyControllerProvider(study.id).overrideWith(() => controller),
        routerProvider.overrideWithValue(router),
        studyRepositoryProvider.overrideWithValue(repository),
        authRepositoryProvider.overrideWithValue(_AuthRepository()),
        fitbitCredentialsRepositoryProvider(study.id)
            .overrideWithValue(_FitbitCredentialsRepository()),
      ],
      child: MaterialApp(
        home: Scaffold(body: PublishConfirmationDialog(study.id)),
      ),
    ),
  );
  return (controller, repository);
}

void main() {
  final localizations = AppLocalizationsEn();
  setUpAll(() => AppTranslation.setForTesting(localizations));

  for (final (published, sharing, toRegistry, expected) in [
    (false, ResultSharing.private, true, ResultSharing.private),
    (true, ResultSharing.public, false, ResultSharing.private),
    (true, ResultSharing.public, true, ResultSharing.public),
    (false, ResultSharing.organization, false, ResultSharing.organization),
  ]) {
    testWidgets('Launch $sharing with registry $published to $toRegistry', (
      tester,
    ) async {
      final study = _completeStudy()
        ..registryPublished = published
        ..resultSharing = sharing;
      final (controller, repository) = await _pumpDialog(tester, study);

      bool? isChecked() => tester.widget<Checkbox>(find.byType(Checkbox)).value;
      expect(isChecked(), published);
      if (published != toRegistry) {
        await tester.tap(find.byType(Checkbox));
        await tester.pump();
      }

      // An autosave can finish while the dialog is open
      controller.emitSaving();
      await tester.pumpAndSettle();
      expect(isChecked(), toRegistry);

      await tester.tap(find.byType(PrimaryButton));
      await tester.pumpAndSettle();
      expect(repository.launchedStudy!.registryPublished, toRegistry);
      expect(repository.launchedStudy!.resultSharing, expected);

      // The draft only changes when the launch is saved
      expect(study.registryPublished, published);
      expect(study.resultSharing, sharing);
    });
  }

  for (final (name, makeInvalid, message)
      in <(String, void Function(Study), String)>[
        (
          'an invalid email',
          (study) => study.contact.email = 'invalid',
          localizations.form_field_contact_email_email,
        ),
        (
          'an invalid website',
          (study) => study.contact.website = 'invalid',
          localizations.form_field_website_pattern,
        ),
        (
          'an empty required field',
          (study) => study.contact.organization = '',
          localizations.form_field_organization_required,
        ),
      ]) {
    testWidgets('Launch is refused after an autosave of $name', (tester) async {
      final (controller, repository) = await _pumpDialog(
        tester,
        _completeStudy(),
      );
      expect(find.textContaining(tr.form_invalid_prompt), findsNothing);

      final invalidStudy = _completeStudy();
      makeInvalid(invalidStudy);
      controller.emitStudy(invalidStudy);
      await tester.pumpAndSettle();

      expect(find.textContaining(message), findsOneWidget);
      await tester.tap(find.byType(PrimaryButton));
      await tester.pumpAndSettle();
      expect(repository.launchedStudy, isNull);

      controller.emitStudy(_completeStudy());
      await tester.pumpAndSettle();

      expect(find.textContaining(tr.form_invalid_prompt), findsNothing);
      await tester.tap(find.byType(PrimaryButton));
      await tester.pumpAndSettle();
      expect(repository.launchedStudy, isNotNull);
    });

    testWidgets('Launch is refused during overlapping saves of $name', (
      tester,
    ) async {
      final (controller, repository) = await _pumpDialog(
        tester,
        _completeStudy(),
      );
      controller.emitSaving();
      await tester.pumpAndSettle();

      final invalidStudy = _completeStudy();
      makeInvalid(invalidStudy);
      controller.emitOverlappingSave(invalidStudy);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PrimaryButton));
      await tester.pumpAndSettle();
      expect(repository.launchedStudy, isNull);
      expect(find.textContaining(message), findsOneWidget);
    });
  }
}
