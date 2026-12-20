// SurveyQuestionFormView imports browser-only dependencies.
// Run with: `flutter test --platform chrome test/features/design/questionnaire/question_form_view_semantics_test.dart`.
@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/question_form_controller.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/question_form_view.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

import '../../../utils/designer_test_theme.dart';

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  testWidgets('filled question text fields keep their accessible labels', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final viewModel = QuestionFormViewModel();
    viewModel.questionTextControl.value = 'filled';
    viewModel.questionInfoTextControl.value = 'filled';

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: designerTestTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReactiveForm(
                formGroup: viewModel.form,
                child: SurveyQuestionFormView(
                  formViewModel: viewModel,
                  studyId: 'study-1',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final fields = {
      tr.form_field_question: viewModel.questionTextControl,
      tr.form_field_question_help_text: viewModel.questionInfoTextControl,
    };
    for (final MapEntry(key: label, value: control) in fields.entries) {
      expect(
        tester.getSemantics(
          find.descendant(
            of: find.byWidgetPredicate(
              (widget) =>
                  widget is ReactiveTextField && widget.formControl == control,
            ),
            matching: find.byType(EditableText),
          ),
        ),
        isSemantics(label: label, value: 'filled', isTextField: true),
        reason: label,
      );
    }
    semantics.dispose();
  });
}
