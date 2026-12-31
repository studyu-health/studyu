import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studyu_app/app_router.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/screens/study/onboarding/consent.dart';
import 'package:studyu_app/screens/study/onboarding/journey_overview.dart';
import 'package:studyu_app/util/dashboard_showcase.dart';
import 'package:studyu_app/widgets/loading_overlay.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase/supabase.dart';

String _session() {
  String encode(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final expiresAt =
      DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch ~/
      1000;
  return jsonEncode({
    'access_token':
        '${encode({'alg': 'HS256', 'typ': 'JWT'})}.'
        '${encode({'sub': 'user', 'exp': expiresAt})}.signature',
    'token_type': 'bearer',
    'expires_in': 86400,
    'expires_at': expiresAt,
    'refresh_token': 'refresh',
    'user': {
      'id': 'user',
      'aud': 'authenticated',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{},
      'created_at': '2026-01-01T00:00:00Z',
    },
  });
}

class _AppStateWithoutNotifications() extends AppState {
  @override
  void init(BuildContext context) {}
}

const startPath = '/previous/start';

void main() {
  late Completer<void> saveResponse;
  var saves = 0;
  var saveStatus = 201;

  setUpAll(() async {
    const url = 'https://example.supabase.co';
    final supabase = SupabaseClient(
      url,
      'test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        if (request.method == 'POST' &&
            request.url.path.endsWith('/study_subject')) {
          saves++;
          await saveResponse.future;
          return http.Response(
            saveStatus == 201 ? '[${request.body}]' : '{"message":"failed"}',
            saveStatus,
            request: request,
          );
        }
        return http.Response('{}', 404, request: request);
      }),
    );
    await supabase.auth.recoverSession(_session());
    setEnv(url, 'test', supabaseClient: supabase);
  });

  Future<({GoRouter router, StudySubject subject, List<String> pending})>
  pumpScreen(WidgetTester tester, {required bool hasConsent}) async {
    const storageChannel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    final stored = <String, String>{};
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(storageChannel, (call) async {
      final arguments = call.arguments as Map;
      final key = arguments['key'] as String?;
      switch (call.method) {
        case 'write':
          stored[key!] = arguments['value'] as String;
        case 'read':
          return stored[key];
        case 'containsKey':
          return stored.containsKey(key);
        case 'delete':
          stored.remove(key);
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(storageChannel, null));
    SharedPreferences.setMockInitialValues({});
    saveResponse = Completer<void>();
    saves = 0;
    saveStatus = 201;
    final pending = <String>[];
    RecoveryPhraseStorage.debugConfigureForTesting(
      markPending: (id) async => pending.add(id),
    );
    addTearDown(RecoveryPhraseStorage.debugResetForTesting);

    final study = Study('study', 'user')
      ..interventions = [
        Intervention('a', 'Intervention A'),
        Intervention('b', 'Intervention B'),
      ]
      ..consent = [if (hasConsent) ConsentItem('item')..title = 'Item'];
    final subject = StudySubject.fromStudy(study, 'user', ['a', 'b'], null);
    final state = _AppStateWithoutNotifications()
      ..activeSubject = subject
      ..onboardingPhase = hasConsent
          ? StudyOnboardingPhase.consent
          : StudyOnboardingPhase.journey;
    final screen = hasConsent
        ? const ConsentScreen()
        : const JourneyOverviewScreen();
    final router = GoRouter(
      initialLocation: '/previous/start',
      routes: [
        GoRoute(
          path: '/previous',
          builder: (_, _) => const Scaffold(body: Text('previous')),
          routes: [GoRoute(path: 'start', builder: (_, _) => screen)],
        ),
        for (final name in [
          RouteNames.dashboard,
          RouteNames.recoveryPhrase,
          RouteNames.welcome,
        ])
          GoRoute(
            path: '/$name',
            name: name,
            builder: (_, _) => Scaffold(body: Text(name)),
          ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp.router(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          locale: const Locale('en'),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (hasConsent) {
      await tester.tap(find.text('Item'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
    }
    return (router: router, subject: subject, pending: pending);
  }

  Future<void> settleRequests(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  for (final hasConsent in [true, false]) {
    final screen = hasConsent ? 'consent' : 'journey';
    final next = find.text(hasConsent ? 'Accept' : 'Next');

    testWidgets('double tap on $screen starts once and opens the phrase', (
      tester,
    ) async {
      final (:router, :subject, :pending) = await pumpScreen(
        tester,
        hasConsent: hasConsent,
      );

      // Both taps land before the loading overlay is painted.
      await tester.tap(next);
      await tester.tap(next);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(router.routerDelegate.currentConfiguration.uri.path, startPath);

      saveResponse.complete();
      await settleRequests(tester);
      expect(saves, 1);
      expect(find.text(RouteNames.recoveryPhrase), findsOneWidget);
      expect(pending, [subject.id]);
      expect(await tester.runAsync(getActiveSubjectId), subject.id);
    });

    for (final leave in ['button', 'system back']) {
      testWidgets('$leave cannot leave $screen while the study starts', (
        tester,
      ) async {
        final (:router, :subject, :pending) = await pumpScreen(
          tester,
          hasConsent: hasConsent,
        );
        final back = tester.getCenter(
          find.text(hasConsent ? 'Decline' : 'Back'),
        );

        await tester.tap(next);
        if (leave == 'button') {
          // The tap lands before the loading overlay is painted.
          await tester.tapAt(back);
        } else {
          await tester.pump();
          await tester.binding.handlePopRoute();
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(router.routerDelegate.currentConfiguration.uri.path, startPath);

        saveResponse.complete();
        await settleRequests(tester);
        expect(saves, 1);
        expect(find.text(RouteNames.recoveryPhrase), findsOneWidget);
        expect(pending, [subject.id]);
        expect(await tester.runAsync(getActiveSubjectId), subject.id);
      });
    }

    testWidgets('$screen can start again after a failed save', (tester) async {
      final (:router, :subject, :pending) = await pumpScreen(
        tester,
        hasConsent: hasConsent,
      );
      saveResponse.complete();

      saveStatus = 500;
      await tester.tap(next);
      await settleRequests(tester);
      expect(find.text('An error occurred!'), findsOneWidget);
      expect(find.byType(LoadingOverlay), findsNothing);
      expect(router.routerDelegate.currentConfiguration.uri.path, startPath);
      expect(pending, isEmpty);

      saveStatus = 201;
      final failedSaves = saves;
      await tester.tap(next);
      await settleRequests(tester);
      expect(saves, failedSaves + 1);
      expect(find.text(RouteNames.recoveryPhrase), findsOneWidget);
      expect(pending, [subject.id]);
    });
  }
}
