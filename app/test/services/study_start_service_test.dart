import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/screens/app_onboarding/terms.dart';
import 'package:studyu_app/services/study_start_service.dart';
import 'package:studyu_core/core.dart';
import 'package:supabase/supabase.dart';

class _TestSubject(Study study, String userId) extends StudySubject {
  this : super.fromStudy(study, userId, [], null);

  bool reject = false;

  int attempts = 0;

  @override
  Future<StudySubject> save({bool onlyUpdate = false}) {
    attempts++;
    if (reject) return Future.error(StateError('Save failed'));
    return Future.value(this);
  }
}

void main() {
  setUpAll(() {
    setEnv(
      'https://example.supabase.co',
      'test-anon-key',
      supabaseClient: SupabaseClient('https://example.supabase.co', 'test'),
    );
  });

  testWidgets('double tap on terms signs up and saves one subject', (
    tester,
  ) async {
    final signup = Completer<void>();
    final continuation = Completer<void>();
    final study = Study.withId('owner');
    final state = AppState()..selectedStudy = study;
    var signups = 0;
    String? userId;
    final subjects = <_TestSubject>[];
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
              final subject = _TestSubject(study, userId!);
              subjects.add(subject);
              state.activeSubject = subject;
              await continuation.future;
              if (!context.mounted) return;
              await StudyStartService.startStudy(
                context,
                subject,
                currentUserId: () => userId,
                fetchSubject: (id) async {
                  savedIds.add(id);
                  // A failed refresh falls back to the saved row.
                  return null;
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
    expect(subjects.single.attempts, 1);
    expect(subjects.single.startedAt, isNotNull);
    expect(state.activeSubject, same(subjects.single));
  });

  testWidgets('no auth session fails without saving', (tester) async {
    final subject = _TestSubject(Study.withId('owner'), 'original');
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
    expect(subject.attempts, 0);
    expect(subject.userId, 'original');
  });

  testWidgets('a never-saved draft is re-stamped to the current session', (
    tester,
  ) async {
    final subject = _TestSubject(Study.withId('owner'), 'original');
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
        fetchSubject: (_) async => null,
        initState: (_, _) {},
      ),
    );
    await tester.pump();
    expect(subject.userId, 'different');
    expect(subject.attempts, 1);
    expect(subject.startedAt, isNotNull);
  });

  testWidgets('a failed save lets the participant retry consent', (
    tester,
  ) async {
    final study = Study.withId('owner')..consent = [ConsentItem('consent')];
    final subject = _TestSubject(study, 'user')..reject = true;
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
    expect(subject.attempts, 2);
    expect(subject.startedAt, isNull);
  });
}
