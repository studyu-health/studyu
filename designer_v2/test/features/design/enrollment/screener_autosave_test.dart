@TestOn('browser')
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/design/enrollment/enrollment_form_controller.dart';
import 'package:studyu_designer_v2/features/design/enrollment/enrollment_form_data.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/types/choice_question_form_view.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/questionnaire_form_data.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  test(
    'renaming a screener choice preserves its eligibility and IDs',
    () async {
      final study = _study();
      final saved = <QuestionnaireFormData>[];
      final enrollment = _enrollment(study, saved);
      addTearDown(enrollment.dispose);
      final question = enrollment.questionModels.single;
      expect(question.responseOptionsLogicControls.value, [true, false]);

      final secondChoice =
          question.choiceResponseOptionsArray.controls[1]
              as FormControl<Choice>;
      secondChoice.value = ChoiceValueAccessor(secondChoice)
          .viewToModelValue('New label');
      await enrollment.flushScreenerDraft();
      saved.single.applyScreenerTo(study);

      final persisted = study.questionnaire.questions.single as ChoiceQuestion;
      expect(persisted.choices[1].id, 'no');
      expect(persisted.choices[1].text, 'New label');
      expect(study.eligibilityCriteria.single.id, 'criterion');
      expect(study.eligibilityCriteria.single.reason, 'Existing reason');
      expect(
        (study.eligibilityCriteria.single.condition as ChoiceExpression)
            .choices,
        {'yes'},
      );
    },
  );

  test(
    'screener eligibility saves without changing consent or participation',
    () async {
      final study = _study();
      final participation = study.participation;
      final consent = study.consent;
      final saved = <QuestionnaireFormData>[];
      final enrollment = _enrollment(study, saved);
      addTearDown(enrollment.dispose);
      final question = enrollment.questionModels.single;
      question.responseOptionsLogicControls.controls[1].value = true;
      await enrollment.flushScreenerDraft();
      saved.single.applyScreenerTo(study);

      expect(study.participation, participation);
      expect(study.consent, same(consent));
      expect(
        (study.eligibilityCriteria.single.condition as ChoiceExpression)
            .choices,
        {'yes', 'no'},
      );
      expect(study.eligibilityCriteria.single.id, 'criterion');
      expect(enrollment.isScreenerDraftDirty, isFalse);
      expect(enrollment.isEnrollmentMetadataDirty, isFalse);
    },
  );

  test(
    'remote enrollment metadata does not replace a pending screener',
    () async {
      final study = _study();
      final saved = <QuestionnaireFormData>[];
      final enrollment = _enrollment(study, saved);
      addTearDown(enrollment.dispose);
      final question = enrollment.questionModels.single;
      question.questionTextControl.value = 'Pending edit';

      study.participation = Participation.open;
      enrollment.applyRemoteEnrollmentMetadata(
        EnrollmentFormData.fromStudy(study),
      );
      expect(enrollment.enrollmentTypeControl.value, Participation.open);
      expect(enrollment.questionModels.single, same(question));
      expect(enrollment.isScreenerDraftDirty, isTrue);
      expect(enrollment.isEnrollmentMetadataDirty, isFalse);

      await enrollment.flushScreenerDraft();
      expect(saved.single.questionsData!.single.questionText, 'Pending edit');
    },
  );
}

EnrollmentFormViewModel _enrollment(
  Study study,
  List<QuestionnaireFormData> saved,
) {
  final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (_, _) => const SizedBox.shrink())],
  );
  addTearDown(router.dispose);
  return EnrollmentFormViewModel(
    study: study,
    router: router,
    formData: EnrollmentFormData.fromStudy(study),
    autosave: false,
    saveScreenerDraft: ({required data}) async => saved.add(data),
  );
}

Study _study() {
  final question = ChoiceQuestion()
    ..id = 'screen'
    ..prompt = 'Are you eligible?'
    ..choices = [
      Choice.withText(id: 'yes', text: 'Yes'),
      Choice.withText(id: 'no', text: 'No'),
    ];
  return Study.withId('owner')
    ..questionnaire.questions = [question]
    ..eligibilityCriteria = [
      EligibilityCriterion('criterion')
        ..reason = 'Existing reason'
        ..condition = (ChoiceExpression()
          ..target = question.id
          ..choices = {'yes'}),
    ];
}
