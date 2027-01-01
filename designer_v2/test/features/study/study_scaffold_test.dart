@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mockito/mockito.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/design/info/study_info_form_controller.dart';
import 'package:studyu_designer_v2/features/design/study_design_page_view.dart';
import 'package:studyu_designer_v2/features/design/study_form_providers.dart';
import 'package:studyu_designer_v2/features/study/study_controller.dart';
import 'package:studyu_designer_v2/features/study/study_controller_state.dart';
import 'package:studyu_designer_v2/features/study/study_scaffold.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/fitbit_credentials_repository.dart';
import 'package:studyu_designer_v2/repositories/model_repository.dart';
import 'package:studyu_designer_v2/repositories/study_repository.dart';
import 'package:studyu_designer_v2/routing/router.dart';
import 'package:studyu_designer_v2/utils/model_action.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

import '../../utils/designer_test_theme.dart';

class _Repository() extends Mock implements StudyRepository {
  final savedTitles = <String?>[];

  @override
  List<ModelAction> availableActions(Study model) => [];

  @override
  Future<WrappedModel<Study>?> save(
    Study model, {
    bool runOptimistically = true,
    Future<Study> Function(Study model)? persist,
  }) async {
    savedTitles.add(model.title);
    return WrappedModel(model);
  }
}

class _Controller(final StudyControllerState initialState)
    extends StudyController {
  @override
  StudyControllerState build(String studyId) => initialState;

  void emitSaved() => state = state.copyWith(lastSynced: DateTime.now());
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

class const _DesignPage(super.studyId) extends StudyDesignPageWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) => const SizedBox();
}

Future<(StudyInfoFormViewModel, _Controller, _Repository)> _pumpScaffold(
  WidgetTester tester,
  Study study,
) async {
  await tester.binding.setSurfaceSize(const Size(1500, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final repository = _Repository();
  final router = GoRouter(routes: []);
  addTearDown(router.dispose);
  final controller = _Controller(
    StudyControllerState(
      studyId: study.id,
      studyRepository: repository,
      router: router,
      currentUser: _AuthRepository().currentUser,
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
        theme: designerTestTheme(),
        home: StudyScaffold(
          studyId: study.id,
          drawer: null,
          body: _DesignPage(study.id),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 1));
  final formViewModel = ProviderScope.containerOf(
    tester.element(find.byType(StudyScaffold)),
  ).read(studyInfoFormViewModelProvider(study.id));
  return (formViewModel, controller, repository);
}

void main() {
  final saved = find.byIcon(Icons.check_circle_rounded);
  final unsaved = find.byIcon(Icons.sync_disabled_rounded);
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  testWidgets('a draft is shown as saved only after the autosave', (
    tester,
  ) async {
    final (formViewModel, controller, repository) = await _pumpScaffold(
      tester,
      Study('study', 'owner')..title = 'Study',
    );
    expect(saved, findsOneWidget);

    formViewModel.titleControl.value = '';
    await tester.pump();
    expect(saved, findsNothing);
    expect(unsaved, findsOneWidget);

    formViewModel.titleControl.value = 'New title';
    await tester.pump();
    expect(repository.savedTitles, isEmpty);
    expect(saved, findsNothing);
    expect(unsaved, findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(repository.savedTitles, ['New title']);
    controller.emitSaved();
    await tester.pumpAndSettle(const Duration(milliseconds: 1));
    expect(saved, findsOneWidget);
    expect(unsaved, findsNothing);
  });

  testWidgets('a read-only draft is shown as saved', (tester) async {
    final (formViewModel, _, _) = await _pumpScaffold(
      tester,
      Study('study', 'another-user')
        ..title = 'Study'
        ..registryPublished = true,
    );

    expect(formViewModel.isReadonly, isTrue);
    expect(saved, findsOneWidget);
    expect(unsaved, findsNothing);
  });
}
