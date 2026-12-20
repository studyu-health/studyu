// StudyDesignInfoFormView imports browser-only routing dependencies.
// Run with: `flutter test --platform chrome test/features/design/info/study_info_fields_semantics_test.dart`.
@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/features/design/info/study_info_form_controller.dart';
import 'package:studyu_designer_v2/features/design/info/study_info_form_view.dart';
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

  for (final text in ['filled', '']) {
    testWidgets(
      'study info text fields are named by their label (text: "$text")',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final study = Study.withId(_studyId);
        final viewModel = StudyInfoFormViewModel(study: study);
        final fields = {
          tr.form_field_study_description: viewModel.descriptionControl,
          tr.form_field_organization: viewModel.organizationControl,
          tr.form_field_review_board: viewModel.reviewBoardControl,
          tr.form_field_review_board_number: viewModel.reviewBoardNumberControl,
          tr.form_field_researchers: viewModel.researchersControl,
          tr.form_field_website: viewModel.websiteControl,
          tr.form_field_contact_email: viewModel.emailControl,
          tr.form_field_contact_phone: viewModel.phoneControl,
          tr.form_field_contact_additional_info:
              viewModel.additionalInfoControl,
        };
        final hints = {
          tr.form_field_study_description: tr.form_field_study_description_hint,
        };
        for (final control in fields.values) {
          control.value = text;
        }

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              studyControllerProvider(_studyId)
                  .overrideWith(() => _FakeStudyController(study)),
              studyInfoFormViewModelProvider(_studyId)
                  .overrideWithValue(viewModel),
            ],
            child: MaterialApp(
              theme: designerTestTheme(),
              home: const Scaffold(
                body: SingleChildScrollView(
                  child: StudyDesignInfoFormView(_studyId),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        for (final MapEntry(key: label, value: control) in fields.entries) {
          expect(
            tester.getSemantics(
              find.descendant(
                of: find.byWidgetPredicate(
                  (widget) =>
                      widget is ReactiveTextField &&
                      widget.formControl == control,
                ),
                matching: find.byType(EditableText),
              ),
            ),
            isSemantics(
              label: label,
              value: text,
              hint: hints[label],
              isTextField: true,
            ),
            reason: label,
          );
        }
        semantics.dispose();
      },
    );
  }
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
