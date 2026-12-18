import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/app_router.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/screens/app_onboarding/preview.dart';
import 'package:studyu_app/screens/study/tasks/task_screen.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';

void main() {
  testWidgets('preview language stays in memory', (tester) async {
    const channel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    final storageWrites = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'read') return 'en';
      storageWrites.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final language = AppLanguage(AppLocalizations.supportedLocales);
    addTearDown(language.dispose);
    language.enterPreview('de');
    await tester.pump();
    expect(language.appLocal?.languageCode, 'de');

    await language.synchronizeWithServer();
    await language.changeLanguage(const Locale('ko'));
    expect(language.appLocal?.languageCode, 'ko');
    expect(storageWrites, isEmpty);
  });

  testWidgets('preview answers live only on the current simulated subject', (
    tester,
  ) async {
    final study = Study('study-id', 'owner-id')
      ..interventions = [Intervention('A', 'A'), Intervention('B', 'B')]
      ..schedule = (StudySchedule()..includeBaseline = false);
    final preview = Preview({'studyid': study.id});
    final subject = preview.createSubject(study, started: true);
    final state = AppState()
      ..isPreview = true
      ..isIsolatedPreview = true
      ..selectedStudy = study
      ..activeSubject = subject;
    late BuildContext context;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: Builder(
          builder: (childContext) {
            context = childContext;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    await handleTaskCompletion(
      context,
      taskId: 'task',
      periodId: 'period',
      result: true,
    );
    expect(subject.userId, AppState.previewAccountId);
    expect(subject.progress.single.result.result, true);

    final restarted = preview.createSubject(study, started: false);
    expect(restarted.id, isNot(subject.id));
    expect(restarted.startedAt, isNull);
    expect(restarted.progress, isEmpty);
  });

  test(
    'reloading a preview route restarts its preview with the chosen language',
    () {
      expect(
        initialRouteFromPlatformRoute(
          '/dashboard?studyid=study-id&languageCode=de',
        ),
        '/preview?studyid=study-id&languageCode=de',
      );
    },
  );
}
