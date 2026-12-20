import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/services/study_start_service.dart';
import 'package:studyu_core/core.dart';

class _FailingSubject(Study study) extends StudySubject {
  this : super.fromStudy(study, 'user', [], null);

  int attempts = 0;

  @override
  Future<StudySubject> save({bool onlyUpdate = false}) {
    attempts++;
    return Future.error(StateError('Save failed'));
  }
}

void main() {
  testWidgets('a failed save lets the participant retry consent', (
    tester,
  ) async {
    final study = Study.withId('owner')..consent = [ConsentItem('consent')];
    final subject = _FailingSubject(study);
    final state = AppState()
      ..activeSubject = subject
      ..onboardingPhase = StudyOnboardingPhase.consent;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const SizedBox()),
    );
    final context = tester.element(find.byType(SizedBox));

    expect(await StudyStartService.startStudy(context, subject), isFalse);
    expect(subject.startedAt, isNull);
    expect(state.effectiveOnboardingPhase, StudyOnboardingPhase.consent);
    expect(await StudyStartService.startStudy(context, subject), isFalse);
    expect(subject.attempts, 2);
    expect(subject.startedAt, isNull);
  });
}
