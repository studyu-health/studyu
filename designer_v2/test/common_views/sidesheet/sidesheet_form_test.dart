@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_designer_v2/common_views/sidesheet/sidesheet_form.dart';
import 'package:studyu_designer_v2/features/design/enrollment/consent_item_form_controller.dart';
import 'package:studyu_designer_v2/features/forms/unsaved_changes_dialog.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

void main() {
  setUpAll(() {
    AppTranslation.setForTesting(AppLocalizationsEn());
  });

  final cancelButton = find.byKey(const ValueKey('form_cancel_button'));
  final underlyingPage = find.text('Underlying page');
  final discardDialog = find.byType(UnsavedChangesDialog);

  /// Opens a side sheet on top of a page that itself can be popped.
  Future<ConsentItemFormViewModel> openSideSheet(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final formViewModel = ConsentItemFormViewModel();
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('Root page'))),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Underlying page')),
          ),
        );
    await tester.pumpAndSettle();
    showFormSideSheet<ConsentItemFormViewModel>(
      context: tester.element(underlyingPage),
      formViewModel: formViewModel,
      formViewBuilder: (_) => const SizedBox(),
      width: 1000, // The test font is wider than the real one
    );
    await tester.pumpAndSettle();
    expect(cancelButton, findsOneWidget);
    return formViewModel;
  }

  final dismissals = <String, Future<void> Function(WidgetTester)>{
    'Cancel': (tester) => tester.tap(cancelButton),
    'an outside click': (tester) => tester.tapAt(const Offset(1300, 400)),
    'Escape': (tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    },
  };

  for (final MapEntry(key: name, value: dismiss) in dismissals.entries) {
    testWidgets('$name closes a clean side sheet', (tester) async {
      await openSideSheet(tester);

      await dismiss(tester);
      await tester.pumpAndSettle();

      expect(cancelButton, findsNothing);
      expect(discardDialog, findsNothing);
      expect(underlyingPage, findsOneWidget);
    });

    testWidgets('repeating $name keeps the underlying page', (tester) async {
      await openSideSheet(tester);

      await dismiss(tester);
      // The second attempt arrives after the first is handled, but before the
      // next frame, as in a browser
      await tester.idle();
      await dismiss(tester);
      await tester.pumpAndSettle();

      expect(cancelButton, findsNothing);
      expect(underlyingPage, findsOneWidget);
    });

    testWidgets('$name asks once before it discards changes', (tester) async {
      final formViewModel = await openSideSheet(tester);
      formViewModel.titleControl.value = 'Unsaved title';
      await tester.pumpAndSettle();

      await dismiss(tester);
      await tester.pumpAndSettle();

      expect(discardDialog, findsOneWidget);

      await tester.tap(find.text('Discard changes'));
      await tester.pumpAndSettle();

      expect(cancelButton, findsNothing);
      expect(underlyingPage, findsOneWidget);
    });
  }
}
