@TestOn('browser')
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/design/measurements/survey/survey_form_controller.dart';
import 'package:studyu_designer_v2/features/design/measurements/survey/survey_form_data.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/question_form_data.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/types/choice_question_form_view.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/types/question_type.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/questionnaire_draft_autosave.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/questionnaire_form_data.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/utils/model_action.dart';

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  test('a new survey saves once before its first question', () async {
    final saved = <MeasurementSurveyFormData>[];
    final survey = MeasurementSurveyFormViewModel(
      study: Study.withId('owner'),
      onDraftChanged: (survey) async => saved.add(survey.buildDraftFormData()),
    );
    addTearDown(survey.dispose);

    expect(survey.isDraftDirty, isTrue);
    await survey.flushDraft();
    await survey.flushDraft();

    expect(saved.single.measurementId, survey.measurementId);
    expect(saved.single.questionnaireFormData.questionsData, isEmpty);
    expect(survey.isDraftDirty, isFalse);
  });

  testWidgets('question text autosaves once after typing pauses', (
    tester,
  ) async {
    final saved = <MeasurementSurveyFormData>[];
    final survey = _survey(saved);
    addTearDown(survey.dispose);
    await tester.pump(QuestionnaireDraftAutosave.debounce);
    expect(saved, isEmpty);

    final question = survey.questionModels.single;
    question.questionTextControl.value = 'Question';
    await tester.pump(const Duration(milliseconds: 100));
    question.questionTextControl.value = 'Question for today';
    await tester.pump(const Duration(milliseconds: 100));
    expect(saved, isEmpty);

    await tester.pump(QuestionnaireDraftAutosave.debounce);
    expect(
      saved.single.questionnaireFormData.questionsData!.single.questionText,
      'Question for today',
    );
    expect(survey.isDraftDirty, isFalse);
    expect(survey.questionModels.single, same(question));
  });

  test(
    'editing a survey title keeps its unset introduction and outro',
    () async {
      final saved = <MeasurementSurveyFormData>[];
      final survey = _survey(saved);
      addTearDown(survey.dispose);

      survey.surveyTitleControl.value = 'Updated survey title';
      await survey.flushDraft();

      final task = saved.single.toQuestionnaireTask();
      expect(task.title, 'Updated survey title');
      expect(task.toJson(), isNot(contains('header')));
      expect(task.toJson(), isNot(contains('footer')));
    },
  );

  test(
    'editing a survey title keeps existing schedule periods and reminders',
    () async {
      final saved = <MeasurementSurveyFormData>[];
      final task = _data('Original question').toQuestionnaireTask();
      task.schedule
        ..completionPeriods = [
          CompletionPeriod(
            id: 'morning',
            unlockTime: StudyUTimeOfDay(hour: 8),
            lockTime: StudyUTimeOfDay(hour: 10),
          ),
          CompletionPeriod(
            id: 'evening',
            unlockTime: StudyUTimeOfDay(hour: 18),
            lockTime: StudyUTimeOfDay(hour: 20),
          ),
        ]
        ..reminders = [StudyUTimeOfDay(hour: 9), StudyUTimeOfDay(hour: 19)];
      final survey = MeasurementSurveyFormViewModel(
        study: Study.withId('owner'),
        formData: MeasurementSurveyFormData.fromDomainModel(task),
        onDraftChanged: (survey) async =>
            saved.add(survey.buildDraftFormData()),
      );
      addTearDown(survey.dispose);

      survey.surveyTitleControl.value = 'Updated survey title';
      await survey.flushDraft();

      final result = saved.single.toQuestionnaireTask();
      expect(result.schedule.toJson(), task.schedule.toJson());
      expect(
        result.questions.questions.single.toJson(),
        isNot(contains('rationale')),
      );
    },
  );

  test('duplicating a survey remaps visibility targets in the copy', () {
    final first = _boolean('Original question');
    final second = BoolQuestionFormData(
      questionId: 'target',
      questionText: 'Follow-up question',
      questionType: SurveyQuestionType.bool,
      conditional: QuestionConditional<bool>.withCondition(
        CompositeExpression(
          logicType: LogicType.and,
          expressions: [
            NotExpression()
              ..expression = (BooleanExpression()..target = first.questionId),
          ],
        ),
      ),
    );
    final original = _data('Original question', questions: [first, second]);
    final duplicate = original.copy();

    final copied = duplicate.questionnaireFormData.questionsData!;
    final copyExpression =
        copied.last.conditional!.condition.expressions.single as NotExpression;
    expect(duplicate.measurementId, isNot(original.measurementId));
    expect(copied.first.questionId, isNot(first.questionId));
    expect(
      (copyExpression.expression as BooleanExpression).target,
      copied.first.questionId,
    );

    final originalExpression =
        second.conditional!.condition.expressions.single as NotExpression;
    expect(
      (originalExpression.expression as BooleanExpression).target,
      first.questionId,
    );
  });

  test('draft question and choice identifiers survive blank edits', () async {
    final saved = <MeasurementSurveyFormData>[];
    final survey = _survey(saved);
    addTearDown(survey.dispose);

    final question = survey.addDraftQuestion();
    await survey.flushDraft();
    final initial =
        saved.single.questionnaireFormData.questionsData!.last
            as ChoiceQuestionFormData;
    expect(initial.questionId, question.questionId);
    expect(initial.questionText, isEmpty);

    question.onNewItem();
    await survey.flushDraft();
    final choice =
        question.choiceResponseOptionsArray.controls.last
            as FormControl<Choice>;
    final choiceId = choice.value!.id;
    final accessor = ChoiceValueAccessor(choice);
    choice.value = accessor.viewToModelValue('Choice');
    await survey.flushDraft();
    choice.value = accessor.viewToModelValue('');
    await survey.flushDraft();

    final edited =
        saved.last.questionnaireFormData.questionsData!.last
            as ChoiceQuestionFormData;
    expect(edited.questionId, initial.questionId);
    expect(edited.answerOptions.last.id, choiceId);
    expect(edited.answerOptions.last.text, isEmpty);
    expect(survey.questionModels.length, 2);
  });

  test('a save in progress queues another draft save', () async {
    final saved = <MeasurementSurveyFormData>[];
    final firstSave = Completer<void>();
    final survey = MeasurementSurveyFormViewModel(
      study: Study.withId('owner'),
      formData: _data('Original question'),
      onDraftChanged: (survey) async {
        saved.add(survey.buildDraftFormData());
        if (saved.length == 1) await firstSave.future;
      },
    );
    addTearDown(survey.dispose);

    survey.surveyIntroTextControl.value = 'First edit';
    final first = survey.flushDraft();
    await Future<void>.delayed(Duration.zero);
    survey.surveyIntroTextControl.value = 'Second edit';
    final second = survey.flushDraft();
    firstSave.complete();
    await Future.wait([first, second]);

    expect(saved.map((survey) => survey.introText), [
      'First edit',
      'Second edit',
    ]);
    expect(survey.isDraftDirty, isFalse);
  });

  test('retry saves local edits after a failed draft save', () async {
    var attempts = 0;
    final survey = MeasurementSurveyFormViewModel(
      study: Study.withId('owner'),
      formData: _data('Original question'),
      onDraftChanged: (_) async {
        attempts++;
        if (attempts == 1) throw StateError('Save failed');
      },
    );
    addTearDown(survey.dispose);

    final question = survey.questionModels.single;
    question.questionTextControl.value = 'Edited question';
    await survey.flushDraft();
    expect(survey.isDraftDirty, isTrue);
    expect(question.questionTextControl.value, 'Edited question');

    await survey.flushDraft();
    expect(attempts, 2);
    expect(survey.isDraftDirty, isFalse);
  });

  test('an unsafe scale range stays local until corrected', () async {
    final saved = <MeasurementSurveyFormData>[];
    final survey = _survey(saved);
    addTearDown(survey.dispose);
    final question = survey.questionModels.single;
    question.questionTypeControl.value = SurveyQuestionType.scale;
    question.scaleMinValueControl.value = 20;
    await survey.flushDraft();

    expect(saved, isEmpty);
    expect(survey.isDraftDirty, isTrue);

    question.scaleMaxValueControl.value = 30;
    await survey.flushDraft();
    final scale =
        saved.single.questionnaireFormData.questionsData!.single
            as ScaleQuestionFormData;
    expect(scale.minValue, 20);
    expect(scale.maxValue, 30);
  });

  test(
    'a remote draft updates clean questions and preserves pending edits',
    () async {
      final saved = <MeasurementSurveyFormData>[];
      final survey = _survey(saved);
      addTearDown(survey.dispose);
      final question = survey.questionModels.single;

      survey.applyRemoteDraft(_data('Remote question'));
      expect(survey.questionModels.single, same(question));
      expect(question.questionTextControl.value, 'Remote question');
      expect(survey.isDraftDirty, isFalse);

      question.questionTextControl.value = 'Local question';
      survey.applyRemoteDraft(_data('Other remote question'));
      expect(question.questionTextControl.value, 'Local question');
      expect(survey.isDraftDirty, isTrue);

      await survey.flushDraft();
      expect(
        saved.single.questionnaireFormData.questionsData!.single.questionText,
        'Local question',
      );
    },
  );

  test('deleting a question removes conditions that reference it', () async {
    final saved = <MeasurementSurveyFormData>[];
    final first = _boolean('Original question');
    final second = BoolQuestionFormData(
      questionId: 'target',
      questionText: 'Follow-up question',
      questionType: SurveyQuestionType.bool,
      conditional: QuestionConditional<bool>.withCondition(
        CompositeExpression(
          logicType: LogicType.and,
          expressions: [BooleanExpression()..target = first.questionId],
        ),
      ),
    );
    final survey = MeasurementSurveyFormViewModel(
      study: Study.withId('owner'),
      formData: _data('Original question', questions: [first, second]),
      onDraftChanged: (survey) async => saved.add(survey.buildDraftFormData()),
    );
    addTearDown(survey.dispose);
    expect(survey.questionModels.last.conditionModels, hasLength(1));

    final delete = survey
        .availablePopupActions(survey.questionModels.first)
        .singleWhere((action) => action.type == ModelActionType.delete);
    await delete.onExecute();
    await survey.flushDraft();

    final remaining = saved.single.questionnaireFormData.questionsData!.single;
    expect(remaining.questionId, second.questionId);
    expect(remaining.conditional, isNull);
  });
}

MeasurementSurveyFormViewModel _survey(List<MeasurementSurveyFormData> saved) {
  return MeasurementSurveyFormViewModel(
    study: Study.withId('owner'),
    formData: _data('Original question'),
    onDraftChanged: (survey) async => saved.add(survey.buildDraftFormData()),
  );
}

MeasurementSurveyFormData _data(
  String question, {
  List<QuestionFormData>? questions,
}) {
  return MeasurementSurveyFormData(
    measurementId: 'survey',
    instanceId: 'instance',
    title: 'Survey',
    questionnaireFormData: QuestionnaireFormData(
      questionsData: questions ?? [_boolean(question)],
    ),
    isTimeLocked: false,
    hasReminder: false,
  );
}

BoolQuestionFormData _boolean(String text) => BoolQuestionFormData(
  questionId: 'question',
  questionText: text,
  questionType: SurveyQuestionType.bool,
);
