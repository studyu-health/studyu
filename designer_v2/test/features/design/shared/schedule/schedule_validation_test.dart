@TestOn('browser')
library;

import 'package:flutter/material.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/design/interventions/intervention_task_form_controller.dart';
import 'package:studyu_designer_v2/features/design/interventions/intervention_task_form_data.dart';
import 'package:studyu_designer_v2/features/design/measurements/survey/survey_form_controller.dart';
import 'package:studyu_designer_v2/features/design/measurements/survey/survey_form_data.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/question_form_data.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/types/question_type.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/questionnaire_form_data.dart';
import 'package:studyu_designer_v2/features/design/shared/schedule/schedule_form_controller_mixin.dart';
import 'package:studyu_designer_v2/features/design/study_form_validation.dart';
import 'package:studyu_designer_v2/features/forms/form_view_model.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/utils/time_of_day.dart';

typedef _Form = ({FormViewModel form, WithScheduleControls schedule});

_Form _survey(StudyFormValidationSet set, StudyUTimeOfDay? reminder) {
  final model = MeasurementSurveyFormViewModel(
    study: Study.withId('user'),
    validationSet: set,
    formData: MeasurementSurveyFormData(
      measurementId: 'survey',
      instanceId: 'instance',
      title: 'Survey',
      questionnaireFormData: QuestionnaireFormData(
        questionsData: [
          BoolQuestionFormData(
            questionId: 'question',
            questionText: 'Question',
            questionType: SurveyQuestionType.bool,
          ),
        ],
      ),
      isTimeLocked: false,
      hasReminder: true,
      reminderTime: reminder,
    ),
  );
  return (form: model, schedule: model);
}

_Form _task(StudyFormValidationSet set, StudyUTimeOfDay? reminder) {
  final model = InterventionTaskFormViewModel(
    validationSet: set,
    formData: InterventionTaskFormData(
      taskId: 'task',
      instanceId: 'instance',
      taskTitle: 'Task',
      isTimeLocked: false,
      hasReminder: true,
      reminderTime: reminder,
    ),
  );
  return (form: model, schedule: model);
}

void main() {
  setUpAll(
    () => AppTranslation.setForTesting(
      lookupAppLocalizations(const Locale('en')),
    ),
  );

  for (final (name, create) in [('survey', _survey), ('task', _task)]) {
    for (final set in StudyFormValidationSet.values) {
      test('$name form checks its times for ${set.name}', () async {
        final (:form, :schedule) = create(set, StudyUTimeOfDay(hour: 24));
        await pumpEventQueue();
        // Older studies can contain 24:00. It must not block saving the study.
        expect(form.isValid, isTrue);
        expect(form.isDirty, isFalse);

        schedule.reminderTimeControl.value = null;
        expect(form.isValid, isFalse);

        schedule.hasReminderControl.value = false;
        expect(form.isValid, isTrue);

        schedule.isTimeRestrictedControl.value = true;
        schedule.restrictedTimeStartControl.value = const Time(
          hour: 8,
          minute: 0,
        );
        schedule.restrictedTimeEndControl.value = const Time(
          hour: 20,
          minute: 0,
        );
        expect(form.isValid, isTrue);

        schedule.restrictedTimeEndControl.value = null;
        expect(form.isValid, isFalse);
      });
    }
  }
}
