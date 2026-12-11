import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/widgets/secure_storage_debug_card.dart';

const storageChannel = MethodChannel(
  'plugins.it_nomads.com/flutter_secure_storage',
);
const androidStorageChannel = MethodChannel(
  'health.studyu.app/secure_storage_diagnostics',
);

Future<void> showCard(WidgetTester tester) async {
  await tester.pumpWidget(
    const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: Locale('en'),
      home: Scaffold(body: SecureStorageDebugCard()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'copies the displayed report without values or private key names',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      final storageCalls = <String>[];
      String? clipboard;
      messenger.setMockMethodCallHandler(storageChannel, (call) async {
        storageCalls.add(call.method);
        return {
          'user_email': 'participant@example.org',
          'cache_subject': 'private progress data',
          'SUPABASE_PERSIST_SESSION_KEY': 'private refresh token',
          'date_format_dirty_user-1': 'true',
          'recovery_phrase_pending_subject-1': 'true',
          'unknown-participant@example.org': 'private value',
        };
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(storageChannel, null);
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await showCard(tester);

      final report = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .data;
      expect(report, '''
Secure storage (6 entries)
SUPABASE_PERSIST_SESSION_KEY: PRESENT
user_email: PRESENT
user_password: MISSING
selected_study_object_id: MISSING
cache_subject: PRESENT
[Unrecognized key]
date_format_dirty_[redacted]
recovery_phrase_pending_[redacted]''');

      await tester.tap(find.text('Copy all'));
      await tester.pumpAndSettle();

      expect(clipboard, report);
      expect(storageCalls, ['readAll']);
      expect(find.text('All information copied to clipboard.'), findsOneWidget);
    },
    variant: const TargetPlatformVariant({TargetPlatform.iOS}),
  );

  testWidgets(
    'reports Android diagnostic read errors without retrying the regular store',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(androidStorageChannel, (call) {
        calls.add(call.method);
        throw PlatformException(code: 'read_failed', message: 'private error');
      });
      messenger.setMockMethodCallHandler(storageChannel, (call) async {
        calls.add(call.method);
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(androidStorageChannel, null);
        messenger.setMockMethodCallHandler(storageChannel, null);
      });

      await showCard(tester);

      expect(calls, ['readKeys']);
      expect(find.text('Could not read secure storage.'), findsOneWidget);
      expect(find.textContaining('private error'), findsNothing);
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );

  testWidgets(
    'keeps the Android report selectable when the clipboard is unavailable',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(androidStorageChannel, (_) async {
        return ['user_password'];
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          throw PlatformException(code: 'copy_fail');
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(androidStorageChannel, null);
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await showCard(tester);
      await tester.tap(find.text('Copy all'));
      await tester.pumpAndSettle();

      expect(find.textContaining('user_password: PRESENT'), findsOneWidget);
      expect(
        find.text('Could not copy. Select the text to copy it manually.'),
        findsOneWidget,
      );
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );
}
