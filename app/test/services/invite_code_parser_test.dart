import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/services/invite_code_parser.dart';

void main() {
  group('explicit paste', () {
    test('accepts supported links and preserves code case', () {
      for (final input in [
        '  AbC-123  ',
        'https://app.studyu.health/invite/AbC-123?source=email',
        'studyu-app://invite/AbC-123',
        'studyu-app:///invite/AbC-123',
      ]) {
        expect(inviteCodeFromPaste(input), 'AbC-123');
      }
      expect(
        inviteCodeFromPaste('https://app.studyu.health/invite/a%252Fb'),
        'a%2Fb',
      );
    });
    test('accepts custom codes without a character allowlist', () {
      for (final code in [
        'study.2026',
        'study:2026',
        'study+2026',
        'study/2026#part%25',
        'AbC?xyz=123',
        'Studie Grüße',
        'Some unrelated text',
      ]) {
        expect(inviteCodeFromPaste('  $code  '), code, reason: code);
        expect(
          inviteCodeFromPaste(
            'https://app.studyu.health/invite/${Uri.encodeComponent(code)}',
          ),
          code,
          reason: code,
        );
      }
    });

    test('rejects unrelated URLs, malformed links and empty input', () {
      for (final input in [
        '',
        ' ',
        'https://example.com/invite/code',
        'https://app.studyu.health/study/code',
        'https://app.studyu.health/invite/',
        'https://app.studyu.health/invite/a/b',
        'https://user@app.studyu.health/invite/code',
        'studyu-app://invite/%E0%A4%A',
        'studyu-app://invite/%20',
        'javascript:alert(1)',
        '//example.com/invite/code',
      ]) {
        expect(inviteCodeFromPaste(input), isNull, reason: input);
      }
    });
  });
  test('keeps a raw invite code and trims surrounding whitespace', () {
    expect(inviteCodeFromScan('  AbC-123  '), 'AbC-123');
  });

  test('extracts a code from the StudyU web invite URL', () {
    expect(
      inviteCodeFromScan('https://app.studyu.health/invite/AbC-123?source=qr'),
      'AbC-123',
    );
  });

  test('extracts a code from the StudyU app invite URL', () {
    expect(inviteCodeFromScan('studyu-app://invite/AbC-123'), 'AbC-123');
  });

  test('extracts a code from the StudyU app invite URL with an empty host', () {
    expect(inviteCodeFromScan('studyu-app:///invite/AbC-123'), 'AbC-123');
  });

  test('decodes reserved characters exactly once', () {
    const expected = 'abc/xyz#part%value';
    expect(
      inviteCodeFromScan(
        'https://app.studyu.health/invite/abc%2Fxyz%23part%25value',
      ),
      expected,
    );
    expect(
      inviteCodeFromScan('studyu-app://invite/abc%2Fxyz%23part%25value'),
      expected,
    );
  });

  test(
    'keeps the original scan string when encoded invite code is malformed',
    () {
      const malformedCodeUrl = 'studyu-app://invite/%E0%A4%A';
      expect(inviteCodeFromScan(malformedCodeUrl), malformedCodeUrl);
    },
  );

  test('rejects an empty scan result', () {
    expect(inviteCodeFromScan('  '), isNull);
  });
}
