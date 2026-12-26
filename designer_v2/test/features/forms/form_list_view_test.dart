import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_designer_v2/features/forms/form_list_view.dart';

void main() {
  for (final reorderable in [false, true]) {
    testWidgets(
      'each item is a button named by its title (reorderable: $reorderable)',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final selected = <String>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: FormListView<String>(
                  control: FormArray<String>([]),
                  items: const ['Intervention 1', 'Intervention 2'],
                  onSelectItem: selected.add,
                  getActionsAt: (_, _) => const [],
                  onNewItemLabel: 'Add',
                  rowTitle: (item) => item,
                  rowPrefix: (_, _, index) => Text('AB'[index]),
                  reorderable: reorderable,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final button = find.semantics.byPredicate((node) {
          final data = node.getSemanticsData();
          return data.label == 'Intervention 1' &&
              data.flagsCollection.isButton &&
              data.hasAction(SemanticsAction.tap);
        });
        expect(button, findsOneWidget);
        tester.semantics.tap(button);
        expect(selected, ['Intervention 1']);
        semantics.dispose();
      },
    );
  }
}
