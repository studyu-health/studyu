import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_designer_v2/utils/validation.dart';

void main() {
  for (final number in [
    '112',
    '0123456789',
    '+491112221122',
    '+49 (0)331 5509-0',
    '(+49) 331 / 55 09 - 0',
    '(555) 555-0100 ext. 12',
    '555.555.0100 x12',
    ' 02-312-3456 ',
    '+49 331 5509-0 EXT. 12',
    '555-0100 Extension 12',
    '0331 5509 Durchwahl 12',
    '0331 5509 DW 12',
    '02-312-3456 내선 123',
    '0331 5509–0',
    '0331 5509—0',
    // The rule is not strict on purpose
    '2026-01-01',
  ]) {
    test('phone pattern accepts "$number"', () {
      expect(Patterns.phone.hasMatch(number), isTrue);
    });
  }

  for (final number in [
    '12',
    '+',
    'n/a',
    'not a phone number',
    'someone@example.com',
    '0331 5509 abc',
    '49+331 5509',
    '0331 5509 ext.',
  ]) {
    test('phone pattern refuses "$number"', () {
      expect(Patterns.phone.hasMatch(number), isFalse);
    });
  }
}
