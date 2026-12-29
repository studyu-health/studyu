// StudyDesignEnrollmentFormView imports browser-only routing dependencies.
// Run with: `flutter test --platform chrome test/features/design/enrollment/enrollment_type_semantics_test.dart`.
@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/participation.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/features/design/enrollment/enrollment_form_controller.dart';
import 'package:studyu_designer_v2/features/design/enrollment/enrollment_form_view.dart';
import 'package:studyu_designer_v2/features/design/study_form_providers.dart';
import 'package:studyu_designer_v2/features/study/study_controller.dart';
import 'package:studyu_designer_v2/features/study/study_controller_state.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/model_repository.dart';

import '../../../utils/designer_test_theme.dart';
import '../../dashboard/dashboard_controller_pagination_test.mocks.dart';

const _studyId = 'study-1';

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  testWidgets('enrollment type radios are named by the short title only', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final study = Study.withId(_studyId);
    final router = GoRouter(routes: []);
    final viewModel = EnrollmentFormViewModel(study: study, router: router);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          studyControllerProvider(_studyId)
              .overrideWith(() => _FakeStudyController(study)),
          enrollmentFormViewModelProvider(_studyId)
              .overrideWithValue(viewModel),
        ],
        child: MaterialApp(
          theme: designerTestTheme(),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: StudyDesignEnrollmentFormView(_studyId),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final option in viewModel.enrollmentTypeControlOptions) {
      expect(
        tester.getSemantics(
          find.byType(Radio<Participation>).at(option.value.index),
        ),
        isSemantics(label: option.value.whoShort, hint: option.description),
        reason: option.value.whoShort,
      );
    }
    semantics.dispose();
  });
}

class _FakeStudyController(final Study study) extends StudyController {
  @override
  StudyControllerState build(StudyID studyId) => StudyControllerState(
    studyId: studyId,
    studyRepository: MockStudyRepository(),
    router: GoRouter(routes: []),
    currentUser: null,
    studyWithMetadata: WrappedModel(study),
  );
}
