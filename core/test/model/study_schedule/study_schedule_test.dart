import 'package:studyu_core/core.dart';
import 'package:test/test.dart';

void main() {
  test('older schedules stay visible and blinding survives serialization', () {
    final schedule = StudySchedule();
    expect(schedule.blindInterventions, isFalse);
    final legacy = schedule.toJson()..remove('blindInterventions');
    expect(StudySchedule.fromJson(legacy).blindInterventions, isFalse);
    schedule.blindInterventions = true;
    expect(
      StudySchedule.fromJson(schedule.toJson()).blindInterventions,
      isTrue,
    );
  });

  group('generateWith()', () {
    StudySchedule schedule = StudySchedule();
    setUp(() => schedule = StudySchedule());

    void includeCommonRequirements() {
      test('creates a complete schedule', () {
        schedule
          ..numberOfCycles = 2
          ..phaseDuration = 7
          ..includeBaseline = false;

        final result = schedule.generateWith(0);

        expect(
          result.sublist(0).take(2).toSet().length,
          2,
          reason: 'A cycle was not complete',
        );
        expect(
          result.sublist(2).take(2).toSet().length,
          2,
          reason: 'A cycle was not complete',
        );
      });

      test('respects the first intervention', () {
        schedule
          ..numberOfCycles = 2
          ..phaseDuration = 7
          ..includeBaseline = false;

        expect(
          schedule.generateWith(0).first,
          0,
          reason: 'Did not respect first intervention',
        );
        expect(
          schedule.generateWith(1).first,
          1,
          reason: 'Did not respect first intervention',
        );
      });
    }

    group('Alternating Phase Sequence', () {
      setUp(() => schedule.sequence = PhaseSequence.alternating);
      includeCommonRequirements();

      test('creates an alternating schedule', () {
        schedule
          ..numberOfCycles = 3
          ..phaseDuration = 7
          ..includeBaseline = false;

        void checkAlternating(int first) {
          final result = schedule.generateWith(first);
          for (var i = 0; i < result.length - 1; i++) {
            expect(
              result[i],
              isNot(equals(result[i + 1])),
              reason: 'Phase $i and ${i + 1} have the same intervention',
            );
          }
        }

        checkAlternating(0);
        checkAlternating(1);
      });
    });

    group('Counterbalanced Phase Sequence', () {
      setUp(() => schedule.sequence = PhaseSequence.counterBalanced);
      includeCommonRequirements();

      test('creates a counterbalanced schedule', () {
        schedule
          ..numberOfCycles = 8
          ..phaseDuration = 7
          ..includeBaseline = false;

        void checkCounterBalance(int first) {
          final result = schedule.generateWith(first);

          for (var i = 0; i < 8; i += 2) {
            expect(
              result.sublist(i * 2).take(2),
              result.sublist(i * 2 + 2).take(2).toList().reversed,
              reason: 'Cycles $i and ${i + 1} are not mirrored',
            );
          }
          for (var i = 0; i < 6; i += 2) {
            expect(
              result.sublist(i * 2).take(2),
              isNot(equals(result.sublist(i * 2 + 4).take(2))),
              reason: 'Cycles $i and ${i + 2} were repeated',
            );
          }
        }

        checkCounterBalance(0);
        checkCounterBalance(1);
      });
    });

    group('Randomized Phase Sequence', () {
      setUp(() => schedule.sequence = PhaseSequence.randomized);
      includeCommonRequirements();

      test('returns the same order each time for one seed', () {
        schedule.numberOfCycles = 20;
        final first = schedule.generateWith(0, randomSeed: 'subject');

        for (var i = 0; i < 20; i++) {
          expect(schedule.generateWith(0, randomSeed: 'subject'), first);
        }
      });

      test('keeps the released order for a known participant', () {
        schedule.numberOfCycles = 8;

        // A failure here means that active participants get a new order.
        expect(
          schedule.generateWith(
            0,
            randomSeed: '7f0c4f5e-2f0b-4d57-9a53-0f6f3a1f7c11',
          ),
          [0, 1, 0, 1, 1, 0, 1, 0, 1, 0, 0, 1, 1, 0, 1, 0],
        );
      });

      test('keeps the earlier cycles when cycles are added', () {
        schedule.numberOfCycles = 4;
        final short = schedule.generateWith(0, randomSeed: 'subject');
        schedule.numberOfCycles = 8;
        final long = schedule.generateWith(0, randomSeed: 'subject');

        expect(long.take(short.length), short);
      });

      test('does not reuse an old order after a change', () {
        List<int> fresh(int cycles, String seed) =>
            (StudySchedule()
                  ..sequence = PhaseSequence.randomized
                  ..numberOfCycles = cycles)
                .generateWith(0, randomSeed: seed);
        final orderA = fresh(12, 'subject-a');
        final orderB = fresh(12, 'subject-b');
        expect(orderA, isNot(orderB));

        schedule.numberOfCycles = 12;
        expect(schedule.generateWith(0, randomSeed: 'subject-a'), orderA);
        expect(schedule.generateWith(0, randomSeed: 'subject-b'), orderB);
        expect(schedule.generateWith(0, randomSeed: 'subject-a'), orderA);
        expect(
          schedule.generateWith(1, randomSeed: 'subject-a'),
          orderA.map((i) => 1 - i),
        );

        schedule.numberOfCycles = 3;
        expect(
          schedule.generateWith(0, randomSeed: 'subject-a'),
          orderA.take(6),
        );
        schedule.sequence = PhaseSequence.alternating;
        expect(schedule.generateWith(0, randomSeed: 'subject-a'), [
          0, 1, 0, 1, 0, 1, //
        ]);
      });

      test('uses both orders in about half of the later cycles', () {
        schedule.numberOfCycles = 5;
        final reversedPerCycle = List.filled(5, 0);
        for (var seed = 0; seed < 1000; seed++) {
          final order = schedule.generateWith(0, randomSeed: 'subject-$seed');
          for (var cycle = 0; cycle < 5; cycle++) {
            reversedPerCycle[cycle] += order[cycle * 2];
          }
        }

        expect(reversedPerCycle.first, 0);
        expect(
          reversedPerCycle.skip(1),
          everyElement(inInclusiveRange(430, 570)),
        );
      });
    });
  });
}
