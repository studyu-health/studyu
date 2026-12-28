import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/app_router.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/screens/app_onboarding/terms.dart';
import 'package:studyu_app/screens/study/dashboard/dashboard.dart';
import 'package:studyu_app/screens/study/dashboard/task_overview_tab/task_overview.dart';
import 'package:studyu_app/services/study_start_service.dart';
import 'package:studyu_core/core.dart';
import 'package:supabase/supabase.dart';

void main() {
  final writes = <http.Request>[];
  late http.Response Function(http.Request) respond;

  setUpAll(() {
    const url = 'https://example.supabase.co';
    setEnv(
      url,
      'test-anon-key',
      supabaseClient: SupabaseClient(
        url,
        'test',
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/app_config')) {
            return http.Response('{}', 404, request: request);
          }
          writes.add(request);
          return respond(request);
        }),
      ),
    );
  });

  setUp(() {
    writes.clear();
    respond = (request) =>
        http.Response('[${request.body}]', 201, request: request);
  });

  for (final status in [StudyStatus.running, StudyStatus.draft]) {
    testWidgets('preview starts and opens tasks for $status', (tester) async {
      const storage = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      final values = <String, String>{};
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(storage, (call) async {
        final args = call.arguments as Map;
        final key = args['key'] as String;
        switch (call.method) {
          case 'write':
            values[key] = args['value'] as String;
          case 'containsKey':
            return values.containsKey(key);
          case 'read':
            return values[key];
          case 'delete':
            values.remove(key);
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(storage, null));
      final study = Study.withId('owner')
        ..status = status
        ..interventions = [
          Intervention('a', 'Tea'),
          Intervention('b', 'Coffee'),
        ];
      final subject = StudySubject.fromStudy(study, 'user', ['a', 'b'], null);
      final state = AppState()
        ..activeSubject = subject
        ..selectedStudy = study
        ..isPreview = true;
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Placeholder()),
          GoRoute(
            path: '/dashboard',
            name: RouteNames.dashboard,
            builder: (_, _) => const DashboardScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: MaterialApp.router(
            routerConfig: router,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
          ),
        ),
      );
      Future<bool> start() => StudyStartService.startStudy(
        tester.element(find.byType(Placeholder)),
        subject,
        currentUserId: () => 'user',
        fetchSubject: (_) async => subject,
        initState: study.isRunning ? null : (_, _) {},
      );
      expect(await start(), isTrue);
      if (study.isRunning) {
        await tester.pumpAndSettle();
        router.go('/');
        await tester.pumpAndSettle();
        expect(await start(), isTrue);
      }
      expect(
        writes.map((request) => request.method),
        study.isRunning ? isEmpty : ['POST'],
      );
      if (study.isRunning) expect(values, isEmpty);
      await tester.pumpAndSettle();
      expect(find.byType(TaskOverview), findsOneWidget);
    });
  }

  testWidgets('double tap on terms signs up and saves one subject', (
    tester,
  ) async {
    final signup = Completer<void>();
    final continuation = Completer<void>();
    final study = Study.withId('owner');
    final state = AppState()..selectedStudy = study;
    var signups = 0;
    String? userId;
    final subjects = <StudySubject>[];
    final savedIds = <String>[];
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: TermsScreen(
            signIn: () async {
              final id = 'user-${++signups}';
              await signup.future;
              userId = id;
              return true;
            },
            onAccepted: (context) async {
              final subject = StudySubject.fromStudy(study, userId!, [], null);
              subjects.add(subject);
              state.activeSubject = subject;
              await continuation.future;
              if (!context.mounted) return;
              await StudyStartService.startStudy(
                context,
                subject,
                currentUserId: () => userId,
                fetchSubject: (id) {
                  savedIds.add(id);
                  // A failed refresh falls back to the saved row.
                  return Future.error(StateError('offline'));
                },
                initState: (_, _) {},
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    final next = find.byKey(const ValueKey('terms_continue'));
    await tester.tap(next);
    await tester.tap(next);
    await tester.pump();
    expect(signups, 1);
    signup.complete();
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    expect(signups, 1);
    expect(subjects, hasLength(1));
    continuation.complete();
    await tester.pump();
    expect(savedIds, [subjects.single.id]);
    expect(writes, hasLength(1));
    final today = DateTime.now();
    expect(
      subjects.single.startedAt,
      DateTime(today.year, today.month, today.day + 1).toUtc(),
    );
    expect(state.activeSubject, isNot(same(subjects.single)));
    expect(state.activeSubject, subjects.single);
  });

  testWidgets('no auth session fails without saving', (tester) async {
    final subject = StudySubject.fromStudy(
      Study.withId('owner'),
      'original',
      [],
      null,
    );
    final state = AppState()..activeSubject = subject;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const SizedBox()),
    );
    final context = tester.element(find.byType(SizedBox));
    expect(
      await StudyStartService.startStudy(
        context,
        subject,
        currentUserId: () => null,
        fetchSubject: (_) async => null,
      ),
      isFalse,
    );
    expect(writes, isEmpty);
    expect(subject.userId, 'original');
  });

  testWidgets('a never-saved draft is re-stamped to the current session', (
    tester,
  ) async {
    final subject = StudySubject.fromStudy(
      Study.withId('owner'),
      'original',
      [],
      null,
    );
    final state = AppState()..activeSubject = subject;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const SizedBox()),
    );
    final context = tester.element(find.byType(SizedBox));
    // Later steps persist to platform storage, which never completes in a
    // widget test, so only drive the start up to the save.
    unawaited(
      StudyStartService.startStudy(
        context,
        subject,
        currentUserId: () => 'different',
        fetchSubject: (_) async => subject,
        initState: (_, _) {},
      ),
    );
    await tester.pump();
    expect(subject.userId, 'different');
    expect(
      jsonDecode(writes.single.body),
      containsPair('user_id', 'different'),
    );
    expect(subject.startedAt, isNotNull);
  });

  testWidgets('a missing enrollment after save stops activation', (
    tester,
  ) async {
    final study = Study.withId('owner')..consent = [ConsentItem('consent')];
    final subject = StudySubject.fromStudy(study, 'user', [], null);
    respond = (request) => request.method == 'GET'
        ? http.Response('[]', 200, request: request)
        : http.Response('[${request.body}]', 201, request: request);
    final state = AppState()
      ..activeSubject = subject
      ..onboardingPhase = StudyOnboardingPhase.consent;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const SizedBox()),
    );
    var initialized = false;
    final result = StudyStartService.startStudy(
      tester.element(find.byType(SizedBox)),
      subject,
      currentUserId: () => 'user',
      initState: (_, _) => initialized = true,
    );
    await tester.pump();
    expect(writes.map((r) => r.method), ['POST', 'GET']);
    expect(state.activeSubject, same(subject));
    expect(initialized, isFalse);
    expect(await result, isFalse);
    expect(subject.startedAt, isNull);
    expect(state.effectiveOnboardingPhase, StudyOnboardingPhase.consent);
  });

  testWidgets('a failed save lets the participant retry consent', (
    tester,
  ) async {
    final study = Study.withId('owner')..consent = [ConsentItem('consent')];
    final subject = StudySubject.fromStudy(study, 'user', [], null);
    respond = (request) =>
        http.Response('{"message":"Save failed"}', 403, request: request);
    final state = AppState()
      ..activeSubject = subject
      ..onboardingPhase = StudyOnboardingPhase.consent;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const SizedBox()),
    );
    final context = tester.element(find.byType(SizedBox));

    Future<bool> start() => StudyStartService.startStudy(
      context,
      subject,
      currentUserId: () => 'user',
      fetchSubject: (_) async => null,
      initState: (_, _) {},
    );

    expect(await start(), isFalse);
    expect(subject.startedAt, isNull);
    expect(state.effectiveOnboardingPhase, StudyOnboardingPhase.consent);
    expect(await start(), isFalse);
    expect(writes, hasLength(2));
    expect(subject.startedAt, isNull);
  });

  testWidgets('a retry after a lost response keeps the recorded start', (
    tester,
  ) async {
    final study = Study.withId('owner');
    final draft = StudySubject.fromStudy(study, 'user', [], null);
    final state = AppState()..activeSubject = draft;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const SizedBox()),
    );
    final context = tester.element(find.byType(SizedBox));
    final recorded = StudySubject.fromJson(draft.toFullJson())
      ..startedAt = DateTime.utc(2020);
    var canRead = false;
    final reads = <String>[];
    Future<bool> start() => StudyStartService.startStudy(
      context,
      draft,
      currentUserId: () => 'user',
      fetchSubject: (id) async {
        reads.add(id);
        if (!canRead) throw StateError('Offline');
        return recorded;
      },
      initState: (_, _) {},
    );

    respond = (_) => throw http.ClientException('Lost save response');
    expect(await start(), isFalse);
    expect(draft.startedAt, isNull);

    // An ignored insert returns no row. Only the server knows the start date.
    respond = (request) => http.Response('[]', 201, request: request);
    expect(await start(), isFalse);
    expect(draft.startedAt, isNull);
    expect(state.activeSubject, same(draft));

    canRead = true;
    unawaited(start());
    await tester.pump();
    expect(writes, hasLength(3));
    for (final request in writes) {
      expect(request.method, 'POST');
      expect(request.url.queryParameters['on_conflict'], 'id');
      expect(
        request.headers['prefer'],
        contains('resolution=ignore-duplicates'),
      );
      expect(jsonDecode(request.body), containsPair('id', draft.id));
    }
    expect(reads, [draft.id, draft.id]);
    expect(state.activeSubject, same(recorded));
    expect(draft.startedAt, recorded.startedAt);
  });

  testWidgets('a retry cannot adopt the previous account’s enrollment', (
    tester,
  ) async {
    final study = Study.withId('owner');
    final draft = StudySubject.fromStudy(study, 'original', [], null);
    final recorded = StudySubject.fromJson(draft.toFullJson())
      ..startedAt = DateTime.utc(2020);
    final state = AppState()..activeSubject = draft;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const SizedBox()),
    );
    respond = (request) => http.Response('[]', 201, request: request);
    final started = await StudyStartService.startStudy(
      tester.element(find.byType(SizedBox)),
      draft,
      currentUserId: () => 'different',
      fetchSubject: (_) async => recorded,
      initState: (_, _) {},
    );
    expect(started, isFalse);
    expect(state.activeSubject, same(draft));
    expect(draft.startedAt, isNull);
  });
}
