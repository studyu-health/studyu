import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studyu_app/util/cache.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase/supabase.dart';

const storageChannel = MethodChannel(
  'plugins.it_nomads.com/flutter_secure_storage',
);
const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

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

  test('synchronize clears a stale cached invite code from remote', () async {
    final values = <String, String>{};
    var writeCount = 0;
    messenger.setMockMethodCallHandler(storageChannel, (call) async {
      final arguments = call.arguments as Map;
      final key = arguments['key'] as String?;
      return switch (call.method) {
        'containsKey' => values.containsKey(key),
        'read' => values[key],
        'write' => (() {
          writeCount += 1;
          values[key!] = arguments['value'] as String;
          return null;
        })(),
        'delete' => values.remove(key),
        _ => null,
      };
    });

    final study = Study('study-1', 'owner-1');
    final progress = SubjectProgress(
      subjectId: 'subject-1',
      interventionId: 'intervention-a',
      taskId: 'task-1',
      resultType: 'bool',
      result: Result<bool>.app(type: 'bool', periodId: 'p1', result: true),
    )..completedAt = DateTime.utc(2026, 12, 2, 10);
    final localSubject =
        StudySubject.fromStudy(study, 'user-1', const [], 'CODE-1')
          ..id = 'subject-1'
          ..startedAt = DateTime.utc(2026, 12)
          ..progress = [progress];

    await Cache.storeSubject(localSubject);
    final remoteSubject = StudySubject.fromJson(localSubject.toFullJson())
      ..inviteCode = null;
    final writesBeforeSync = writeCount;
    final logs = <String>[];

    final synced = await runZoned(
      () => Cache.synchronize(remoteSubject),
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => logs.add(line),
      ),
    );

    expect(synced.inviteCode, isNull);
    expect(synced.progress, hasLength(1));
    expect((await Cache.loadSubject()).inviteCode, isNull);
    expect(writeCount, writesBeforeSync + 1);
    expect(logs.join('\n'), isNot(contains('cannot be merged')));
  });

  test('synchronize skips cache rewrite when local and remote match', () async {
    final values = <String, String>{};
    var writeCount = 0;
    messenger.setMockMethodCallHandler(storageChannel, (call) async {
      final arguments = call.arguments as Map;
      final key = arguments['key'] as String?;
      return switch (call.method) {
        'containsKey' => values.containsKey(key),
        'read' => values[key],
        'write' => (() {
          writeCount += 1;
          values[key!] = arguments['value'] as String;
          return null;
        })(),
        'delete' => values.remove(key),
        _ => null,
      };
    });

    final study = Study('study-1', 'owner-1');
    final subject = StudySubject.fromStudy(study, 'user-1', const [], 'CODE-1')
      ..id = 'subject-1'
      ..startedAt = DateTime.utc(2026, 12);
    await Cache.storeSubject(subject);
    final remoteSubject = StudySubject.fromJson(subject.toFullJson());
    final writesBeforeSync = writeCount;

    final synced = await Cache.synchronize(remoteSubject);

    expect(synced, same(remoteSubject));
    expect(writeCount, writesBeforeSync);
  });

  test('synchronize caches the merged subject from remote', () async {
    const url = 'https://example.supabase.co';
    setEnv(
      url,
      'test-anon-key',
      supabaseClient: SupabaseClient(
        url,
        'test',
        httpClient: MockClient(
          (request) async =>
              http.Response('[${request.body}]', 200, request: request),
        ),
      ),
    );
    final documents = await Directory.systemTemp.createTemp('cache_test');
    addTearDown(() => documents.delete(recursive: true));
    messenger.setMockMethodCallHandler(
      pathProviderChannel,
      (_) async => documents.path,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(pathProviderChannel, null),
    );
    final values = <String, String>{};
    messenger.setMockMethodCallHandler(storageChannel, (call) async {
      final arguments = call.arguments as Map;
      final key = arguments['key'] as String?;
      return switch (call.method) {
        'containsKey' => values.containsKey(key),
        'read' => values[key],
        'write' => (() {
          values[key!] = arguments['value'] as String;
          return null;
        })(),
        _ => null,
      };
    });
    SubjectProgress progressAt(int hour) => SubjectProgress(
      subjectId: 'subject-1',
      interventionId: 'intervention-a',
      taskId: 'task-1',
      resultType: 'bool',
      result: Result<bool>.app(type: 'bool', periodId: 'p1', result: true),
    )..completedAt = DateTime.utc(2026, 12, 2, hour);
    final localSubject =
        StudySubject.fromStudy(
            Study('study-1', 'owner-1'),
            'user-1',
            const [],
            'CODE-1',
          )
          ..id = 'subject-1'
          ..startedAt = DateTime.utc(2026, 12)
          ..progress = [progressAt(10), progressAt(11)];
    await Cache.storeSubject(localSubject);
    final remoteSubject = StudySubject.fromJson(localSubject.toFullJson())
      ..inviteCode = null
      ..progress = [progressAt(12)];

    final synced = await Cache.synchronize(remoteSubject);

    expect(synced.progress, hasLength(3));
    final cached = await Cache.loadSubject();
    expect(cached.inviteCode, isNull);
    expect(cached, synced);
  });
}
