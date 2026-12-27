import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/util/cache.dart';
import 'package:studyu_core/core.dart';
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

  test('reports the preview subject in preview mode', () async {
    final values = {
      'selected_study_object_id': 'live-subject',
      'preview_selected_study_object_id': 'preview-subject',
    };
    messenger.setMockMethodCallHandler(storageChannel, (call) async {
      final key = (call.arguments as Map)['key'] as String?;
      return switch (call.method) {
        'containsKey' => values.containsKey(key),
        'read' => values[key],
        _ => null,
      };
    });
    final liveKey = selectedSubjectIdKey;
    previewSubjectIdKey();
    addTearDown(() => selectedSubjectIdKey = liveKey);

    final info = await Cache.getCachedUserData();

    expect(info, contains('Selected Subject ID: preview-subject'));
    expect(info, isNot(contains('live-subject')));
  });

  test('does not log the contents of an invalid cached subject', () async {
    messenger.setMockMethodCallHandler(storageChannel, (call) async {
      return switch (call.method) {
        'containsKey' => true,
        'read' => '{"id":"sentinel-subject-data"}',
        _ => null,
      };
    });
    final logs = <String>[];

    await runZoned(
      () => expectLater(Cache.loadSubject(), throwsException),
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => logs.add(line),
      ),
    );

    expect(logs.join('\n'), contains('Failed to parse cached subject'));
    expect(logs.join('\n'), isNot(contains('sentinel-subject-data')));
  });

  for (final value in [
    '[]',
    'null',
    '"private-subject-data"',
    '{"private-subject-data"',
    null,
  ]) {
    test(
      'rejects invalid cached subject (${value ?? 'missing'}) and keeps the remote subject',
      () async {
        messenger.setMockMethodCallHandler(storageChannel, (call) async {
          return switch (call.method) {
            'containsKey' => true,
            'read' => value,
            _ => fail('Unexpected storage call: ${call.method}'),
          };
        });
        final remote = StudySubject.fromStudy(
          Study.withId('owner'),
          'user',
          [],
          null,
        );
        await expectLater(
          Cache.loadSubject(),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              isNot(contains('private-subject-data')),
            ),
          ),
        );
        expect(await Cache.synchronize(remote), same(remote));
      },
    );
  }

  test('does not expose the contents of malformed cached JSON', () async {
    messenger.setMockMethodCallHandler(storageChannel, (call) async {
      return switch (call.method) {
        'containsKey' => true,
        'read' => '{"private-subject-data"',
        _ => null,
      };
    });
    final logs = <String>[];
    Object? error;

    await runZoned(
      () async {
        try {
          await Cache.loadSubject();
        } catch (e) {
          error = e;
        }
      },
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => logs.add(line),
      ),
    );

    expect(error, isA<Exception>());
    expect(error.toString(), isNot(contains('private-subject-data')));
    expect(logs.join('\n'), contains('Failed to parse cached subject'));
    expect(logs.join('\n'), isNot(contains('private-subject-data')));
  });
}
