import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/services/invite_code_parser.dart';

void main() {
  tearDown(() {
    debugInviteAppUrlOverride = null;
  });

  group('explicit paste', () {
    test('accepts supported links and preserves code case', () {
      for (final input in [
        '  AbC-123  ',
        'https://app.studyu.health/invite/AbC-123?source=email',
        'https://app.studyu.health/invite/AbC-123/',
        'https://app.studyu.health/invite/AbC-123/?source=email',
        'https://app.dev.studyu.health/invite/AbC-123',
        'studyu-app://invite/AbC-123',
        'studyu-app://invite/AbC-123/',
        'studyu-app:///invite/AbC-123',
        'studyu-app:///invite/AbC-123/',
      ]) {
        expect(inviteCodeFromPaste(input), 'AbC-123', reason: input);
      }
      expect(
        inviteCodeFromPaste('https://app.studyu.health/invite/a%252Fb'),
        'a%2Fb',
      );
    });

    test('accepts localhost and 127.0.0.1 alias when env is local', () {
      debugInviteAppUrlOverride = 'http://localhost:8097';
      expect(
        inviteCodeFromPaste('http://127.0.0.1:8097/invite/JOIN2026'),
        'JOIN2026',
      );
      debugInviteAppUrlOverride = 'http://127.0.0.1:8097';
      expect(
        inviteCodeFromPaste('http://localhost:8097/invite/JOIN2026/'),
        'JOIN2026',
      );
    });

    test('extracts StudyU invite links from copied messages', () {
      for (final message in [
        'Hi! Join our study: https://app.studyu.health/invite/JOIN2026.',
        'Open (https://app.studyu.health/invite/JOIN2026/) to participate!',
        'Hello\nUse this link:\nhttps://app.dev.studyu.health/invite/JOIN2026,\nthanks!',
        'Tap studyu-app://invite/JOIN2026; see you there.',
        'Join “https://app.studyu.health/invite/JOIN2026”',
        'Nimm teil: „https://app.studyu.health/invite/JOIN2026“.',
        'Join «https://app.studyu.health/invite/JOIN2026» today',
        'Join **https://app.studyu.health/invite/JOIN2026**',
        'Join `https://app.studyu.health/invite/JOIN2026`',
      ]) {
        expect(inviteCodeFromPaste(message), 'JOIN2026', reason: message);
        expect(inviteCodeFromScan(message), 'JOIN2026', reason: message);
      }
    });

    test('extracts a wrapped StudyU link without spaces', () {
      for (final input in [
        '(https://app.studyu.health/invite/JOIN2026)',
        '<https://app.studyu.health/invite/JOIN2026>',
        '"studyu-app://invite/JOIN2026"',
        'Link:https://app.studyu.health/invite/JOIN2026',
      ]) {
        expect(inviteCodeFromPaste(input), 'JOIN2026', reason: input);
        expect(inviteCodeFromScan(input), 'JOIN2026', reason: input);
      }
      expect(inviteCodeFromPaste('(https://example.com/invite/a)'), isNull);
    });

    test('accepts plain codes that only look like a link', () {
      for (final code in ['http:2026', 'https:2026', '//study2026']) {
        expect(inviteCodeFromPaste(code), code, reason: code);
      }
    });

    test('offers a second code when punctuation follows the link', () {
      const link = 'https://app.studyu.health/invite/STUDY2026.';
      expect(inviteCodeFromPaste('Join $link'), 'STUDY2026');
      expect(otherInviteCode('Join $link', 'STUDY2026'), 'STUDY2026.');
      expect(inviteCodeFromPaste(link), 'STUDY2026.');
      expect(otherInviteCode(link, 'STUDY2026.'), 'STUDY2026');
      for (final input in [
        'Join https://app.studyu.health/invite/STUDY2026 now',
        'STUDY2026.',
        'Join https://example.com/invite/STUDY2026.',
      ]) {
        expect(otherInviteCode(input, 'STUDY2026'), isNull, reason: input);
      }
    });

    test('rejects copied messages that contain only unrelated URLs', () {
      for (final message in [
        'Check this out: https://example.com/invite/JOIN2026.',
        'Open https://app.studyu.health/study/study-1 today.',
        'Broken link https://app.studyu.health/invite/',
      ]) {
        expect(inviteCodeFromPaste(message), isNull, reason: message);
      }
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

    test(
      'rejects unrelated URLs, schemes, malformed links and empty input',
      () {
        for (final input in [
          '',
          ' ',
          'https://example.com/invite/code',
          'https://app.studyu.health/study/code',
          'https://app.studyu.health/invite/',
          'https://app.studyu.health/invite/a/b',
          'https://app.studyu.health/invite/a/b/',
          'https://app.studyu.health/invite/JOIN2026//',
          'https://user@app.studyu.health/invite/code',
          'studyu-app://invite/',
          'studyu-app://invite/a/b',
          'studyu-app://invite/%E0%A4%A',
          'studyu-app://invite/%20',
          'javascript:alert(1)',
          'mailto:user@example.com',
          'tel:+4912345678',
          'sms:+4912345678',
          'ftp://example.com/file',
          'file:///etc/passwd',
          'data:text/plain;base64,SGVsbG8=',
          'studyu://invite/code',
          '//example.com/invite/code',
        ]) {
          expect(inviteCodeFromPaste(input), isNull, reason: input);
        }
      },
    );
  });

  test('keeps a raw invite code and trims surrounding whitespace', () {
    expect(inviteCodeFromScan('  AbC-123  '), 'AbC-123');
  });

  test('extracts a code from the StudyU web invite URL', () {
    expect(
      inviteCodeFromScan('https://app.studyu.health/invite/AbC-123?source=qr'),
      'AbC-123',
    );
    expect(
      inviteCodeFromScan('https://app.studyu.health/invite/AbC-123/'),
      'AbC-123',
    );
  });

  test('extracts a code from the StudyU app invite URL', () {
    expect(inviteCodeFromScan('studyu-app://invite/AbC-123'), 'AbC-123');
    expect(inviteCodeFromScan('studyu-app://invite/AbC-123/'), 'AbC-123');
  });

  test('extracts a code from the StudyU app invite URL with an empty host', () {
    expect(inviteCodeFromScan('studyu-app:///invite/AbC-123'), 'AbC-123');
    expect(inviteCodeFromScan('studyu-app:///invite/AbC-123/'), 'AbC-123');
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
    expect(inviteCodeFromScan('https://app.studyu.health/invite/'), isNull);
    expect(inviteCodeFromScan('studyu-app://invite/'), isNull);
  });
}
