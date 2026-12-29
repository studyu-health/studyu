import 'package:studyu_core/core.dart';
import 'package:test/test.dart';

void main() {
  test('a random sequence stays the same when it is read again', () {
    final study = Study('study', 'owner')
      ..interventions = [Intervention('a', 'A'), Intervention('b', 'B')]
      ..schedule = (StudySchedule()
        ..numberOfCycles = 10
        ..phaseDuration = 1
        ..sequence = PhaseSequence.randomized);
    final subject = StudySubject.fromStudy(study, 'user', ['a', 'b'], null)
      ..startedAt = DateTime(2026);
    final order = subject.interventionOrder;
    final reloaded = StudySubject.fromJson(subject.toFullJson());

    for (var i = 0; i < 20; i++) {
      expect(subject.interventionOrder, order);
      expect(reloaded.interventionOrder, order);
    }
    for (var day = 0; day < order.length; day++) {
      final date = DateTime(2026, 1, 1 + day);
      expect(subject.getInterventionForDate(date)!.id, order[day]);
    }
  });
}
