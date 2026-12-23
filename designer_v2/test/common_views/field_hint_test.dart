import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_designer_v2/common_views/field_hint.dart';

import '../utils/designer_test_theme.dart';

void main() {
  testWidgets('FieldHint looks like hintText and is not in the field name', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: designerTestTheme(),
        home: const Scaffold(
          body: Column(
            children: [
              TextField(decoration: InputDecoration(hintText: 'builtin')),
              TextField(decoration: InputDecoration(hint: FieldHint('custom'))),
            ],
          ),
        ),
      ),
    );

    TextStyle? styleOf(String text) =>
        tester.renderObject<RenderParagraph>(find.text(text)).text.style;
    expect(styleOf('custom'), styleOf('builtin'));
    expect(
      tester.getSemantics(find.byType(EditableText).last),
      isSemantics(label: '', isTextField: true),
    );
    semantics.dispose();
  });

  for (final maxLines in [1, 3]) {
    testWidgets('a long FieldHint is as high as hintText in $maxLines lines', (
      tester,
    ) async {
      final text = 'long hint ' * 40;
      Widget field(InputDecoration decoration) => SizedBox(
        width: 200,
        child: TextField(maxLines: maxLines, decoration: decoration),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: designerTestTheme(),
          home: Scaffold(
            body: Column(
              children: [
                field(InputDecoration(hintText: text)),
                field(InputDecoration(hint: FieldHint(text))),
              ],
            ),
          ),
        ),
      );

      final fields = find.byType(TextField);
      expect(tester.getSize(fields.last), tester.getSize(fields.first));
      final hints = tester
          .renderObjectList<RenderParagraph>(find.text(text))
          .toList();
      expect(hints.last.maxLines, hints.first.maxLines);
      expect(hints.last.overflow, hints.first.overflow);
    });
  }
}
