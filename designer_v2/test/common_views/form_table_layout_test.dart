import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_designer_v2/common_views/form_table_layout.dart';

Rect _globalSemanticsRect(WidgetTester tester, String label) {
  final transform = Matrix4.identity();
  final chain = <SemanticsNode>[];
  for (
    SemanticsNode? node = tester.getSemantics(find.bySemanticsLabel(label));
    node != null;
    node = node.parent
  ) {
    chain.insert(0, node);
  }
  for (final node in chain) {
    if (node.transform != null) transform.multiply(node.transform!);
  }
  final rect = MatrixUtils.transformRect(transform, chain.last.rect);
  final ratio = tester.view.devicePixelRatio;
  return Rect.fromLTRB(
    rect.left / ratio,
    rect.top / ratio,
    rect.right / ratio,
    rect.bottom / ratio,
  );
}

void main() {
  // https://github.com/flutter/flutter/issues/194546
  testWidgets('input semantics stay on the input in a wide second column', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FormTableLayout(
            rows: [
              FormTableRow(
                label: 'Study title',
                input: Semantics(
                  label: 'title input',
                  child: const TextField(),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final semanticsRect = _globalSemanticsRect(tester, 'title input');
    final layoutRect = tester.getRect(find.byType(TextField));

    expect(semanticsRect.left, moreOrLessEquals(layoutRect.left, epsilon: 1));
    expect(semanticsRect.top, moreOrLessEquals(layoutRect.top, epsilon: 1));

    handle.dispose();
  });

  testWidgets('a field does not cover the button next to it', (tester) async {
    final handle = tester.ensureSemantics();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FormTableLayout(
            rows: [
              FormTableRow(
                label: 'Study title',
                input: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        label: 'title input',
                        child: const TextField(),
                      ),
                    ),
                    TextButton(onPressed: () {}, child: const Text('Icon')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(
      _globalSemanticsRect(tester, 'title input').right,
      moreOrLessEquals(
        tester.getRect(find.byType(TextField)).right,
        epsilon: 1,
      ),
    );

    handle.dispose();
  });

  // A table cell has no tap action on web, so an input must not merge into it.
  for (final layout in FormTableRowLayout.values) {
    testWidgets('a dropdown stays a control of its own in a $layout row', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FormTableLayout(
              rowLayout: layout,
              rows: [
                FormTableRow(
                  label: 'Date format',
                  input: DropdownButton<int>(
                    value: 1,
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('System')),
                    ],
                    onChanged: (_) {},
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      final node = tester.getSemantics(find.byType(DropdownButton<int>));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      expect(node.role, isNot(SemanticsRole.cell));

      handle.dispose();
    });
  }
}
