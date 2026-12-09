import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_designer_v2/utils/debouncer.dart';

void main() {
  testWidgets('separate editors do not cancel each other’s autosave', (
    tester,
  ) async {
    final titleSaver = Debouncer(milliseconds: 100, leading: false);
    final optionsSaver = Debouncer(milliseconds: 100, leading: false);
    addTearDown(titleSaver.dispose);
    addTearDown(optionsSaver.dispose);
    final saves = <String>[];

    titleSaver(callback: () => saves.add('title'));
    await tester.pump(const Duration(milliseconds: 50));
    optionsSaver(callback: () => saves.add('option'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(saves, ['title']);
    await tester.pump(const Duration(milliseconds: 50));
    expect(saves, ['title', 'option']);
  });
}
