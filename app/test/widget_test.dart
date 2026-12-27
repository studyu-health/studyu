// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility that Flutter provides. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/app_router.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/screens/app_onboarding/about.dart';
import 'package:studyu_app/screens/app_onboarding/loading_screen.dart';
import 'package:studyu_app/screens/app_onboarding/restore_account_screen.dart';
import 'package:studyu_app/screens/app_onboarding/terms.dart';
import 'package:studyu_app/screens/app_onboarding/welcome.dart';
import 'package:studyu_app/screens/study/dashboard/dashboard.dart';
import 'package:studyu_app/screens/study/onboarding/study_selection.dart';
import 'package:studyu_app/services/invite_clipboard_hint.dart';
import 'package:studyu_app/services/invite_code_parser.dart';
import 'package:studyu_app/widgets/invite_paste_control.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase/supabase.dart';

Widget setup(Widget child, {AppState? appState, AppLanguage? appLanguage}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => appState ?? AppState()),
      ChangeNotifierProvider<AppLanguage>.value(
        value: appLanguage ?? _TestAppLanguage(),
      ),
    ],
    child: MaterialApp.router(
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      locale: const Locale('en'),
      routerConfig: GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(path: '/', builder: (_, _) => child),
          GoRoute(
            path: '/invite/:code',
            builder: (_, state) =>
                Text('Received invite: ${state.pathParameters['code']}'),
          ),
          GoRoute(
            path: '/${RouteNames.about}',
            builder: (_, _) => const AboutScreen(),
          ),
          GoRoute(
            path: '/${RouteNames.terms}',
            builder: (_, _) => const TermsScreen(),
          ),
          GoRoute(
            path: '/${RouteNames.studySelection}',
            builder: (_, _) => const Text(
              'Study selection',
              key: ValueKey('study_selection_test_screen'),
            ),
          ),
          GoRoute(
            path: '/${RouteNames.restoreAccount}',
            name: RouteNames.restoreAccount,
            builder: (_, _) => const RestoreAccountScreen(),
          ),
          GoRoute(
            path: '/${RouteNames.welcome}',
            builder: (_, _) => const WelcomeScreen(),
          ),
          GoRoute(
            path: '/${RouteNames.studyOverview}',
            builder: (context, _) => Scaffold(
              body: TextButton(
                key: const ValueKey('invited_study_overview_back'),
                onPressed: context.pop,
                child: const Text('Back'),
              ),
            ),
          ),
          GoRoute(
            path: '/${RouteNames.onboarding}',
            builder: (_, _) => const Text(
              'Onboarding',
              key: ValueKey('onboarding_test_screen'),
            ),
          ),
        ],
      ),
    ),
  );
}

