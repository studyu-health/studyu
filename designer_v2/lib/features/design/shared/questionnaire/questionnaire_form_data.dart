import 'dart:convert';

import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/question_form_data.dart';
import 'package:studyu_designer_v2/features/forms/form_data.dart';

class QuestionnaireFormData({final List<QuestionFormData>? questionsData})
    implements IFormData {
  factory fromDomainModel(
    StudyUQuestionnaire questionnaire,
    List<EligibilityCriterion> eligibilityCriteria,
  ) {
    return QuestionnaireFormData(
      questionsData: questionnaire.questions
          .map(
            (question) => QuestionFormData.fromDomainModel(
              question,
              // Collect all eligibility criteria for this question
              eligibilityCriteria
                  .where(
                    (c) =>
                        c.condition is ValueExpression &&
                        (c.condition as ValueExpression).target == question.id,
                  )
                  .toList(),
            ),
          )
          .toList(),
    );
  }

  StudyUQuestionnaire toQuestionnaire() {
    final questionnaire = StudyUQuestionnaire();
    questionnaire.questions = (questionsData != null)
        ? questionsData!.map((formData) => formData.toQuestion()).toList()
        : [];
    return questionnaire;
  }

  List<EligibilityCriterion> toEligibilityCriteria() {
    return questionsData
            ?.map((q) => q.toEligibilityCriterion())
            .nonNulls
            .toList() ??
        [];
  }

  void applyScreenerTo(Study study) {
    final previousQuestions = {
      for (final question in study.questionnaire.questions)
        question.id: question,
    };
    final nextQuestions = {
      for (final question in questionsData ?? <QuestionFormData>[])
        question.id: question,
    };
    final changedCriteria = <String, EligibilityCriterion?>{};

    for (final previous in previousQuestions.values) {
      final next = nextQuestions[previous.id];
      if (next == null) {
        changedCriteria[previous.id] = null;
        continue;
      }
      final existing = QuestionFormData.fromDomainModel(
        previous,
        study.eligibilityCriteria.where((criterion) {
          final condition = criterion.condition;
          return condition is ValueExpression &&
              condition.target == previous.id;
        }).toList(),
      );
      final formerCondition = existing.toEligibilityCriterion()?.condition;
      next.sourceEligibilityCriterion = existing.sourceEligibilityCriterion;
      final nextCriterion = next.toEligibilityCriterion();
      if (jsonEncode(formerCondition) != jsonEncode(nextCriterion?.condition)) {
        changedCriteria[previous.id] = nextCriterion;
      }
    }

    study.questionnaire = toQuestionnaire();
    study.eligibilityCriteria = [
      for (final criterion in study.eligibilityCriteria)
        if (criterion.condition is! ValueExpression ||
            !changedCriteria.containsKey(
              (criterion.condition as ValueExpression).target,
            ))
          criterion,
      ...changedCriteria.values.nonNulls,
      for (final question in nextQuestions.values)
        if (!previousQuestions.containsKey(question.id))
          ?question.toEligibilityCriterion(),
    ];
  }

  @override
  QuestionnaireFormData copy() {
    final originals = questionsData;
    if (originals == null) return QuestionnaireFormData();
    final copies = originals.map((question) => question.copy()).toList();
    final copiedIds = {
      for (final (index, original) in originals.indexed)
        original.id: copies[index].id,
    };
    for (final question in copies) {
      if (question.conditional?.condition case final condition?) {
        _replaceQuestionTargets(condition, copiedIds);
      }
    }
    return QuestionnaireFormData(questionsData: copies);
  }

  void _replaceQuestionTargets(
    Expression expression,
    Map<String, String> copiedIds,
  ) {
    switch (expression) {
      case CompositeExpression(:final expressions):
        for (final child in expressions) {
          _replaceQuestionTargets(child, copiedIds);
        }
      case NotExpression(expression: final child):
        _replaceQuestionTargets(child, copiedIds);
      case ValueExpression(:final target):
        expression.target = copiedIds[target] ?? target;
    }
  }

  @override
  FormDataID get id => throw UnimplementedError(); // not available
}
