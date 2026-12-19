import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/question_form_controller.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/question_form_data.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/types/question_type.dart';
import 'package:studyu_designer_v2/features/design/study_form_validation.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  for (final mode in [
    StudyFormValidationSet.draft,
    StudyFormValidationSet.test,
    StudyFormValidationSet.publish,
  ]) {
    test('$mode requires a metric without legacy Fitbit credentials', () {
      final model = QuestionFormViewModel(
        validationSet: mode,
        formData: FitbitQuestionFormData(
          questionId: 'fitbit',
          questionText: 'Sync your tracker',
          questionType: SurveyQuestionType.fitbit,
          types: [],
        ),
      );
      addTearDown(model.dispose);
      expect(model.isValid, isFalse);
      model.fitbitQuestionTypesControl[FitbitQuestionType.steps]!.value = true;
      expect(model.isValid, isTrue);
      final data = model.buildFormData() as FitbitQuestionFormData;
      expect(data.types, [FitbitQuestionType.steps]);
    });
  }
}
