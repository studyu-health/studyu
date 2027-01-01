import 'package:json_annotation/json_annotation.dart';
import 'package:studyu_core/core.dart';
import 'package:uuid/uuid.dart';

part 'study_schedule.g.dart';

@JsonSerializable()
class StudySchedule({
  var String sequenceCustom = 'ABAB',
  var bool blindInterventions = false,
}) {
  static const int numberOfInterventions = 2;

  int numberOfCycles = 2;
  int phaseDuration = 7;
  bool includeBaseline = true;
  PhaseSequence sequence = PhaseSequence.alternating;

  // The result for each cycle depends only on the seed and the cycle number.
  // Thus these values stay correct when other schedule settings change.
  String? _reversedCyclesSeed;
  final Map<int, bool> _reversedCycles = {};

  factory fromJson(Map<String, dynamic> json) => _$StudyScheduleFromJson(json);
  Map<String, dynamic> toJson() => _$StudyScheduleToJson(this);

  int getNumberOfPhases() =>
      numberOfCycles *
          (sequence == PhaseSequence.customized
              ? sequenceCustom.length
              : StudySchedule.numberOfInterventions) +
      (includeBaseline ? 1 : 0);

  int get numberOfPhases => getNumberOfPhases();

  int get length => getNumberOfPhases() * phaseDuration;

  int get baselineLength => includeBaseline ? phaseDuration : 0;

  /// Returns the order of the interventions, without the baseline.
  ///
  /// [randomSeed] selects the order for [PhaseSequence.randomized]. The same
  /// seed always gives the same order.
  List<int> generateWith(int firstIntervention, {String randomSeed = ''}) {
    final cycles = Iterable<int>.generate(numberOfCycles);
    final phases = cycles
        .expand((cycle) => _generateCycle(firstIntervention, cycle, randomSeed))
        .toList();
    return phases;
  }

  /// Returns the intervention for each phase, with the baseline first.
  ///
  /// Pass the ID of the [StudySubject] as [randomSeed], so that all clients
  /// calculate the same order for a participant.
  List<String> generateInterventionIdsInOrder(
    List<String> interventionsIds, {
    required String randomSeed,
  }) {
    return [
      if (includeBaseline) Study.baselineID,
      ...generateWith(
        0,
        randomSeed: randomSeed,
      ).map<String>((int index) => interventionsIds[index]),
    ];
  }

  int _nextIntervention(int index) => (index + 1) % numberOfInterventions;

  List<int> _generateCycle(int first, int cycle, String randomSeed) {
    switch (sequence) {
      case PhaseSequence.alternating:
        return _generateAlternatingCycle(first, cycle);
      case PhaseSequence.counterBalanced:
        return _generateCounterBalancedCycle(first, cycle);
      case PhaseSequence.randomized:
        return _generateRandomizedCycle(first, cycle, randomSeed);
      case PhaseSequence.customized:
        return _generateCustomizedCycle(cycle);
    }
  }

  List<int> _generateAlternatingCycle(int first, int cycle) => [
    first,
    _nextIntervention(first),
  ];

  List<int> _generateCounterBalancedCycle(int first, int cycle) {
    final shift = ((cycle + 1) ~/ 2) % 2;
    final baseSequence = [first, _nextIntervention(first)];

    return shift == 0 ? baseSequence : baseSequence.reversed.toList();
  }

  List<int> _generateRandomizedCycle(int first, int cycle, String randomSeed) {
    final phase = [first, _nextIntervention(first)];
    if (cycle == 0) return phase;
    return _isCycleReversed(cycle, randomSeed)
        ? phase.reversed.toList()
        : phase;
  }

  bool _isCycleReversed(int cycle, String randomSeed) {
    if (_reversedCyclesSeed != randomSeed) {
      _reversedCyclesSeed = randomSeed;
      _reversedCycles.clear();
    }
    return _reversedCycles[cycle] ??= _calculateCycleReversed(
      cycle,
      randomSeed,
    );
  }

  bool _calculateCycleReversed(int cycle, String randomSeed) {
    // Do not use Random(seed): its values can change between Dart versions.
    // Do not change this calculation: it sets the order for active participants.
    final hash = const Uuid().v5(Namespace.oid.value, '$randomSeed:$cycle');
    return int.parse(hash[0], radix: 16).isOdd;
  }

  List<int> _generateCustomizedCycle(int cycle) {
    final String seqNum = sequenceCustom
        .replaceAll(RegExp('A', caseSensitive: false), '0')
        .replaceAll(RegExp('B', caseSensitive: false), '1');
    return seqNum.split('').map(int.parse).toList();
  }

  String get nameOfSequence {
    switch (sequence) {
      case PhaseSequence.alternating:
        return 'ABAB';
      case PhaseSequence.counterBalanced:
        return 'ABBA';
      case PhaseSequence.randomized:
        return 'Random';
      case PhaseSequence.customized:
        return 'Custom';
    }
  }

  @override
  String toString() {
    return 'StudySchedule{numberOfCycles: $numberOfCycles, phaseDuration: $phaseDuration, includeBaseline: $includeBaseline, sequence: $sequence}';
  }
}

enum PhaseSequence() {
  alternating,
  counterBalanced,
  randomized,
  customized;

  String toJson() => name;

  static PhaseSequence fromJson(String json) => values.byName(json);
}
