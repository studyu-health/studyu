import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/theme.dart';
import 'package:studyu_app/widgets/deep_link_onboarding_widgets.dart';
import 'package:studyu_core/core.dart';
import 'package:supabase/supabase.dart';
import 'package:url_launcher/link.dart';

double _contrast(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  return (l1 > l2 ? l1 + 0.05 : l2 + 0.05) / (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
}

void main() {
  setUpAll(() {
    setEnv(
      'https://example.supabase.co',
      'test-anon-key',
      envAndroidPackageName: 'health.studyu.app',
      envIosAppStoreId: '123456789',
      supabaseClient: SupabaseClient('https://example.supabase.co', 'test'),
    );
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final size in [const Size(390, 844), const Size(1024, 1366)]) {
      testWidgets('$platform at $size shows same-device invite actions', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: DeepLinkWebLandingPage(
              inviteCode: 'study.2026',
              lookupInvite: (_) => throw StateError(
                'Mobile invitation must not wait for a study lookup.',
              ),
              navigate: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        final context = tester.element(find.byType(DeepLinkWebLandingPage));
        final l10n = AppLocalizations.of(context)!;
        if (platform == TargetPlatform.iOS) {
          expect(
            find.byKey(const ValueKey('invite-download-app')),
            findsOneWidget,
          );
          final openExistingApp = find.byKey(
            const ValueKey('invite-open-existing-app'),
          );
          expect(tester.widget(openExistingApp), isA<TextButton>());
          expect(
            tester.getSize(openExistingApp).height,
            greaterThanOrEqualTo(48),
          );
          expect(
            find.text(l10n.invite_landing_paste_after_install),
            findsOneWidget,
          );
        } else {
          expect(
            find.byKey(const ValueKey('invite-open-or-download')),
            findsOneWidget,
          );
          expect(
            find.text(l10n.invite_landing_paste_after_install),
            findsNothing,
          );
        }
        expect(find.byKey(const Key('invite-static-steps')), findsNothing);
        expect(find.byKey(const Key('invite-qr')), findsNothing);
        expect(find.text(l10n.invite_landing_scan_qr_title), findsNothing);
        expect(
          find.text(l10n.invite_landing_other_device_instruction),
          findsNothing,
        );

        await tester.tap(find.byType(ExpansionTile));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('invite-store-link')), findsOneWidget);
        expect(find.text('study.2026'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('invite-manual-copy')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('invite-qr')), findsNothing);

        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      });
    }

    for (final isInvite in [true, false]) {
      testWidgets(
        '$platform retains a direct store link for isInvite=$isInvite',
        (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          final opened = <Uri>[];
          const code = 'Studie /2026+#%2F';
          await tester.pumpWidget(
            MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: DeepLinkWebLandingPage(
                inviteCode: isInvite ? code : null,
                studyId: isInvite ? null : 'study-1',
                navigate: opened.add,
              ),
            ),
          );
          expect(find.byKey(const ValueKey('invite-store-link')), findsNothing);
          await tester.tap(find.byType(ExpansionTile));
          await tester.pumpAndSettle();
          final link = tester.widget<Link>(
            find.byKey(const ValueKey('invite-store-link')),
          );
          expect(link.target, LinkTarget.self);
          expect(link.uri!.scheme, 'https');
          if (platform == TargetPlatform.android) {
            expect(link.uri!.host, 'play.google.com');
            expect(link.uri!.queryParameters['id'], 'health.studyu.app');
            expect(
              Uri.splitQueryString(link.uri!.queryParameters['referrer']!),
              isInvite ? {'invite': code} : {'study': 'study-1'},
            );
            expect(find.text('Get it on Google Play'), findsOneWidget);
          } else {
            expect(
              link.uri.toString(),
              'https://apps.apple.com/app/id123456789',
            );
            expect(find.text('Download on the App Store'), findsOneWidget);
          }
          expect(opened, isEmpty);
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }
  }

  testWidgets(
    'iOS download copies invite and opens App Store without scheme popup',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final opened = <Uri>[];
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DeepLinkWebLandingPage(
            inviteCode: 'AbC-123',
            navigate: opened.add,
          ),
        ),
      );
      expect(opened, isEmpty);
      expect(copied, isNull);
      await tester.tap(find.byKey(const ValueKey('invite-download-app')));
      await tester.pumpAndSettle();
      expect(copied, 'https://app.studyu.health/invite/AbC-123');
      expect(
        opened.single.toString(),
        'https://apps.apple.com/app/id123456789',
      );

      copied = null;
      opened.clear();
      await tester.tap(find.byType(ExpansionTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('invite-store-link')));
      await tester.pumpAndSettle();
      expect(copied, 'https://app.studyu.health/invite/AbC-123');
      expect(
        opened.single.toString(),
        'https://apps.apple.com/app/id123456789',
      );
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'iOS already-installed button opens app without overwriting clipboard',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final opened = <Uri>[];
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DeepLinkWebLandingPage(
            inviteCode: 'AbC-123',
            navigate: opened.add,
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('invite-open-existing-app')));
      await tester.pumpAndSettle();
      expect(copied, isNull);
      expect(opened.single.toString(), 'studyu-app://invite/AbC-123');
      expect(find.byKey(const ValueKey('invite-store-link')), findsOneWidget);
      final tile = tester.widget<ExpansionTile>(find.byType(ExpansionTile));
      expect(tile.backgroundColor, Colors.blue.shade50);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('invite-store-link')),
          matching: find.byType(FilledButton),
        ),
        findsOneWidget,
      );

      // Manual copy icon copies the raw code.
      await tester.ensureVisible(
        find.byKey(const ValueKey('invite-manual-copy')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('invite-manual-copy')));
      await tester.pumpAndSettle();
      expect(copied, 'AbC-123');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'Android uses intent fallback without unnecessary clipboard write',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final opened = <Uri>[];
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DeepLinkWebLandingPage(
            inviteCode: 'AbC-123',
            navigate: opened.add,
          ),
        ),
      );
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byKey(const ValueKey('invite-manual-code')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('invite-open-or-download')));
      await tester.pumpAndSettle();
      expect(copied, isNull);
      final appLink = opened.single;
      expect(appLink.scheme, 'intent');
      expect(appLink.toString(), contains('package=health.studyu.app'));
      expect(
        appLink.toString(),
        contains(Uri.encodeComponent('referrer=invite%3DAbC-123')),
      );
      expect(find.byKey(const ValueKey('invite-store-link')), findsOneWidget);
      expect(find.text('AbC-123'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('invite-manual-copy')));
      await tester.pumpAndSettle();
      expect(copied, 'AbC-123');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets('mobile invite action stays tappable at 320px and large text', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: DeepLinkWebLandingPage(
          inviteCode: 'study.2026',
          lookupInvite: (_) => throw StateError('no lookup'),
          navigate: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cta = find.byKey(const ValueKey('invite-open-or-download'));
    expect(tester.getSize(cta).height, greaterThanOrEqualTo(48 + 24));
    expect(tester.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });

  group('iOS clipboard handoff', () {
    late Completer<void> copy;
    late List<Uri> opened;
    late List<String> writes;
    const launcherChannel = MethodChannel('plugins.flutter.io/url_launcher');

    Future<void> showLanding(WidgetTester tester, {String? code = 'code'}) =>
        tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: DeepLinkWebLandingPage(
              inviteCode: code,
              studyId: code == null ? 'public-study' : null,
              navigate: opened.add,
            ),
          ),
        );

    void initializeHandoff() {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      // Create the future and handlers inside the widget test's FakeAsync zone.
      copy = Completer<void>();
      opened = [];
      writes = [];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          writes.add((call.arguments as Map)['text'] as String);
          await copy.future;
        }
        return null;
      });
      messenger.setMockMethodCallHandler(launcherChannel, (call) async {
        if (call.method == 'launch') {
          opened.add(Uri.parse((call.arguments as Map)['url'] as String));
          return true;
        }
        return false;
      });
    }

    tearDown(() {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      messenger.setMockMethodCallHandler(launcherChannel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    for (final action in ['invite-download-app', 'invite-store-link']) {
      for (final fails in [false, true]) {
        testWidgets('$action awaits clipboard, fails=$fails', (tester) async {
          initializeHandoff();
          const code = 'Studie /2026+#%2F';
          await showLanding(tester, code: code);
          await tester.tap(find.byType(ExpansionTile));
          await tester.pumpAndSettle();
          final button = find.byKey(ValueKey(action));
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          await tester.tap(button);
          await tester.pump();
          expect(writes, [
            'https://app.studyu.health/invite/Studie%20%2F2026%2B%23%252F',
          ]);
          expect(opened, isEmpty);
          // A fast store response cannot help until the write completes.
          await tester.pump(const Duration(milliseconds: 25));
          expect(opened, isEmpty);
          expect(
            tester
                .widget<FilledButton>(
                  find.byKey(const ValueKey('invite-download-app')),
                )
                .onPressed,
            isNull,
          );
          if (fails) {
            copy.completeError(PlatformException(code: 'denied'));
          } else {
            copy.complete();
          }
          await tester.pumpAndSettle();
          if (fails) {
            expect(opened, isEmpty);
            expect(find.textContaining('Could not copy'), findsOneWidget);
            expect(find.text(code), findsOneWidget);
            // A second tap can open the store with manual code entry.
            final store = find.byKey(const ValueKey('invite-store-link'));
            await tester.ensureVisible(store);
            await tester.pumpAndSettle();
            await tester.tap(store);
            await tester.pumpAndSettle();
            expect(writes, hasLength(1));
          }
          expect(
            opened.single.toString(),
            'https://apps.apple.com/app/id123456789',
          );
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        });
      }
    }

    testWidgets('repeated taps do not start a second clipboard write', (
      tester,
    ) async {
      initializeHandoff();
      await showLanding(tester);
      final button = find.byKey(const ValueKey('invite-download-app'));
      final onPressed = tester.widget<FilledButton>(button).onPressed!;
      await tester.tap(button);
      // Exercise a second callback before a disabled button rebuilds.
      onPressed();
      await tester.pump();
      expect(writes, hasLength(1));
      expect(opened, isEmpty);
      copy.complete();
      await tester.pumpAndSettle();
      expect(opened, hasLength(1));
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });

    for (final fails in [false, true]) {
      testWidgets('disposal cancels navigation, fails=$fails', (tester) async {
        initializeHandoff();
        await showLanding(tester);
        await tester.tap(find.byKey(const ValueKey('invite-download-app')));
        await tester.pump();
        await tester.pumpWidget(const SizedBox());
        if (fails) {
          copy.completeError(PlatformException(code: 'denied'));
        } else {
          copy.complete();
        }
        await tester.pumpAndSettle();
        expect(opened, isEmpty);
        expect(tester.takeException(), isNull);
        debugDefaultTargetPlatformOverride = null;
      });

      testWidgets('changed invite cancels stale handoff, fails=$fails', (
        tester,
      ) async {
        initializeHandoff();
        await showLanding(tester, code: 'old-code');
        await tester.tap(find.byKey(const ValueKey('invite-download-app')));
        await tester.pump();
        await showLanding(tester, code: 'new-code');
        if (fails) {
          copy.completeError(PlatformException(code: 'denied'));
        } else {
          copy.complete();
        }
        await tester.pumpAndSettle();
        expect(opened, isEmpty);
        expect(find.textContaining('Could not copy'), findsNothing);
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const ValueKey('invite-download-app')),
              )
              .onPressed,
          isNotNull,
        );
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      });
    }

    testWidgets('public study download does not access the clipboard', (
      tester,
    ) async {
      initializeHandoff();
      await showLanding(tester, code: null);
      await tester.tap(find.byKey(const ValueKey('invite-download-app')));
      await tester.pumpAndSettle();
      expect(writes, isEmpty);
      expect(opened.single.host, 'apps.apple.com');
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
  });

  testWidgets('invite landing restores percent-encoded URL in address bar', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      String? replacedUrl;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DeepLinkWebLandingPage(
            inviteCode: 'studie /2026+#%2f',
            lookupInvite: (_) async => (null, null),
            replaceBrowserUrl: (url) => replacedUrl = url,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(replacedUrl, '/invite/studie%20%2F2026%2B%23%252f');
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  group('buildAppLaunchLink', () {
    test('uses public study universal link for public study links', () {
      expect(
        buildAppLaunchLink(studyId: 'test-study-id'),
        'https://app.studyu.health/study/test-study-id',
      );
    });
  });

  testWidgets('desktop invite landing renders WCAG AA buttons and handoff', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      final study = Study('study-123', 'owner-123')
        ..title = 'Invite study'
        ..description = 'Study description'
        ..iconName = 'accountHeart';

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DeepLinkWebLandingPage(
            inviteCode: 'invite-123',
            lookupInvite: (_) async =>
                (StudyInvite('invite-123', study.id), study),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final stepOne = find.byKey(const ValueKey('invite-step-1'));
      final stepTwo = find.byKey(const ValueKey('invite-step-2'));

      expect(find.byKey(const Key('invite-study-summary')), findsOneWidget);
      expect(find.byKey(const Key('invite-static-steps')), findsOneWidget);
      expect(find.byType(Stepper), findsNothing);
      expect(stepOne, findsOneWidget);
      expect(stepTwo, findsOneWidget);
      expect(
        find.descendant(
          of: stepTwo,
          matching: find.byKey(const Key('invite-code')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: stepTwo,
          matching: find.byKey(const Key('invite-qr')),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Invite study'), findsOneWidget);
      expect(find.text('Study description'), findsOneWidget);
      expect(find.text('invite-123'), findsOneWidget);

      final playButtonMaterial = tester.widget<Material>(
        find
            .descendant(
              of: find.byKey(const ValueKey('invite-play-store')),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(playButtonMaterial.color, inviteActionColor);
      expect(
        _contrast(Colors.white, playButtonMaterial.color!),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        find.text('Enter or paste this invite code in the StudyU Health app.'),
        findsOneWidget,
      );
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  testWidgets('desktop invite landing renders closed study metadata', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      final study = Study('study-closed', 'owner-123')
        ..title = 'Closed study'
        ..status = StudyStatus.closed;

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DeepLinkWebLandingPage(
            inviteCode: 'invite-closed',
            lookupInvite: (_) async =>
                (StudyInvite('invite-closed', study.id), study),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Closed study'), findsOneWidget);
      expect(find.byKey(const Key('invite-static-steps')), findsOneWidget);
      expect(find.byKey(const Key('invite-code')), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  testWidgets('desktop invite landing shows loading before invite resolves', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final completer = Completer<(StudyInvite?, Study?)>();
    try {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DeepLinkWebLandingPage(
            inviteCode: 'invite-loading',
            lookupInvite: (_) => completer.future,
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byKey(const Key('invite-static-steps')), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
      if (!completer.isCompleted) {
        completer.complete((null, null));
      }
    }
  });

  testWidgets(
    'desktop invite error shows unavailable heading and open action',
    (tester) async {
      final previousPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      var openedApp = false;
      try {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: DeepLinkWebLandingPage(
              inviteCode: 'invite-invalid',
              lookupInvite: (_) async => (null, null),
              onOpenAppFallback: () => openedApp = true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final context = tester.element(find.byType(DeepLinkWebLandingPage));
        final l10n = AppLocalizations.of(context)!;
        expect(
          find.text(l10n.invite_landing_unavailable_title),
          findsOneWidget,
        );
        expect(find.text(l10n.you_have_been_invited), findsNothing);
        expect(find.text(l10n.invite_landing_invalid), findsOneWidget);
        expect(find.byKey(const Key('invite-static-steps')), findsNothing);
        await tester.tap(find.byKey(const ValueKey('invite-landing-open-app')));
        expect(openedApp, isTrue);
      } finally {
        debugDefaultTargetPlatformOverride = previousPlatform;
      }
    },
  );

  testWidgets('desktop invite landing shows localized load error message', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DeepLinkWebLandingPage(
            inviteCode: 'invite-error',
            lookupInvite: (_) async => throw Exception('failed'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(DeepLinkWebLandingPage));
      final l10n = AppLocalizations.of(context)!;
      expect(find.text(l10n.invite_landing_unavailable_title), findsOneWidget);
      expect(find.text(l10n.invite_landing_load_error), findsOneWidget);
      expect(find.byKey(const Key('invite-static-steps')), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  testWidgets(
    'desktop public study deep link renders full study landing without invite code',
    (tester) async {
      final previousPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      try {
        final study = Study('study-123', 'owner-123')
          ..title = 'Public demo study'
          ..description = 'Open study description'
          ..participation = Participation.open
          ..iconName = 'accountHeart';

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: DeepLinkWebLandingPage(
              studyId: study.id,
              lookupStudy: (_) async => study,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final context = tester.element(find.byType(DeepLinkWebLandingPage));
        final l10n = AppLocalizations.of(context)!;
        expect(find.textContaining('Public demo study'), findsOneWidget);
        expect(find.text('Open study description'), findsOneWidget);
        expect(find.byKey(const Key('invite-static-steps')), findsOneWidget);
        expect(find.byKey(const ValueKey('invite-play-store')), findsOneWidget);
        expect(find.byKey(const ValueKey('invite-app-store')), findsOneWidget);
        expect(find.byKey(const Key('invite-qr')), findsOneWidget);
        expect(
          find.text(l10n.invite_landing_public_step_join_description),
          findsOneWidget,
        );
        expect(find.byKey(const Key('invite-code')), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = previousPlatform;
      }
    },
  );

  testWidgets(
    'desktop missing or invite-only study link shows unavailable state',
    (tester) async {
      final previousPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      try {
        final privateStudy = Study('private-1', 'owner-1')
          ..participation = Participation.invite;

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: DeepLinkWebLandingPage(
              studyId: privateStudy.id,
              lookupStudy: (_) async => privateStudy,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final context = tester.element(find.byType(DeepLinkWebLandingPage));
        final l10n = AppLocalizations.of(context)!;
        expect(find.text(l10n.study_landing_unavailable_title), findsOneWidget);
        expect(find.text(l10n.study_landing_invalid), findsOneWidget);
        expect(
          find.byKey(const ValueKey('invite-landing-open-app')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('invite-static-steps')), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = previousPlatform;
      }
    },
  );

  testWidgets('desktop shows an error when the code cannot be copied', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          throw PlatformException(code: 'denied');
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final study = Study('study-1', 'owner-1')..title = 'Study';
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeepLinkWebLandingPage(
          inviteCode: 'JOIN2026',
          lookupInvite: (_) async => (StudyInvite('JOIN2026', study.id), study),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final copy = find.byKey(const Key('invite-code-copy-button'));
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not copy'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('desktop loads the new study when the link changes', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final urls = <String>[];
    Widget page({String? inviteCode, String? studyId}) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: DeepLinkWebLandingPage(
        inviteCode: inviteCode,
        studyId: studyId,
        lookupInvite: (code) async {
          final study = Study('study-$code', 'owner-1')..title = 'Study $code';
          return (StudyInvite(code, study.id), study);
        },
        lookupStudy: (id) async => Study(id, 'owner-1')
          ..title = 'Public $id'
          ..participation = Participation.open,
        replaceBrowserUrl: urls.add,
      ),
    );

    await tester.pumpWidget(page(inviteCode: 'first'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Study first'), findsOneWidget);

    await tester.pumpWidget(page(inviteCode: 'second'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Study second'), findsOneWidget);
    expect(find.textContaining('Study first'), findsNothing);
    expect(urls, ['/invite/first', '/invite/second']);

    await tester.pumpWidget(page(studyId: 'open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Public open'), findsOneWidget);
    expect(find.textContaining('Study second'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'full invite code field copies with an accessible checkmark state',
    (tester) async {
      final previousPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      try {
        String? clipboardText;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              clipboardText =
                  (call.arguments as Map<Object?, Object?>)['text']! as String;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        final study = Study('study-copy', 'owner-123')..title = 'Invite study';

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: DeepLinkWebLandingPage(
              inviteCode: 'invite-copy',
              lookupInvite: (_) async =>
                  (StudyInvite('invite-copy', study.id), study),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final context = tester.element(find.byType(DeepLinkWebLandingPage));
        final l10n = AppLocalizations.of(context)!;
        final semantics = tester.ensureSemantics();
        final inviteCodeField = find.byKey(const Key('invite-code-field'));
        final copyButton = find.byKey(const Key('invite-code-copy-button'));

        expect(inviteCodeField, findsOneWidget);
        expect(tester.getSize(inviteCodeField), const Size(360, 76));
        expect(copyButton, findsOneWidget);
        await tester.ensureVisible(inviteCodeField);
        await tester.pump();
        expect(
          tester
              .getSemantics(find.byKey(const Key('invite-code-copy-semantics')))
              .label,
          l10n.invite_landing_copy_code,
        );
        expect(
          find.descendant(
            of: copyButton,
            matching: find.byIcon(Icons.copy_rounded),
          ),
          findsOneWidget,
        );
        expect(find.text(l10n.copy_btn), findsNothing);

        await tester.tap(inviteCodeField);
        await tester.pumpAndSettle();

        expect(clipboardText, 'invite-copy');
        expect(
          find.descendant(
            of: copyButton,
            matching: find.byIcon(Icons.check_rounded),
          ),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Tooltip>(
                find.ancestor(of: copyButton, matching: find.byType(Tooltip)),
              )
              .message,
          l10n.invite_landing_copied,
        );

        await tester.pump(const Duration(seconds: 2));

        expect(
          find.descendant(
            of: copyButton,
            matching: find.byIcon(Icons.copy_rounded),
          ),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Tooltip>(
                find.ancestor(of: copyButton, matching: find.byType(Tooltip)),
              )
              .message,
          l10n.invite_landing_copy_code,
        );
        semantics.dispose();
      } finally {
        debugDefaultTargetPlatformOverride = previousPlatform;
      }
    },
  );

  group('buildAppLaunchLink with prod-like env', () {
    setUp(() {
      appDeepLinkScheme = 'studyu-app://';
    });
    tearDown(() {
      appDeepLinkScheme = null;
    });

    test('invite link uses custom scheme studyu-app:// for app launch', () {
      expect(buildAppLaunchLink(inviteCode: '123'), 'studyu-app://invite/123');
    });

    test('invite link encodes reserved code characters', () {
      expect(
        buildAppLaunchLink(inviteCode: 'abc/xyz#part%value'),
        'studyu-app://invite/abc%2Fxyz%23part%25value',
      );
    });

    test('public study link still uses HTTPS universal link', () {
      expect(
        buildAppLaunchLink(studyId: 'test-study-id'),
        'https://app.studyu.health/study/test-study-id',
      );
    });
  });
}
