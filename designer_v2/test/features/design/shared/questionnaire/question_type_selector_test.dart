// SurveyQuestionFormView imports browser-only dependencies.
// Run with: `flutter test --platform chrome test/features/design/shared/questionnaire/question_type_selector_test.dart`.
@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/design/enrollment/enrollment_form_controller.dart';
import 'package:studyu_designer_v2/features/design/enrollment/screener_question_form_controller.dart';
import 'package:studyu_designer_v2/features/design/measurements/survey/survey_form_controller.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/question_form_controller.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/question_form_data.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/question_form_view.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/types/choice_question_form_view.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/types/question_type.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/types/scale_question_form_view.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/utils/model_action.dart';

import '../../../../utils/designer_test_theme.dart';

Finder _typeSelector() => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      widget.properties.label == tr.form_field_question_response_options,
);

bool _hasTapInSubtree(SemanticsNode node) {
  if (node.getSemanticsData().hasAction(SemanticsAction.tap)) return true;
  var found = false;
  node.visitChildren((child) {
    found = _hasTapInSubtree(child);
    return !found;
  });
  return found;
}

Future<void> _pumpQuestionForm(
  WidgetTester tester,
  QuestionFormViewModel viewModel,
) async {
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
}

Future<void> _selectType(WidgetTester tester, String label) async {
  await tester.tap(_typeSelector());
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

QuestionFormData _formDataOf(SurveyQuestionType type) {
  final viewModel = QuestionFormViewModel();
  viewModel.questionTypeControl.value = type;
  viewModel.questionTextControl.value = type.name;
  return viewModel.buildFormData();
}

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  testWidgets('question type selector node is named by its label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final viewModel = QuestionFormViewModel();
    await _pumpQuestionForm(tester, viewModel);

    expect(_typeSelector(), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('question type selector node is not a table cell', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final viewModel = QuestionFormViewModel();
    await _pumpQuestionForm(tester, viewModel);

    final data = tester.getSemantics(_typeSelector()).getSemanticsData();
    expect(data.role, isNot(SemanticsRole.cell));
    semantics.dispose();
  });

  testWidgets('question type selector exposes a tap action', (tester) async {
    final semantics = tester.ensureSemantics();
    final viewModel = QuestionFormViewModel();
    await _pumpQuestionForm(tester, viewModel);

    expect(_hasTapInSubtree(tester.getSemantics(_typeSelector())), isTrue);
    semantics.dispose();
  });

  testWidgets('question type selector shows the selected type label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final viewModel = QuestionFormViewModel();
    viewModel.questionTypeControl.value = SurveyQuestionType.scale;
    await _pumpQuestionForm(tester, viewModel);

    expect(
      find.descendant(
        of: _typeSelector(),
        matching: find.text(SurveyQuestionType.scale.string),
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('question type menu lists every question type', (tester) async {
    final semantics = tester.ensureSemantics();
    final viewModel = QuestionFormViewModel();
    await _pumpQuestionForm(tester, viewModel);

    await tester.tap(_typeSelector());
    await tester.pumpAndSettle();
    for (final type in SurveyQuestionType.values) {
      expect(find.text(type.string), findsWidgets, reason: type.name);
    }
    semantics.dispose();
  });

  testWidgets('scale is created from the type selector and can be switched', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final viewModel = QuestionFormViewModel();
    await _pumpQuestionForm(tester, viewModel);
    expect(find.byType(ScaleQuestionFormView), findsNothing);

    await _selectType(tester, SurveyQuestionType.scale.string);
    expect(viewModel.questionTypeControl.value, SurveyQuestionType.scale);
    expect(find.byType(ScaleQuestionFormView), findsOneWidget);

    await _selectType(tester, SurveyQuestionType.choice.string);
    expect(viewModel.questionTypeControl.value, SurveyQuestionType.choice);
    expect(find.byType(ScaleQuestionFormView), findsNothing);
    expect(find.byType(ChoiceQuestionFormView), findsOneWidget);

    await _selectType(tester, SurveyQuestionType.scale.string);
    expect(viewModel.questionTypeControl.value, SurveyQuestionType.scale);
    expect(find.byType(ScaleQuestionFormView), findsOneWidget);
    semantics.dispose();
  });

  group('screener question', () {
    const excludedTypes = {
      SurveyQuestionType.image,
      SurveyQuestionType.audio,
      SurveyQuestionType.fitbit,
      SurveyQuestionType.pain,
    };

    testWidgets('type menu excludes media and health data', (tester) async {
      await _pumpQuestionForm(tester, ScreenerQuestionFormViewModel());

      await tester.tap(_typeSelector());
      await tester.pumpAndSettle();

      for (final type in SurveyQuestionType.values) {
        expect(
          find.text(type.string),
          excludedTypes.contains(type) ? findsNothing : findsWidgets,
          reason: type.name,
        );
      }
    });

    for (final question in <Question>[
      ImageCapturingQuestion(),
      AudioRecordingQuestion(maxRecordingDurationSeconds: 60),
      PainQuestion(),
    ]) {
      final type = SurveyQuestionType.of(question);

      testWidgets('keeps the type of an existing ${type.name} question', (
        tester,
      ) async {
        question
          ..id = 'existing'
          ..prompt = 'Existing question';
        final viewModel = ScreenerQuestionFormViewModel(
          formData: QuestionFormData.fromDomainModel(question, []),
        );
        await _pumpQuestionForm(tester, viewModel);

        expect(
          find.descendant(
            of: _typeSelector(),
            matching: find.text(type.string),
          ),
          findsOneWidget,
        );
        expect(viewModel.buildFormData().questionType, type);

        await _selectType(tester, SurveyQuestionType.choice.string);
        expect(
          viewModel.questionTypeControlOptions.map((option) => option.value),
          isNot(contains(type)),
        );
      });
    }

    // The Fitbit form needs the credentials of a study, so this has no widget
    test('keeps the type of an existing fitbit question', () {
      final question = FitbitQuestion(types: [FitbitQuestionType.steps])
        ..id = 'existing'
        ..prompt = 'Existing question';
      final viewModel = ScreenerQuestionFormViewModel(
        formData: QuestionFormData.fromDomainModel(question, []),
      );
      Iterable<SurveyQuestionType> options() =>
          viewModel.questionTypeControlOptions.map((option) => option.value);

      expect(options(), contains(SurveyQuestionType.fitbit));
      expect(viewModel.buildFormData().questionType, SurveyQuestionType.fitbit);

      viewModel.questionTypeControl.value = SurveyQuestionType.choice;
      expect(options(), isNot(contains(SurveyQuestionType.fitbit)));
    });

    test('cannot be duplicated if its type is excluded', () {
      final enrollment = EnrollmentFormViewModel(
        study: Study.withId('study-1'),
        router: GoRouter(routes: []),
      );
      final survey = MeasurementSurveyFormViewModel(
        study: Study.withId('study-1'),
      );

      for (final type in SurveyQuestionType.values) {
        final formData = _formDataOf(type);

        expect(
          enrollment
              .availablePopupActions(
                ScreenerQuestionFormViewModel(formData: formData),
              )
              .map((action) => action.type),
          excludedTypes.contains(type)
              ? [ModelActionType.delete]
              : [ModelActionType.duplicate, ModelActionType.delete],
          reason: type.name,
        );
        expect(
          survey
              .availablePopupActions(QuestionFormViewModel(formData: formData))
              .map((action) => action.type),
          [ModelActionType.duplicate, ModelActionType.delete],
          reason: type.name,
        );
      }
    });
  });
}
