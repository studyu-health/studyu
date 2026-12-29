import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study_monitoring.dart';

void main() {
  test('monitoring uses the random sequence that the participant sees', () {
    Intervention intervention(String id) =>
        Intervention(id, id)..tasks = [CheckmarkTask()..id = 'task-$id'];

    final study = Study('study', 'owner')
      ..interventions = [intervention('a'), intervention('b')]
      ..observations = []
      ..schedule = (StudySchedule()
        ..numberOfCycles = 10
        ..phaseDuration = 1
        ..includeBaseline = false
        ..sequence = PhaseSequence.randomized);
    final subject = StudySubject.fromStudy(study, 'user', ['a', 'b'], null)
      ..startedAt = DateTime.now().toUtc().subtract(const Duration(days: 30));
    study
      ..participants = [subject]
      ..participantsProgress = [];

    final item = study.monitorData.single;

    expect(item.missedTasksPerDay, [
      for (final id in subject.interventionOrder) {'task-$id'},
    ]);
  });
}
