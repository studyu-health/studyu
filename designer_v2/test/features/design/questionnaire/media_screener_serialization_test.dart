import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/question_form_data.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/types/question_type.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/questionnaire_form_data.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  for (final type in [SurveyQuestionType.image, SurveyQuestionType.audio]) {
    test('${type.name} screener criteria can be JSON encoded', () {
      final QuestionFormData question = type == SurveyQuestionType.image
          ? ImageQuestionFormData(
              questionId: 'media-question',
              questionText: 'Media question',
              questionType: type,
            )
          : AudioQuestionFormData(
              questionId: 'media-question',
              questionText: 'Media question',
              questionType: type,
              maxRecordingDurationSeconds: 60,
            );
      question.responseOptionsValidity = {
        for (final option in question.responseOptions) option: false,
      };
      final data = QuestionnaireFormData(questionsData: [question]);

      expect(
        () => jsonEncode(
          data
              .toEligibilityCriteria()
              .map((criterion) => criterion.toJson())
              .toList(),
        ),
        returnsNormally,
      );
      expect(data.toEligibilityCriteria(), isEmpty);
      final encoded = jsonEncode(data.toQuestionnaire().toJson());
      final restored = QuestionnaireFormData.fromDomainModel(
        StudyUQuestionnaire.fromJson(jsonDecode(encoded) as List<dynamic>),
        data.toEligibilityCriteria(),
      );
      expect(restored.questionsData!.single.questionType, type);
      expect(restored.toEligibilityCriteria(), isEmpty);
    });
  }

  test('Date questions keep their settings without eligibility rules', () {
    final date = DateQuestionFormData(
      questionId: 'date-question',
      questionText: 'Date question',
      questionType: SurveyQuestionType.date,
      minDate: DateTime.utc(2026),
      maxDate: DateTime.utc(2027),
    );
    final data = QuestionnaireFormData(questionsData: [date]);
    expect(data.toEligibilityCriteria(), isEmpty);
    expect(() => jsonEncode(data.toQuestionnaire().toJson()), returnsNormally);
    final restored = QuestionFormData.fromDomainModel(date.toQuestion(), []);
    expect((restored as DateQuestionFormData).minDate, date.minDate);
    expect(restored.maxDate, date.maxDate);
  });
}