Future<void> openInviteDialog(
  WidgetTester tester, {
  AppState? appState,
  bool useSheetHelper = false,
  Future<ClipboardInviteHint> Function()? detectClipboardHint,
  required Future<(StudyInvite?, Study?)> Function(String) lookupInvite,
}) async {
  await tester.pumpWidget(
    setup(
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => useSheetHelper
                ? showInviteCodeSheet(
                    context,
                    lookupInvite: lookupInvite,
                    detectClipboardHint: detectClipboardHint,
                  )
                : showDialog<void>(
                    context: context,
                    builder: (_) => InviteCodeDialog(
                      lookupInvite: lookupInvite,
                      detectClipboardHint: detectClipboardHint,
                    ),
                  ),
            child: const Text('Open invite'),
          ),
        ),
      ),
      appState: appState,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Open invite'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    setEnv(
      'https://example.supabase.co',
      'test-anon-key',
      supabaseClient: SupabaseClient('https://example.supabase.co', 'test'),
    );
  });
  testWidgets(
    'invite dialog offers entry, paste, QR scan, cancel and continue',
    (tester) async {
      await openInviteDialog(tester, lookupInvite: (_) async => (null, null));

      final input = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const ValueKey('invite_code_input')),
          matching: find.byType(EditableText),
        ),
      );
      expect(input.autofocus, isFalse);
      expect(input.autocorrect, isFalse);
      expect(input.enableSuggestions, isFalse);
      expect(find.byKey(const ValueKey('invite_code_input')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('invite_clipboard_link_chip')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('invite_code_paste')), findsOneWidget);
      expect(find.byKey(const ValueKey('invite_code_scan')), findsOneWidget);
      expect(find.byKey(const ValueKey('invite_code_cancel')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('invite_code_continue')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('invite_code_clear')), findsNothing);
      expect(find.byIcon(Icons.qr_code_scanner), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('invite_code_continue')),
            )
            .onPressed,
        isNull,
      );
      final pasteRect = tester.getRect(
        find.byKey(const ValueKey('invite_code_paste')),
      );
      final scanRect = tester.getRect(
        find.byKey(const ValueKey('invite_code_scan')),
      );
      expect(
        pasteRect.top,
        greaterThanOrEqualTo(
          tester
              .getBottomLeft(find.byKey(const ValueKey('invite_code_input')))
              .dy,
        ),
      );
      expect((pasteRect.width - scanRect.width).abs(), lessThanOrEqualTo(1));
      expect(
        (pasteRect.center.dy - scanRect.center.dy).abs(),
        lessThanOrEqualTo(1),
      );
    },
  );

  testWidgets('cancel closes invite dialog without lookup', (tester) async {
    var lookups = 0;
    await openInviteDialog(
      tester,
      lookupInvite: (_) async {
        lookups++;
        return (null, null);
      },
    );
    await tester.tap(find.byKey(const ValueKey('invite_code_cancel')));
    await tester.pumpAndSettle();
    expect(find.byType(InviteCodeDialog), findsNothing);
    expect(lookups, 0);
  });

  testWidgets('typing disables paste and scan until clear is tapped', (
    tester,
  ) async {
    await openInviteDialog(tester, lookupInvite: (_) async => (null, null));
    await tester.enterText(find.byType(TextFormField), 'JOIN2026');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('invite_code_clear')), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('invite_code_paste')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('invite_code_scan')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('invite_code_continue')),
          )
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byKey(const ValueKey('invite_code_clear')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invite_code_clear')), findsNothing);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('invite_code_paste')))
          .onPressed,
      isNotNull,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('invite_code_scan')))
          .onPressed,
      isNotNull,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('invite_code_continue')),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('submitting guards against duplicate taps and shows spinner', (
    tester,
  ) async {
    final completer = Completer<(StudyInvite?, Study?)>();
    var lookups = 0;
    await openInviteDialog(
      tester,
      lookupInvite: (_) {
        lookups++;
        return completer.future;
      },
    );
    await tester.enterText(find.byType(TextFormField), 'JOIN2026');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invite_code_continue')));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('invite_code_continue')));
    await tester.pump();
    expect(lookups, 1);

    completer.complete((null, null));
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Not a valid invite code'), findsOneWidget);
  });

  testWidgets('paste reads only on tap and fills the existing invite dialog', (
    tester,
  ) async {
    var reads = 0;
    var lookups = 0;
    final clipboard = Completer<Map<String, String>>();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          reads++;
          return await clipboard.future;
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
    final state = AppState();
    await openInviteDialog(
      tester,
      appState: state,
      lookupInvite: (code) async {
        lookups++;
        final study = Study('study-1', 'owner-1')..title = 'Invite study';
        return (StudyInvite(code, study.id), study);
      },
    );
    expect(reads, 0);
    final paste = find.byKey(const ValueKey('invite_code_paste'));
    await tester.tap(paste);
    await tester.pump();
    await tester.tap(paste);
    expect(reads, 1);
    clipboard.complete({
      'text': 'https://app.studyu.health/invite/AbC%252F123',
    });
    await tester.pumpAndSettle();
    expect(find.text('AbC%2F123'), findsOneWidget);
    expect(lookups, 0);
    await tester.tap(find.byKey(const ValueKey('invite_code_continue')));
    await tester.pumpAndSettle();
    expect(lookups, 1);
    expect(state.inviteCode, 'ABC%2F123');
    expect(state.selectedStudy?.id, 'study-1');
    expect(find.byType(InviteCodeDialog), findsNothing);
    expect(
      find.byKey(const ValueKey('invited_study_overview_back')),
      findsOneWidget,
    );
  });

  for (final code in ['//study2026', 'http:2026']) {
    testWidgets('a pasted link code $code reaches lookup unchanged', (
      tester,
    ) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.getData'
            ? {
                'text':
                    'https://app.studyu.health/invite/${Uri.encodeComponent(code)}',
              }
            : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final lookedUp = <String>[];
      await openInviteDialog(
        tester,
        lookupInvite: (value) async {
          lookedUp.add(value);
          final study = Study('study-1', 'owner-1');
          return (StudyInvite(value, study.id), study);
        },
      );
      await tester.tap(find.byKey(const ValueKey('invite_code_paste')));
      await tester.pumpAndSettle();
      expect(find.text(code), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('invite_code_continue')));
      await tester.pumpAndSettle();
      expect(lookedUp, [code]);
    });
  }

  testWidgets('iOS paste uses the system paste button, not a clipboard read', (
    tester,
  ) async {
    var reads = 0;
    int? viewId;
    Map<Object?, Object?>? creationParams;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') reads++;
      return null;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      if (call.method != 'create') return null;
      final args = call.arguments as Map<Object?, Object?>;
      if (args['viewType'] == invitePasteControlViewType) {
        viewId = args['id']! as int;
        creationParams = const StandardMessageCodec().decodeMessage(
          ByteData.sublistView(args['params']! as Uint8List),
        ) as Map<Object?, Object?>?;
        messenger.setMockMethodCallHandler(
          MethodChannel('${invitePasteControlViewType}_$viewId'),
          (platformCall) async => null,
        );
      }
      return null;
    });
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(SystemChannels.platform, null)
        ..setMockMethodCallHandler(SystemChannels.platform_views, null);
    });
    final state = AppState();
    await openInviteDialog(
      tester,
      appState: state,
      lookupInvite: (code) async {
        final study = Study('study-1', 'owner-1');
        return (StudyInvite(code, study.id), study);
      },
    );

    expect(find.byType(InvitePasteControl), findsOneWidget);
    expect(find.byIcon(Icons.content_paste_rounded), findsNothing);
    expect(viewId, isNotNull);
    expect(creationParams?['label'], 'Paste');
    expect(creationParams?['enabled'], isTrue);
    final dialogColorScheme = Theme.of(
      tester.element(find.byKey(const ValueKey('invite_code_input'))),
    ).colorScheme;
    expect(
      creationParams?['backgroundColor'],
      dialogColorScheme.secondaryContainer.toARGB32(),
    );
    expect(
      creationParams?['foregroundColor'],
      dialogColorScheme.onSecondaryContainer.toARGB32(),
    );
    final firstViewId = viewId;

    // Platform height updates resize the expanded UIPasteControl slot.
    await messenger.handlePlatformMessage(
      '${invitePasteControlViewType}_$viewId',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('sizeChanged', {'width': 196.0, 'height': 62.0}),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(UiKitView)).height, 62.0);

    Future<void> nativePaste(String? text) => messenger.handlePlatformMessage(
      '${invitePasteControlViewType}_$viewId',
      const StandardMethodCodec().encodeMethodCall(MethodCall('paste', text)),
      (_) {},
    );
    await nativePaste('https://example.com/invite/code');
    await tester.pumpAndSettle();
    expect(
      find.textContaining('This is not a StudyU invitation'),
      findsOneWidget,
    );

    await nativePaste('https://app.studyu.health/invite/AbC%252F123');
    await tester.pumpAndSettle();
    expect(find.text('AbC%2F123'), findsOneWidget);
    expect(
      find.textContaining('This is not a StudyU invitation'),
      findsNothing,
    );
    expect(reads, 0);
    expect(find.byType(InvitePasteControl), findsNothing);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('invite_code_paste')))
          .onPressed,
      isNull,
    );

    await tester.tap(find.byKey(const ValueKey('invite_code_clear')));
    await tester.pumpAndSettle();
    expect(find.byType(InvitePasteControl), findsOneWidget);

    await nativePaste('https://app.studyu.health/invite/AbC%252F123');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invite_code_continue')));
    await tester.pumpAndSettle();
    expect(state.inviteCode, 'ABC%2F123');

    // A paste that arrives after the dialog closed must be ignored.
    await nativePaste('https://app.studyu.health/invite/late');
    ByteData? lateReply;
    await messenger.handlePlatformMessage(
      '${invitePasteControlViewType}_$firstViewId',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('paste', 'https://app.studyu.health/invite/late'),
      ),
      (reply) => lateReply = reply,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(lateReply, isNull, reason: 'the handler is removed on dispose');
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('InvitePasteControl forwards enabled state changes to native', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final setEnabledCalls = <bool>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      if (call.method != 'create') return null;
      final args = call.arguments as Map<Object?, Object?>;
      if (args['viewType'] == invitePasteControlViewType) {
        final viewId = args['id']! as int;
        messenger.setMockMethodCallHandler(
          MethodChannel('${invitePasteControlViewType}_$viewId'),
          (platformCall) async {
            if (platformCall.method == 'setEnabled') {
              setEnabledCalls.add(platformCall.arguments as bool);
            }
            return null;
          },
        );
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        null,
      ),
    );

    Widget buildControl(bool enabled) => MaterialApp(
      home: Scaffold(
        body: InvitePasteControl(
          label: 'Paste',
          enabled: enabled,
          onPaste: (_) {},
        ),
      ),
    );

    await tester.pumpWidget(buildControl(true));
    await tester.pumpWidget(buildControl(false));
    await tester.pumpWidget(buildControl(true));
    expect(setEnabledCalls, [false, true]);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  for (final code in ['study.2026', 'study:2026', 'Studie /2026+#%2F']) {
    for (final useLink in [false, true]) {
      testWidgets('invite dialog accepts $code with useLink=$useLink', (
        tester,
      ) async {
        final state = AppState();
        final lookedUp = <String>[];
        await openInviteDialog(
          tester,
          appState: state,
          lookupInvite: (value) async {
            lookedUp.add(value);
            final study = Study('study-1', 'owner-1');
            return (
              StudyInvite(value, study.id)
                ..preselectedInterventionIds = ['first', 'second'],
              study,
            );
          },
        );
        final input = useLink
            ? 'https://app.studyu.health/invite/${Uri.encodeComponent(code)}'
            : code;
        await tester.enterText(find.byType(TextFormField), input);
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('invite_code_continue')));
        await tester.pumpAndSettle();
        expect(lookedUp, [code]);
        expect(state.inviteCode, StudyInvite.normalizeCode(code));
        expect(state.preselectedInterventionIds, ['first', 'second']);
        expect(
          find.byKey(const ValueKey('invited_study_overview_back')),
          findsOneWidget,
        );
      });
    }
  }

  testWidgets('invite dialog stores the canonical key returned by lookup', (
    tester,
  ) async {
    final state = AppState();
    await openInviteDialog(
      tester,
      appState: state,
      lookupInvite: (value) async {
        final study = Study('study-1', 'owner-1');
        return (StudyInvite(value.toLowerCase(), study.id), study);
      },
    );
    await tester.enterText(find.byType(TextFormField), 'join2026');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('invite_code_continue')));
    await tester.pumpAndSettle();
    expect(state.inviteCode, 'JOIN2026');
  });

  testWidgets('invite dialog action text meets 4.5:1 contrast', (tester) async {
    await openInviteDialog(tester, lookupInvite: (_) async => (null, null));
    Material materialOf(String key) => tester.widget<Material>(
      find
          .descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(Material),
          )
          .first,
    );

    double contrast(Color a, Color b) {
      final l1 = a.computeLuminance();
      final l2 = b.computeLuminance();
      return (l1 > l2 ? l1 + 0.05 : l2 + 0.05) /
          (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
    }

    final pasteMaterial = materialOf('invite_code_paste');
    final scanMaterial = materialOf('invite_code_scan');
    expect(
      contrast(pasteMaterial.textStyle!.color!, pasteMaterial.color!),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrast(scanMaterial.textStyle!.color!, scanMaterial.color!),
      greaterThanOrEqualTo(4.5),
    );

    await tester.enterText(find.byType(TextFormField), 'JOIN2026');
    await tester.pumpAndSettle();
    final background = materialOf('invite_code_continue').color!;
    expect(contrast(Colors.white, background), greaterThanOrEqualTo(4.5));
  });

  testWidgets('welcome pending invite accept button meets 4.5:1 contrast', (
    tester,
  ) async {
    final state = AppState()
      ..setPendingDeepLink(
        study: Study('study-1', 'owner-1')..title = 'Study',
        inviteCode: 'INVITE-1',
      );
    await tester.pumpWidget(setup(const WelcomeScreen(), appState: state));
    await tester.pumpAndSettle();
    final acceptMaterial = tester.widget<Material>(
      find
          .descendant(
            of: find.byKey(const ValueKey('invite_dialog_accept')),
            matching: find.byType(Material),
          )
          .first,
    );
    final l1 = Colors.white.computeLuminance();
    final l2 = acceptMaterial.color!.computeLuminance();
    final ratio =
        (l1 > l2 ? l1 + 0.05 : l2 + 0.05) / (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
    expect(ratio, greaterThanOrEqualTo(4.5));
  });

  testWidgets('invite dialog input and paste stay reachable at huge text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openInviteDialog(tester, lookupInvite: (_) async => (null, null));

    final scrollable = find.descendant(
      of: find.byType(InviteCodeDialog),
      matching: find.byType(Scrollable),
    );
    for (final key in ['invite_code_input', 'invite_code_paste']) {
      final target = find.byKey(ValueKey(key));
      await tester.scrollUntilVisible(target, 50, scrollable: scrollable.first);
      await tester.pumpAndSettle();
      expect(tester.getRect(target).bottom, lessThanOrEqualTo(568 - 300));
      expect(tester.getRect(target).top, greaterThanOrEqualTo(0));
    }
  });

  testWidgets(
    'invite field stays visible when the keyboard opens at huge text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 874);
      tester.platformDispatcher.textScaleFactorTestValue = 3.1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openInviteDialog(tester, lookupInvite: (_) async => (null, null));

      final field = find.byKey(const ValueKey('invite_code_input'));
      expect(
        MediaQuery.textScalerOf(tester.element(field)).scale(10),
        lessThanOrEqualTo(20),
      );
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.pumpAndSettle();
      for (var inset = 0.0; inset <= 340; inset += 34) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();

      final viewport = tester.getRect(
        find
            .descendant(
              of: find.byType(InviteCodeDialog),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      final input = tester.getRect(
        find.descendant(of: field, matching: find.byType(EditableText)),
      );
      expect(input.top, greaterThanOrEqualTo(viewport.top));
      expect(input.bottom, lessThanOrEqualTo(viewport.bottom));
    },
  );

  testWidgets('showInviteCodeSheet adapts between bottom sheet and dialog', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await openInviteDialog(
      tester,
      useSheetHelper: true,
      lookupInvite: (_) async => (null, null),
    );
    expect(find.byKey(const ValueKey('invite_code_sheet')), findsOneWidget);
    expect(find.byKey(const ValueKey('invite_code_dialog')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('invite_code_cancel')));
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(1280, 800);
    await openInviteDialog(
      tester,
      useSheetHelper: true,
      lookupInvite: (_) async => (null, null),
    );
    expect(find.byKey(const ValueKey('invite_code_dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('invite_code_sheet')), findsNothing);
  });

  testWidgets(
    'clipboard link chip appears on URL hint and refreshes on resume',
    (tester) async {
      var hint = ClipboardInviteHint.empty;
      await openInviteDialog(
        tester,
        detectClipboardHint: () async => hint,
        lookupInvite: (_) async => (null, null),
      );
      expect(
        find.byKey(const ValueKey('invite_clipboard_link_chip')),
        findsNothing,
      );

      hint = ClipboardInviteHint.url;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('invite_clipboard_link_chip')),
        findsOneWidget,
      );
      expect(find.text('Link copied'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'JOIN2026');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('invite_clipboard_link_chip')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'mobile bottom sheet keeps input visible with rising keyboard at huge text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      tester.platformDispatcher.textScaleFactorTestValue = 3.1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await openInviteDialog(
        tester,
        useSheetHelper: true,
        detectClipboardHint: () async => ClipboardInviteHint.url,
        lookupInvite: (_) async => (null, null),
      );
      expect(find.byKey(const ValueKey('invite_code_sheet')), findsOneWidget);

      final field = find.byKey(const ValueKey('invite_code_input'));
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.pumpAndSettle();
      for (var inset = 0.0; inset <= 340; inset += 34) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final viewport = tester.getRect(
        find
            .descendant(
              of: find.byType(InviteCodeDialog),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      final input = tester.getRect(
        find.descendant(of: field, matching: find.byType(EditableText)),
      );
      expect(input.top, greaterThanOrEqualTo(viewport.top));
      expect(input.bottom, lessThanOrEqualTo(viewport.bottom));
    },
  );

  for (final failure in ['empty', 'unrelated', 'denied']) {
    testWidgets('paste handles $failure clipboard and keeps manual entry', (
      tester,
    ) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.getData') {
            if (failure == 'denied') throw PlatformException(code: 'denied');
            return {
              'text': failure == 'empty'
                  ? ''
                  : 'https://example.com/invite/code',
            };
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
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await openInviteDialog(tester, lookupInvite: (_) async => (null, null));
      await tester.tap(find.byKey(const ValueKey('invite_code_paste')));
      await tester.pumpAndSettle();
      final message = switch (failure) {
        'denied' => 'StudyU could not read what you copied',
        'empty' => 'Nothing was copied yet',
        _ => 'This is not a StudyU invitation',
      };
      expect(find.textContaining(message), findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.textContaining(message),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(find.byType(InviteCodeDialog), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'study.2026');
      await tester.pumpAndSettle();
      expect(find.textContaining(message), findsNothing);
      expect(find.text('study.2026'), findsOneWidget);
    });
  }

  testWidgets('typed text that is not a StudyU link is looked up as is', (
    tester,
  ) async {
    final lookedUp = <String>[];
    await openInviteDialog(
      tester,
      lookupInvite: (value) async {
        lookedUp.add(value);
        return (null, null);
      },
    );
    for (final text in ['https://example.com/invite/code', 'http:2026']) {
      await tester.enterText(find.byType(TextFormField), text);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('invite_code_continue')));
      await tester.pumpAndSettle();
      expect(find.text('Not a valid invite code'), findsOneWidget);
    }
    expect(lookedUp, ['https://example.com/invite/code', 'http:2026']);
  });

  testWidgets('welcome prioritizes study discovery', (tester) async {
    await tester.pumpWidget(setup(const WelcomeScreen()));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('welcome_paste_invite')), findsNothing);
    expect(find.byKey(const ValueKey('invite_code_paste')), findsNothing);
    expect(find.text('Find what works for you'), findsOneWidget);
    final heading = tester.widget<Text>(find.text('Find what works for you'));
    expect(heading.style?.fontWeight, isNot(FontWeight.w600));
    expect(find.text('Made with ♥ in Potsdam'), findsOneWidget);
    expect(
      find.text('Choose a public study or use an invitation.'),
      findsNothing,
    );
    expect(
      find.widgetWithText(FilledButton, 'Browse public studies'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(OutlinedButton, 'Join with an invite code'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextButton, 'Restore account'), findsOneWidget);
  });

  testWidgets('welcome language picker changes the app language', (
    tester,
  ) async {
    final appLanguage = _TestAppLanguage();
    await tester.pumpWidget(
      setup(const WelcomeScreen(), appLanguage: appLanguage),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const ValueKey('welcome_language_picker')),
    );
    await tester.tap(find.byKey(const ValueKey('welcome_language_picker')));
    await tester.pumpAndSettle();

    expect(find.text('Korean'), findsOneWidget);
    await tester.tap(find.text('Korean').last);
    await tester.pumpAndSettle();

    expect(appLanguage.appLocal, const Locale('ko'));
  });

  testWidgets('invite dialog returns after backing out of study overview', (
    tester,
  ) async {
    final state = AppState()
      ..setPendingDeepLink(
        study: Study('study-1', 'owner-1')..title = 'Study',
        inviteCode: 'invite-1',
      );
    await tester.pumpWidget(setup(const WelcomeScreen(), appState: state));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('invite_dialog_accept')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invited_study_overview_back')));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byKey(const ValueKey('invite_dialog_accept')), findsOneWidget);
  });

  testWidgets('restore account opens restore account route', (tester) async {
    await tester.pumpWidget(setup(const WelcomeScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Restore account'));
    await tester.pumpAndSettle();

    expect(find.byType(RestoreAccountScreen), findsOneWidget);
  });

  testWidgets('browse action opens study selection directly', (tester) async {
    await tester.pumpWidget(setup(const WelcomeScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('welcome_get_started')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('study_selection_test_screen')),
      findsOneWidget,
    );
    expect(find.byType(TermsScreen), findsNothing);
  });

  testWidgets('study selection uses top app bar navigation', (tester) async {
    await tester.pumpWidget(setup(const StudySelectionScreen()));
    await tester.pump();

    expect(
      find.widgetWithText(AppBar, 'Browse public studies'),
      findsOneWidget,
    );
    expect(find.byType(BackButton), findsOneWidget);
    expect(find.text('Please select a study.'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Back'), findsNothing);
    expect(
      find.byKey(const ValueKey('study_selection_invite_code')),
      findsNothing,
    );
  });

  testWidgets(
    'study selection shows an alternative when no public studies exist',
    (tester) async {
      await tester.pumpWidget(
        setup(
          StudySelectionScreen(
            publicStudies: Future.value(ExtractionSuccess<Study>([])),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NoPublicStudiesWidget), findsOneWidget);
      expect(
        find.text(
          'There are currently no public studies available. If you have an invite code, you can still join a private study.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'study selection shows a banner and extracted studies when some studies fail to load',
    (tester) async {
      final study = Study('study-1', 'owner-1')
        ..title = 'Study'
        ..iconName = 'account';
      await tester.pumpWidget(
        setup(
          StudySelectionScreen(
            publicStudies: Future.value(
              ExtractionFailedException<Study>(
                [study],
                [JsonWithError(const {}, Exception('invalid json'))],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MaterialBanner), findsOneWidget);
      expect(
        find.textContaining('Some studies could not be displayed'),
        findsOneWidget,
      );
      expect(find.text('Study'), findsOneWidget);
    },
  );

  testWidgets('study selection opens the why dialog', (tester) async {
    await tester.pumpWidget(
      setup(
        StudySelectionScreen(
          publicStudies: Future.value(ExtractionSuccess<Study>([])),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, 'Why?'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      find.text(
        'If you were to participate in multiple studies at a time, the interventions of these studies might interfere with one another and alter the results.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('tapping a study opens the study overview', (tester) async {
    final study = Study('study-1', 'owner-1')
      ..title = 'Study'
      ..iconName = 'account';
    final appState = AppState();
    await tester.pumpWidget(
      setup(
        StudySelectionScreen(
          publicStudies: Future.value(ExtractionSuccess<Study>([study])),
        ),
        appState: appState,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Study'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('invited_study_overview_back')),
      findsOneWidget,
    );
    expect(appState.selectedStudy, same(study));
  });

  testWidgets('study selection scrolls to the last study in a short viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final studies = List.generate(
      30,
      (index) => Study('study-$index', 'owner-1')
        ..title = 'Study $index'
        ..iconName = 'account',
    );
    await tester.pumpWidget(
      setup(
        StudySelectionScreen(
          publicStudies: Future.value(ExtractionSuccess<Study>(studies)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Study 29'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Study 29'),
      400,
      scrollable: find.byType(Scrollable),
    );
    await tester.pumpAndSettle();

    expect(find.text('Study 29'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final source in ['manual', 'QR']) {
    testWidgets('$source enrollment keeps the resolved code and order', (
      tester,
    ) async {
      final state = AppState();
      final study = Study('study-1', 'owner-1')
        ..participation = Participation.invite;
      await tester.pumpWidget(
        setup(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => InviteCodeDialog(
                    lookupInvite: (code) async {
                      expect(code, 'DeMo-ab12Cd');
                      return (
                        StudyInvite(
                          'DEMO-AB12CD',
                          study.id,
                          preselectedInterventionIds: ['b', 'a'],
                        ),
                        study,
                      );
                    },
                  ),
                ),
                child: const Text('Join'),
              ),
            ),
          ),
          appState: state,
        ),
      );
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();
      if (source == 'manual') {
        await tester.enterText(find.byType(TextFormField), '  DeMo-ab12Cd  ');
        await tester.testTextInput.receiveAction(TextInputAction.done);
      } else {
        final context = tester.element(find.byType(InviteCodeDialog));
        await tester.tap(find.byKey(const ValueKey('invite_code_scan')));
        // Return a decoded scan before the camera widget starts.
        Navigator.of(context).pop(
          inviteCodeFromScan(
            'https://app.studyu.health/invite/%20DeMo-ab12Cd%20',
          ),
        );
        await tester.pumpAndSettle();
        // QR scan fills the field without auto-submitting.
        expect(find.byType(InviteCodeDialog), findsOneWidget);
        expect(find.text(' DeMo-ab12Cd '), findsOneWidget);
        expect(state.selectedStudy, isNull);
        await tester.tap(find.byKey(const ValueKey('invite_code_continue')));
      }
      await tester.pumpAndSettle();
      expect(state.selectedStudy, same(study));
      expect(state.inviteCode, 'DEMO-AB12CD');
      expect(state.preselectedInterventionIds, ['b', 'a']);
    });
  }

  for (final (platform, label) in [
    (TargetPlatform.iOS, 'Einsetzen'),
    (TargetPlatform.android, 'Einfügen'),
  ]) {
    testWidgets('German paste texts use the $platform button name', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async =>
            call.method == 'Clipboard.getData' ? {'text': ''} : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('de'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(body: InviteCodeDialog()),
        ),
      );
      await tester.pumpAndSettle();
      if (platform == TargetPlatform.iOS) {
        final control = tester.widget<InvitePasteControl>(
          find.byType(InvitePasteControl),
        );
        expect(control.label, label);
        control.onPaste('');
      } else {
        await tester.tap(find.text(label));
      }
      await tester.pumpAndSettle();
      expect(find.textContaining('tippe dann auf „$label“'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'JOIN2026');
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });
  }

  for (final locale in AppLocalizations.supportedLocales) {
    test('$locale invite page names the real welcome buttons', () {
      final l10n = lookupAppLocalizations(locale);
      expect(
        l10n.invite_landing_public_step_join_description,
        contains(l10n.browse_public_studies),
      );
      expect(
        l10n.invite_landing_manual_steps,
        contains(l10n.invite_code_button),
      );
    });
  }

  testWidgets('Continue turns on when a code follows a leading space', (
    tester,
  ) async {
    await openInviteDialog(tester, lookupInvite: (_) async => (null, null));
    FilledButton continueButton() => tester.widget<FilledButton>(
      find.byKey(const ValueKey('invite_code_continue')),
    );

    await tester.enterText(find.byType(TextFormField), ' ');
    await tester.pump();
    expect(continueButton().onPressed, isNull);
    await tester.enterText(find.byType(TextFormField), ' JOIN2026');
    await tester.pump();
    expect(continueButton().onPressed, isNotNull);
  });

  testWidgets('a cursor move keeps the invite error', (tester) async {
    await openInviteDialog(tester, lookupInvite: (_) async => (null, null));
    await tester.enterText(find.byType(TextFormField), 'unknown');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('invite_code_continue')));
    await tester.pumpAndSettle();
    expect(find.text('Not a valid invite code'), findsOneWidget);

    final field = tester.widget<EditableText>(find.byType(EditableText));
    field.controller.selection = const TextSelection.collapsed(offset: 0);
    await tester.pumpAndSettle();
    expect(find.text('Not a valid invite code'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'unknown2');
    await tester.pumpAndSettle();
    expect(find.text('Not a valid invite code'), findsNothing);
  });

  for (final (message, paste, codes) in [
    for (final paste in [true, false]) ...[
      (
        'Join https://app.studyu.health/invite/STUDY2026.',
        paste,
        ['STUDY2026', 'STUDY2026.'],
      ),
      (
        'https://app.studyu.health/invite/STUDY2026.',
        paste,
        ['STUDY2026.', 'STUDY2026'],
      ),
      ('https://app.studyu.health/invite/STUDY2026', paste, ['STUDY2026']),
    ],
  ]) {
    testWidgets(
      'looks up $codes for "$message", ${paste ? 'pasted' : 'typed'}',
      (tester) async {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async =>
              call.method == 'Clipboard.getData' ? {'text': message} : null,
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        final lookedUp = <String>[];
        await openInviteDialog(
          tester,
          lookupInvite: (code) async {
            lookedUp.add(code);
            return (null, null);
          },
        );
        if (paste) {
          await tester.tap(find.byKey(const ValueKey('invite_code_paste')));
        } else {
          await tester.enterText(find.byType(TextFormField), message);
        }
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('invite_code_continue')));
        await tester.pumpAndSettle();
        expect(lookedUp, codes);
      },
    );
  }

  group('invite question on welcome', () {
    const ios = TargetPlatformVariant({TargetPlatform.iOS});
    const question = 'Were you invited to a study?';

    const storageChannel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );

    setUp(() {
      final stored = <String, String>{};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(storageChannel, (call) async {
            final args = call.arguments as Map;
            final key = args['key'] as String;
            if (call.method == 'write') stored[key] = args['value'] as String;
            return call.method == 'read' ? stored[key] : null;
          });
    });

    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(storageChannel, null),
    );

    Widget welcome(ClipboardInviteHint hint) =>
        WelcomeScreen(key: UniqueKey(), detectClipboardHint: () async => hint);

    testWidgets('asks once when a link was copied', (tester) async {
      await tester.pumpWidget(setup(welcome(ClipboardInviteHint.url)));
      await tester.pumpAndSettle();

      expect(find.text(question), findsOneWidget);
      expect(
        find.text('You copied a link. Tap Paste to join.'),
        findsOneWidget,
      );
      expect(find.text('Enter invite code'), findsNothing);
      expect(await SecureStorage.readBool(inviteQuestionShownKey), isTrue);

      await tester.tap(find.byKey(const ValueKey('invite_code_cancel')));
      await tester.pumpAndSettle();
      expect(find.byType(InviteCodeDialog), findsNothing);

      await tester.tap(find.byKey(const ValueKey('welcome_use_invite_code')));
      await tester.pumpAndSettle();
      expect(find.text('Enter invite code'), findsOneWidget);
      expect(find.text(question), findsNothing);

      var checks = 0;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        setup(
          WelcomeScreen(
            key: UniqueKey(),
            detectClipboardHint: () async {
              checks++;
              return ClipboardInviteHint.url;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(InviteCodeDialog), findsNothing);
      expect(checks, 0);
    }, variant: ios);

    for (final hint in ClipboardInviteHint.values) {
      if (hint == ClipboardInviteHint.url) continue;
      testWidgets('does not ask for a $hint clipboard', (tester) async {
        await tester.pumpWidget(setup(welcome(hint)));
        await tester.pumpAndSettle();

        expect(find.byType(InviteCodeDialog), findsNothing);
        expect(await SecureStorage.readBool(inviteQuestionShownKey), isNull);
      }, variant: ios);
    }

    testWidgets('does not ask or check the clipboard on Android', (
      tester,
    ) async {
      var checks = 0;
      await tester.pumpWidget(
        setup(
          WelcomeScreen(
            detectClipboardHint: () async {
              checks++;
              return ClipboardInviteHint.url;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(InviteCodeDialog), findsNothing);
      expect(checks, 0);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('does not ask while an invite is pending', (tester) async {
      final state = AppState()
        ..setPendingDeepLink(
          study: Study('study-1', 'owner-1')..title = 'Study',
          inviteCode: 'invite-1',
        );
      await tester.pumpWidget(
        setup(welcome(ClipboardInviteHint.url), appState: state),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('invite_dialog_accept')), findsOne);
      expect(find.byType(InviteCodeDialog), findsNothing);
    }, variant: ios);

    testWidgets('does not ask after the person opened another page', (
      tester,
    ) async {
      final hint = Completer<ClipboardInviteHint>();
      await tester.pumpWidget(
        setup(WelcomeScreen(detectClipboardHint: () => hint.future)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('welcome_get_started')));
      await tester.pumpAndSettle();
      hint.complete(ClipboardInviteHint.url);
      await tester.pumpAndSettle();

      expect(find.byType(InviteCodeDialog), findsNothing);
      expect(await SecureStorage.readBool(inviteQuestionShownKey), isNull);
    }, variant: ios);
  });

  testWidgets('invite action opens invite code dialog over welcome', (
    tester,
  ) async {
    await tester.pumpWidget(setup(const WelcomeScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('welcome_use_invite_code')));
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(InviteCodeDialog), findsOneWidget);
    expect(find.text('Enter invite code'), findsOneWidget);
    expect(
      find.text(
        'Enter or paste the invite code or link shared by your study team.',
      ),
      findsOneWidget,
    );
    expect(find.byType(TermsScreen), findsNothing);
  });

  test('dismissed active-study warning continues to the dashboard', () {
    expect(activeStudyDeepLinkRoute(null), '/${RouteNames.dashboard}');
  });

  test('restore account route is registered by name', () {
    final router = createAppRouter(queryParameters: const {});

    expect(router.namedLocation(RouteNames.restoreAccount), '/restoreAccount');
  });

  test('standalone startup navigates without sending a preview status', () {
    final events = <String>[];
    finishMissingSubjectStartup(
      isPreview: false,
      route: '/${RouteNames.onboarding}',
      postPreviewStatus: ({required status}) => events.add(status),
      go: events.add,
    );
    expect(events, ['/${RouteNames.onboarding}']);
  });

  test('preview startup sends loaded before navigating to study terms', () {
    final events = <String>[];
    finishMissingSubjectStartup(
      isPreview: true,
      route: '/${RouteNames.terms}',
      postPreviewStatus: ({required status}) => events.add(status),
      go: events.add,
    );
    expect(events, ['loaded', '/${RouteNames.terms}']);
  });

  test('opens welcome screen when tour is completed without preview', () {
    expect(
      initialRouteForMissingSubjectRoute(
        isPreview: false,
        isDebugMode: false,
        onBoarded: true,
      ),
      '/${RouteNames.welcome}',
    );
  });

  test('opens onboarding when tour is not completed', () {
    expect(
      initialRouteForMissingSubjectRoute(
        isPreview: false,
        isDebugMode: false,
        onBoarded: false,
      ),
      '/${RouteNames.onboarding}',
    );
  });

  test('keeps designer preview on study terms', () {
    expect(
      initialRouteForMissingSubjectRoute(
        isPreview: true,
        isDebugMode: false,
        onBoarded: false,
      ),
      '/${RouteNames.terms}',
    );
  });

  test('dashboard showcase waits until next-day study has started', () {
    final now = DateTime(2026, 7, 10, 12);

    expect(
      isDashboardShowcaseEligible(
        startedAt: DateTime(2026, 7, 11),
        now: now,
        isPreview: false,
        checkStarted: false,
      ),
      isFalse,
    );
    expect(
      isDashboardShowcaseEligible(
        startedAt: DateTime(2026, 7, 10),
        now: now,
        isPreview: false,
        checkStarted: false,
      ),
      isTrue,
    );
    expect(shouldMarkDashboardShowcaseCompleted(wasStarted: false), isFalse);
    expect(shouldMarkDashboardShowcaseCompleted(wasStarted: true), isTrue);
  });

  test('skips onboarding in debug mode', () {
    expect(
      initialRouteForMissingSubjectRoute(
        isPreview: false,
        isDebugMode: true,
        onBoarded: false,
      ),
      '/${RouteNames.welcome}',
    );
  });

  testWidgets('welcome keeps debug controls out of the entry hub', (
    tester,
  ) async {
    await tester.pumpWidget(setup(const WelcomeScreen()));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('welcome_debug_onboarding')),
      findsNothing,
    );
  });

  testWidgets('terms back falls back to welcome without previous screen', (
    tester,
  ) async {
    await tester.pumpWidget(setup(const TermsScreen()));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('terms_back')));
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeScreen), findsOneWidget);
  });

  testWidgets('terms back preserves pending invite state', (tester) async {
    final study = Study('study-1', 'owner-1')..title = 'Study';
    final appState = AppState()
      ..setPendingDeepLink(study: study, inviteCode: 'invite-1');
    const overview = Text('Study overview');
    await tester.pumpWidget(setup(overview, appState: appState));
    await tester.pumpAndSettle();

    GoRouter.of(tester.element(find.byWidget(overview)))
        .push('/${RouteNames.terms}');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('terms_back')));
    await tester.pumpAndSettle();

    expect(appState.hasPendingDeepLink, isTrue);
    expect(appState.selectedStudy, same(study));
  });

  testWidgets('about get started opens study selection', (tester) async {
    await tester.pumpWidget(setup(const WelcomeScreen()));
    await tester.pumpAndSettle();

    final about = find.byKey(const ValueKey('welcome_about'));
    await tester.ensureVisible(about);
    await tester.tap(about);
    await tester.pumpAndSettle();
    expect(find.byType(AboutScreen), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(0, -10000));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Get started'));
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('study_selection_test_screen')),
      findsOneWidget,
    );
    expect(find.byType(TermsScreen), findsNothing);
    expect(find.byType(AboutScreen), findsNothing);
  });
}

class _TestAppLanguage() extends ChangeNotifier implements AppLanguage {
  Locale? _locale = const Locale('en');

  @override
  Locale? get appLocal => _locale;

  @override
  List<Locale> get supportedLocales => AppLocalizations.supportedLocales;

  @override
  Future<void> changeLanguage(Locale? locale) async {
    _locale = locale;
    notifyListeners();
  }

  @override
  Future<void> fetchLocale() async {}

  @override
  Future<void> synchronizeWithServer() async {}
}
