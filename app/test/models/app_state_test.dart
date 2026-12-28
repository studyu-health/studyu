import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_core/core.dart';

void main() {
  StudySubject subject(StudyStatus status) => StudySubject.fromStudy(
    Study('study', 'owner')..status = status,
    'user',
    [],
    null,
  );

  test('tracked preview keeps the live subject', () {
    final live = subject(StudyStatus.draft);
    final state = AppState()..activeSubject = live;
    state.updatePreviewMode(true);
    expect(state.activeSubject, same(live));
    expect(state.trackParticipantProgress, isTrue);
    state.updatePreviewMode(false);
    expect(state.activeSubject, same(live));
  });

  test('clearing the account during preview discards the live subject', () {
    final state = AppState()
      ..activeSubject = subject(StudyStatus.running)
      ..updatePreviewMode(true)
      ..clearAccountState()
      ..updatePreviewMode(false);
    expect(state.activeSubject, isNull);
    expect(state.selectedStudy, isNull);
    state.updatePreviewMode(true);
    expect(state.activeSubject, isNull);
  });

  test('ending preview does not overwrite a replacement subject', () {
    final live = subject(StudyStatus.running);
    final replacement = StudySubject.fromJson(live.toFullJson());
    final state = AppState()
      ..activeSubject = live
      ..updatePreviewMode(true)
      ..activeSubject = replacement
      ..updatePreviewMode(false);
    expect(state.activeSubject, same(replacement));
    expect(state.selectedStudy, same(replacement.study));
  });

  test('participant recovery UI is disabled in preview mode', () {
    final state = AppState();

    expect(state.showParticipantRecovery, isTrue);
    state.isPreview = true;
    expect(state.showParticipantRecovery, isFalse);
  });

  test('preview study can update before a subject is created', () {
    final state = AppState();
    final study = Study('study', 'user');

    expect(() => state.updateStudy(study), returnsNormally);
    expect(state.selectedStudy, same(study));
  });
}
