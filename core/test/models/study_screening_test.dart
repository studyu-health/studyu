import 'package:studyu_core/core.dart';
import 'package:test/test.dart';

void main() {
  test('media screening questions require onboarding without criteria', () {
    final study = Study.withId('owner');
    study.questionnaire.questions = [
      ImageCapturingQuestion.withId(),
      AudioRecordingQuestion.withId(60),
    ];
    expect(study.eligibilityCriteria, isEmpty);
    expect(study.hasEligibilityCheck, isTrue);
  });

  test('an empty questionnaire does not require screening', () {
    final study = Study.withId('owner');
    expect(study.hasEligibilityCheck, isFalse);
    study.eligibilityCriteria = [EligibilityCriterion.withId()];
    expect(study.hasEligibilityCheck, isFalse);
  });
}
