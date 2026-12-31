import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';

void main() {
  test('deleting local user data also deletes the recovery attempt', () async {
    FlutterSecureStorage.setMockInitialValues({
      participantRecoveryAttemptKey: 'saved attempt',
    });

    await deleteLocalData();

    expect(await SecureStorage.read(participantRecoveryAttemptKey), isNull);
  });
}
