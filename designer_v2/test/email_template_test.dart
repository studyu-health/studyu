import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hosted recovery email template matches the Supabase template', () {
    final hosted = File('web/email/password-recovery.html').readAsStringSync();
    final source = File('../supabase/templates/password-recovery.html')
        .readAsStringSync();

    expect(hosted, source);
    expect(hosted, contains('href="{{ .ConfirmationURL }}"'));
    expect(hosted, contains('<html lang="{{ \$locale }}">'));
    expect(hosted, contains('Neues Passwort wählen'));
    expect(hosted, contains('새 비밀번호 설정'));
    expect(hosted, isNot(contains('HPI')));
  });
}
