import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hosted recovery email template matches the Supabase template', () {
    final hosted = File('web/email/password-recovery.html').readAsStringSync();
    final source = File('../supabase/templates/password-recovery.html')
        .readAsStringSync();

    expect(hosted, source);
    expect(hosted, contains('/reset_password?token_hash={{ .TokenHash }}'));
    expect(hosted, isNot(contains('{{ .ConfirmationURL }}')));
    expect(hosted, contains('<html lang="en">'));
    expect(hosted, isNot(contains('Passwort')));
    expect(hosted, isNot(contains('HPI')));
  });
}
