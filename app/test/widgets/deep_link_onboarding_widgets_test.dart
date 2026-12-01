import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/widgets/deep_link_onboarding_widgets.dart';
import 'package:studyu_core/core.dart';
import 'package:supabase/supabase.dart';
import 'package:url_launcher/link.dart';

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
        expect(
          find.byKey(const ValueKey('invite-open-or-download')),
          findsOneWidget,
        );
        expect(
          find.text(l10n.invite_landing_paste_after_install),
          findsOneWidget,
        );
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
        expect(find.byKey(const Key('invite-qr')), findsNothing);
        expect(find.text(l10n.invite_landing_scan_qr_title), findsNothing);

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

    testWidgets('$platform uses one button and copies only after a tap', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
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
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byKey(const ValueKey('invite-manual-code')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('invite-open-or-download')));
      await tester.pumpAndSettle();
      expect(copied, 'https://app.studyu.health/invite/AbC-123');
      final appLink = opened.single;
      if (platform == TargetPlatform.android) {
        expect(appLink.scheme, 'intent');
        expect(appLink.toString(), contains('package=health.studyu.app'));
        expect(
          appLink.toString(),
          contains(Uri.encodeComponent('referrer=invite%3DAbC-123')),
        );
      } else {
        expect(appLink.toString(), 'studyu-app://invite/AbC-123');
      }
      // The page cannot see whether the app opened, so it shows the fallback.
      expect(find.byKey(const ValueKey('invite-store-link')), findsOneWidget);
      expect(find.text('AbC-123'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(opened, [appLink]);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('a tap highlights the fallback section and its store button', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeepLinkWebLandingPage(inviteCode: 'smoke2026', navigate: (_) {}),
      ),
    );
    expect(
      tester.widget<ExpansionTile>(find.byType(ExpansionTile)).backgroundColor,
      isNull,
    );

    await tester.tap(find.byKey(const ValueKey('invite-open-or-download')));
    await tester.pumpAndSettle();

    final tile = tester.widget<ExpansionTile>(find.byType(ExpansionTile));
    expect(tile.backgroundColor, Colors.blue.shade50);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('invite-store-link')),
        matching: find.byType(FilledButton),
      ),
      findsOneWidget,
    );
    debugDefaultTargetPlatformOverride = null;
  });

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

  testWidgets('clipboard failure does not block app handoff', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final opened = <Uri>[];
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
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeepLinkWebLandingPage(inviteCode: 'code', navigate: opened.add),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('invite-open-or-download')));
    await tester.pump();
    expect(opened.single.scheme, 'intent');
    expect(find.textContaining('Could not copy'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });

  group('buildAppLaunchLink', () {
    test('uses public study universal link for public study links', () {
      expect(
        buildAppLaunchLink(studyId: 'test-study-id'),
        'https://app.studyu.health/study/test-study-id',
      );
    });
  });

  testWidgets('desktop invite landing renders the resolved study handoff', (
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
      expect(
        find.widgetWithText(FilledButton, 'Get it on Google Play'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(FilledButton, 'Download on the App Store'),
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
      expect(
        find.text(
          'This invitation is no longer available. Please check the link or code and try again.',
        ),
        findsNothing,
      );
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
      expect(find.text(l10n.invite_landing_load_error), findsOneWidget);
      expect(find.byKey(const Key('invite-static-steps')), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  testWidgets(
    'desktop invite landing shows invalid invite message when missing study',
    (tester) async {
      final previousPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      try {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: DeepLinkWebLandingPage(
              inviteCode: 'invite-invalid',
              lookupInvite: (_) async =>
                  (StudyInvite('invite-invalid', 'study'), null),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final context = tester.element(find.byType(DeepLinkWebLandingPage));
        final l10n = AppLocalizations.of(context)!;
        expect(find.text(l10n.invite_landing_invalid), findsOneWidget);
        expect(find.byKey(const Key('invite-static-steps')), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = previousPlatform;
      }
    },
  );

  testWidgets(
    'desktop study deep link shows join description without invite options',
    (tester) async {
      final previousPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      try {
        await tester.pumpWidget(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: DeepLinkWebLandingPage(studyId: 'study-123'),
          ),
        );
        await tester.pumpAndSettle();

        final context = tester.element(find.byType(DeepLinkWebLandingPage));
        final l10n = AppLocalizations.of(context)!;
        expect(
          find.text(l10n.invite_landing_step_join_description),
          findsOneWidget,
        );
        expect(find.byKey(const Key('invite-static-steps')), findsNothing);
        expect(find.byKey(const Key('invite-code')), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = previousPlatform;
      }
    },
  );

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
