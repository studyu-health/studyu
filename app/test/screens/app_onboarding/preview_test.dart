import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/app_router.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/screens/app_onboarding/loading_screen.dart';
import 'package:studyu_app/screens/app_onboarding/preview.dart';
import 'package:studyu_app/screens/study/tasks/task_screen.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase/supabase.dart';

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

  testWidgets('preview startup clears participant state before loading', (
    tester,
  ) async {
    const url = 'http://127.0.0.1:1';
    setEnv(url, 'test-key', supabaseClient: _UnusedSupabaseClient());
    final study = Study('previous-study', 'owner');
    final state = AppState()
      ..selectedStudy = study
      ..activeSubject = StudySubject.fromStudy(study, 'participant', [], null)
      ..pendingDeepLinkStudyId = study.id;
    final language = _PreviewLanguage();
    addTearDown(state.dispose);
    addTearDown(language.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: state),
          ChangeNotifierProvider<AppLanguage>.value(value: language),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LoadingScreen(queryParameters: {'studyid': 'preview-study'}),
        ),
      ),
    );
    await tester.pump();

    expect(state.isIsolatedPreview, isTrue);
    expect(state.activeSubject, isNull);
    expect(state.selectedStudy, isNull);
    expect(state.hasPendingDeepLink, isFalse);
    expect(language.accountSyncs, 0);
  });

  test('an intervention preview starts with the selected intervention', () {
    final study = Study('study', 'owner')
      ..interventions = [
        Intervention('A', 'First'),
        Intervention('B', 'Second'),
      ];
    final preview = Preview({'route': 'intervention', 'extra': 'B'});

    final subject = preview.createSubject(study, started: true);

    expect(subject.userId, AppState.previewAccountId);
    expect(subject.interventionOrder.first, 'B');
    expect(subject.interventionOrder, isNot(contains(Study.baselineID)));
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

class _PreviewLanguage() extends AppLanguage {
  this : super(AppLocalizations.supportedLocales);

  int accountSyncs = 0;

  @override
  Future<void> fetchLocale() async {}

  @override
  Future<void> synchronizeWithServer() async {
    accountSyncs++;
  }
}

class _UnusedSupabaseClient() implements SupabaseClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
