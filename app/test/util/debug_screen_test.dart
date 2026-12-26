import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/util/debug_screen.dart';
import 'package:studyu_app/util/notifications.dart';
import 'package:studyu_core/core.dart';

void main() {
  for (final blinded in <bool?>[true, false, null]) {
    testWidgets(
      'dialog and email guard task titles when blinding is $blinded',
      (tester) async {
        final state = AppState();
        if (blinded != null) {
          final study = Study('study', 'owner')
            ..schedule.blindInterventions = blinded;
          state.activeSubject = StudySubject('subject', study.id, 'user', [])
            ..study = study;
        }
        PackageInfo.setMockInitialValues(
          appName: 'StudyU',
          packageName: 'health.studyu.app',
          version: '1',
          buildNumber: '1',
          buildSignature: '',
        );
        final messenger = tester.binding.defaultBinaryMessenger;
        const permissions = MethodChannel(
          'flutter.baseflow.com/permissions/methods',
        );
        const storage = MethodChannel(
          'plugins.it_nomads.com/flutter_secure_storage',
        );
        const launcher = MethodChannel('plugins.flutter.io/url_launcher');
        String? email;
        messenger.setMockMethodCallHandler(
          permissions,
          (call) async => {for (final id in call.arguments as List) id: 1},
        );
        messenger.setMockMethodCallHandler(storage, (call) async => null);
        messenger.setMockMethodCallHandler(launcher, (call) async {
          if (call.method != 'launch') return null;
          final url = (call.arguments as Map)['url'] as String;
          email = Uri.parse(url).queryParameters['body'];
          return true;
        });
        final previous = StudyNotifications.scheduledNotificationsDebug;
        addTearDown(() {
          StudyNotifications.scheduledNotificationsDebug = previous;
          for (final channel in [permissions, storage, launcher]) {
            messenger.setMockMethodCallHandler(channel, null);
          }
        });
        StudyNotifications.scheduledNotificationsDebug = 'Drink coffee';
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: state,
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => DebugScreen.showDebugScreen(
                    context,
                    getContact: () async =>
                        Contact()..email = 'test@example.org',
                  ),
                  child: const Text('Debug'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Debug'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.text('Drink coffee'),
          blinded == false ? findsOneWidget : findsNothing,
        );
        StudyNotifications.scheduledNotificationsDebug = 'Drink tea';
        await tester.tap(find.text('Send debug information via email'));
        await tester.pumpAndSettle();
        expect(email, contains('Version:'));
        expect(email, isNot(contains('Drink coffee')));
        expect(
          email,
          blinded == false
              ? contains('Drink tea')
              : isNot(contains('Drink tea')),
        );
      },
    );
  }
}
