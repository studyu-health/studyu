import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  SemanticsHandle? handle;

  tearDown(() {
    handle?.dispose();
    handle = null;
  });

  test('is off by default when STUDYU_SEMANTICS is not defined', () {
    expect(kStudyuSemantics, isFalse);
  });

  test('turns semantics on when requested', () {
    handle = ensureSemanticsIfRequested(enabled: true);

    expect(handle, isNotNull);
    expect(SemanticsBinding.instance.semanticsEnabled, isTrue);
  });

  test('leaves semantics off without the flag', () {
    handle = ensureSemanticsIfRequested();

    expect(handle, isNull);
    expect(SemanticsBinding.instance.semanticsEnabled, isFalse);
  });
}
