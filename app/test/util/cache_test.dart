import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/util/cache.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';

const storageChannel = MethodChannel(
  'plugins.it_nomads.com/flutter_secure_storage',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(storageChannel, null));

  test('hides values and errors of an unreadable cached subject', () async {
    final values = {
      'user_email': 'participant@example.org',
      cacheSubjectKey: '{"private-subject-data"',
    };
    messenger.setMockMethodCallHandler(storageChannel, (call) async {
      final key = (call.arguments as Map)['key'] as String?;
      return switch (call.method) {
        'containsKey' => values.containsKey(key),
        'read' => values[key],
        _ => null,
      };
    });

    final info = await Cache.getCachedUserData();

    expect(info, contains('User Email: EXISTS'));
    expect(info, contains('Cache Subject: EXISTS (data present)'));
    expect(info, contains('  - Could not load cached subject'));
    expect(info, isNot(contains('participant@example.org')));
    expect(info, isNot(contains('private-subject-data')));
    expect(info, isNot(contains('FormatException')));
  });

  test('hides the error when secure storage cannot be read', () async {
    messenger.setMockMethodCallHandler(storageChannel, (_) {
      throw PlatformException(code: 'failed', message: 'private failure');
    });

    final info = await Cache.getCachedUserData();

    expect(info, contains('Could not read cached data'));
    expect(info, isNot(contains('private failure')));
    expect(info, isNot(contains('PlatformException')));
  });
}
