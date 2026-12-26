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

  for (final text in ['filled', '']) {
    testWidgets(
      'question text fields are named by their label (text: "$text")',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final viewModel = QuestionFormViewModel();
        viewModel.questionTextControl.value = text;
        viewModel.questionInfoTextControl.value = text;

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
        if (text.isEmpty) {
          await tester.tap(
            find.text('+ ${tr.form_field_question_help_text_add}'),
          );
          await tester.pumpAndSettle();
        }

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
                      widget is ReactiveTextField &&
                      widget.formControl == control,
                ),
                matching: find.byType(EditableText),
              ),
            ),
            isSemantics(
              label: label,
              value: text,
              hint: label == tr.form_field_question_help_text
                  ? tr.form_field_question_help_text_hint
                  : null,
              isTextField: true,
            ),
            reason: label,
          );
        }
        semantics.dispose();
      },
    );
  }

  testWidgets('choice question switches expose their label and state', (
    tester,
  ) async {
    final viewModel = QuestionFormViewModel();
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

    void expectSwitch(int index, String label, bool toggled) => expect(
      tester.getSemantics(find.byType(Switch).at(index)),
      isSemantics(
        label: label,
        hasTapAction: true,
        hasToggledState: true,
        isToggled: toggled,
      ),
    );

    expectSwitch(0, tr.form_field_response_choice_multiple, false);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expectSwitch(0, tr.form_field_response_choice_multiple, true);
    expectSwitch(
      1,
      tr.form_field_response_choice_required,
      viewModel.isSelectionRequiredControl.value!,
    );
  });
}
