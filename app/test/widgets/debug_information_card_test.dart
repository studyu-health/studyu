import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/widgets/debug_information_card.dart';

void main() {
  Future<void> checkFailure(WidgetTester tester, Exception error) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        throw error;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const Dialog(
                  child: DebugInformationCard(
                    information: 'report',
                    canCopy: true,
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Copy all'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text(
          lookupAppLocalizations(const Locale('en')).copy_failed,
        ),
      ),
      findsOneWidget,
    );
  }

  testWidgets('shows a platform error inside the dialog', (tester) async {
    await checkFailure(tester, PlatformException(code: 'copy_fail'));
  });

  testWidgets('reports a missing clipboard handler', (tester) async {
    await checkFailure(tester, MissingPluginException());
  });
}
