import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/screens/app_onboarding/app_error_screen.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';

void main() {
  testWidgets('contacts the study team from the error screen', (tester) async {
    final study = Study('study-1', 'researcher-1')
      ..contact.email = 'researcher@example.org';
    final subject = StudySubject('subject-1', study.id, 'user-1', const [])
      ..study = study;
    final secureValues = <String, String>{
      cacheSubjectKey: jsonEncode(subject.toFullJson()),
      'selected_study_object_id': subject.id,
      'user_email': 'participant@example.org',
    };
    const secureStorageChannel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      secureStorageChannel,
      (call) async {
        final arguments = call.arguments as Map<Object?, Object?>;
        final key = arguments['key'] as String?;
        return switch (call.method) {
          'containsKey' => secureValues.containsKey(key),
          'read' => secureValues[key],
          _ => null,
        };
      },
    );

    String? launchedUrl;
    const urlLauncherChannel = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      urlLauncherChannel,
      (call) async {
        if (call.method == 'launch') {
          launchedUrl =
              (call.arguments as Map<Object?, Object?>)['url']! as String;
          return true;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        secureStorageChannel,
        null,
      );
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        urlLauncherChannel,
        null,
      );
    });

    await tester.pumpWidget(
      const MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        locale: Locale('en'),
        home: AppErrorScreen(selectedSubjectId: 'subject-1'),
      ),
    );
    await tester.pumpAndSettle();

    // Loading Error shows the cached report only.
    expect(find.textContaining('Cached User Data Debug Info'), findsOneWidget);
    expect(find.textContaining('Secure storage'), findsNothing);
    expect(find.text('Copy all'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Contact study team'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Contact study team'));
    await tester.pumpAndSettle();

    final emailUri = Uri.parse(launchedUrl!);
    expect(emailUri.path, 'researcher@example.org');
    final body = emailUri.queryParameters['body'];
    expect(body, contains('User Email: EXISTS'));
    expect(body, isNot(contains('participant@example.org')));
  });

  testWidgets(
    'copies cached diagnostics and the storage report from Study unavailable',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      const storageChannel = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      const androidStorageChannel = MethodChannel(
        'health.studyu.app/secure_storage_diagnostics',
      );
      String? clipboard;
      messenger.setMockMethodCallHandler(storageChannel, (call) async {
        expect(call.method, 'containsKey');
        return (call.arguments as Map)['key'] == userEmailKey;
      });
      messenger.setMockMethodCallHandler(androidStorageChannel, (call) async {
        expect(call.method, 'readKeys');
        return [userEmailKey, 'onboarded'];
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(storageChannel, null);
        messenger.setMockMethodCallHandler(androidStorageChannel, null);
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.pumpWidget(
        const MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          locale: Locale('en'),
          home: AppErrorScreen(reason: AppErrorReason.deletedStudy),
        ),
      );
      await tester.pumpAndSettle();

      final report = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .data;
      expect(report, contains('Cached User Data Debug Info'));
      expect(report, contains('User Email: EXISTS'));
      expect(report, contains('Secure storage (2 entries)'));
      expect(report, contains('user_password: MISSING'));
      expect(report, contains('onboarded'));

      final copy = find.text('Copy all');
      await tester.ensureVisible(copy);
      await tester.tap(copy);
      await tester.pumpAndSettle();

      expect(clipboard, report);
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );
}
