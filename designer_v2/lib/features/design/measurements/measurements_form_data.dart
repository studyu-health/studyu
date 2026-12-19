import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/design/measurements/survey/survey_form_data.dart';
import 'package:studyu_designer_v2/features/design/study_form_data.dart';

class MeasurementsFormData({
  required final List<MeasurementSurveyFormData> surveyMeasurements,
  final WearableConfig? wearableConfig,
}) implements IStudyFormData {
  @override
  String get id => throw UnimplementedError(); // not needed for top-level form data

  factory fromStudy(Study study) {
    return MeasurementsFormData(
      wearableConfig: study.wearableConfig,
      surveyMeasurements: study.observations
          .map(
            (observation) => MeasurementSurveyFormData.fromDomainModel(
              observation as QuestionnaireTask,
            ),
          )
          .toList(),
    );
  }

  @override
  Study apply(Study study) {
    final List<QuestionnaireTask> surveys = surveyMeasurements
        .map((formData) => formData.toQuestionnaireTask())
        .toList();
    study.observations = surveys;
    study.wearableConfig = wearableConfig;
    return study;
  }

  @override
  MeasurementsFormData copy() {
    throw UnimplementedError(); // not needed for top-level form data
  }
}
