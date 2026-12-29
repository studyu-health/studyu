// SurveyQuestionFormView imports browser-only dependencies.
// Run with: `flutter test --platform chrome test/features/design/questionnaire/bool_question_options_test.dart`.
@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/design/enrollment/screener_question_form_controller.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/question_form_controller.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/question_form_data.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/types/bool_question_form_view.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/types/question_type.dart';
import 'package:studyu_designer_v2/features/forms/form_view_model.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/localization/app_localizations_de.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_localizations_ko.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

import '../../../utils/designer_test_theme.dart';

void main() {
  setUp(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  for (final MapEntry(key: name, value: create)
      in <String, QuestionFormViewModel Function()>{
        'survey': QuestionFormViewModel.new,
        'screener': ScreenerQuestionFormViewModel.new,
      }.entries) {
    testWidgets('Yes/No options of a new $name question stay locked', (
      tester,
    ) async {
      final viewModel = create();
      void expectLocked(String reason) => expect(
        viewModel.boolResponseOptionsArray.controls.map((c) => c.enabled),
        [false, false],
        reason: reason,
      );

      viewModel.questionTypeControl.value = SurveyQuestionType.bool;
      await tester.pump();
      expectLocked('after selecting Yes/No');

      viewModel.isDirty;
      expectLocked('after the dirty check');

      viewModel.questionTypeControl.value = SurveyQuestionType.choice;
      await tester.pump();
      expect(viewModel.choiceResponseOptionsArray.enabled, isTrue);
      viewModel.questionTypeControl.value = SurveyQuestionType.bool;
      await tester.pump();
      expectLocked('after switching the question type');

      viewModel.formMode = FormMode.readonly;
      viewModel.formMode = FormMode.edit;
      expectLocked('after a readonly/edit transition');

      if (viewModel is ScreenerQuestionFormViewModel) {
        expect(viewModel.responseOptionsLogicControls.enabled, isTrue);
      }

      await _pumpOptions(tester, viewModel);
      for (final field in tester.widgetList<TextField>(
        find.byType(TextField),
      )) {
        expect(field.enabled, isFalse);
      }
      // Let the zero-duration timers of the form listeners complete
      await tester.pump(const Duration(milliseconds: 1));
    });
  }

  testWidgets('Yes/No options do not take over Fitbit screening rules', (
    tester,
  ) async {
    final viewModel = ScreenerQuestionFormViewModel();
    viewModel.questionTypeControl.value = SurveyQuestionType.fitbit;
    await tester.pump();
    expect(
      viewModel.responseOptionsDisabledControls,
      everyElement(isA<FormControl<String>>()),
    );
    viewModel.responseOptionsLogicControls.controls.first.value = false;

    viewModel.questionTypeControl.value = SurveyQuestionType.bool;
    await tester.pump();
    expect(viewModel.responseOptionsLogicControls.value, [true, true]);
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('labels follow the locale and keep the qualification', (
    tester,
  ) async {
    final question = BooleanQuestion.withId()..prompt = 'Are you pregnant?';
    final viewModel = ScreenerQuestionFormViewModel(
      formData: BoolQuestionFormData.fromDomainModel(question, [
        EligibilityCriterion.withId()
          ..condition = (ChoiceExpression()
            ..target = question.id
            ..choices = {false}),
      ]),
    );

    for (final (AppLocalizations locale, List<String> labels) in [
      (AppLocalizationsEn(), ['Yes', 'No']),
      (AppLocalizationsDe(), ['Ja', 'Nein']),
      (AppLocalizationsKo(), ['예', '아니요']),
    ]) {
      AppTranslation.setForTesting(locale);
      await _pumpOptions(tester, viewModel);
      expect(
        tester
            .widgetList<EditableText>(find.byType(EditableText))
            .map((field) => field.controller.text),
        labels,
      );

      final data = viewModel.buildFormData();
      expect(data.responseOptionsValidity, {true: false, false: true});
      final condition =
          data.toEligibilityCriterion()!.condition as ChoiceExpression;
      expect(condition.choices, {false});
    }
  });
}

Future<void> _pumpOptions(
  WidgetTester tester,
  QuestionFormViewModel viewModel,
) => tester.pumpWidget(
  MaterialApp(
    theme: designerTestTheme(),
    home: Scaffold(
      body: SingleChildScrollView(
        child: ReactiveForm(
          formGroup: viewModel.form,
          child: BoolQuestionFormView(formViewModel: viewModel),
        ),
      ),
    ),
  ),
);
