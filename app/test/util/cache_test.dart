import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studyu_app/screens/app_onboarding/loading_screen.dart';
import 'package:studyu_app/util/cache.dart';
import 'package:studyu_app/util/debug_mode.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase/supabase.dart';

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
    '{}',
    '{"id":"other"}',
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

  group('subject synchronization', () {
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    final writes = <http.Request>[];
    late StudySubject remote;
    late Map<String, dynamic> cached;
    late Directory documents;
    var failUpload = false;
    var failWrite = false;
    var cacheWrites = 0;

    SubjectProgress answer(int day) => SubjectProgress(
      subjectId: remote.id,
      interventionId: 'intervention',
      taskId: 'task-$day',
      resultType: 'bool',
      result: Result<bool>.app(type: 'bool', periodId: null, result: true),
    )..completedAt = DateTime.utc(2026, 1, day);

    setUpAll(() {
      const url = 'https://example.supabase.co';
      setEnv(
        url,
        'test-anon-key',
        supabaseClient: SupabaseClient(
          url,
          'test',
          httpClient: MockClient((request) async {
            if (request.url.path.endsWith('/app_config')) {
              return http.Response('{}', 404, request: request);
            }
            writes.add(request);
            if (failUpload) {
              return http.Response(
                '{"message":"failed"}',
                400,
                request: request,
              );
            }
            if (request.url.path.startsWith('/storage/')) {
              return http.Response(
                '{"Key":"observations/photo.jpg"}',
                200,
                request: request,
              );
            }
            return http.Response('[${request.body}]', 201, request: request);
          }),
        ),
      );
    });

    setUp(() async {
      writes.clear();
      failUpload = false;
      failWrite = false;
      cacheWrites = 0;
      if (!kIsWeb) {
        documents = await Directory.systemTemp.createTemp();
        addTearDown(() => documents.delete(recursive: true));
        messenger.setMockMethodCallHandler(paths, (_) async => documents.path);
        addTearDown(() => messenger.setMockMethodCallHandler(paths, null));
      }
      remote = StudySubject.fromStudy(Study.withId('owner'), 'user', [], null)
        ..startedAt = DateTime.utc(2026);
      cached = remote.toFullJson();
      messenger.setMockMethodCallHandler(storageChannel, (call) async {
        if (call.method == 'write') {
          cacheWrites++;
          if (failWrite) throw PlatformException(code: 'private-write-error');
          cached = jsonDecode(
            (call.arguments as Map)['value'] as String,
          ) as Map<String, dynamic>;
          return null;
        }
        return switch (call.method) {
          'containsKey' => true,
          'read' => jsonEncode(cached),
          _ => fail('Unexpected storage call: ${call.method}'),
        };
      });
    });

    test(
      'offline load rejects a missing study without exposing data',
      () async {
        cached.remove('study');
        await expectLater(
          Cache.loadSubject(),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              isNot(contains(remote.id)),
            ),
          ),
        );
      },
    );

    test('offline load preserves a valid cache without a start date', () async {
      cached.remove('started_at');
      cached['subject_progress'] = [answer(1).toJson(), answer(2).toJson()];
      expect((await Cache.loadSubject()).toFullJson(), cached);
    });

    test('offline startup only recovers the selected subject', () async {
      cached['subject_progress'] = [answer(1).toJson(), null];

      expect(await loadOfflineSubject('other'), isNull);
      expect((await loadOfflineSubject(remote.id))?.progress, [answer(1)]);
    });

    for (final field in ['id', 'study_id', 'user_id']) {
      test('ignores a valid subject with a different $field', () async {
        cached[field] = 'other';
        cached['invite_code'] = 'old';
        cached['subject_progress'] = [
          (answer(1)..subjectId = cached['id'] as String).toJson(),
        ];
        final local = await Cache.loadSubject();
        expect(local.progress, hasLength(1));
        expect(await Cache.synchronize(remote), same(remote));
        expect(remote.progress, isEmpty);
        expect(cacheWrites, 0);
        expect(writes, isEmpty);
        if (!kIsWeb) {
          expect(
            Directory('${documents.path}/multimodal-upload').existsSync(),
            isFalse,
          );
        }
        expect(await Cache.loadSubject(backupSubject: remote), same(remote));
      });
    }

    test('keeps the backup when no progress is readable', () async {
      for (final progress in [
        false,
        {},
        [null, 'invalid'],
        [],
      ]) {
        cached = {'id': remote.id, 'subject_progress': progress};
        expect(await Cache.loadSubject(backupSubject: remote), same(remote));
        expect(await Cache.synchronize(remote), same(remote));
      }
      expect(writes, isEmpty);
    });

    test(
      'recovers pending answers with equal counts and keeps remote answers',
      () async {
        remote.progress = [answer(1), answer(2)];
        cached = {
          'id': remote.id,
          'subject_progress': [
            (answer(1)..taskId = 'outdated').toJson(),
            null,
            {...answer(4).toJson(), 'completed_at': 'private-answer'},
            (answer(5)..subjectId = 'other').toJson(),
            (answer(6)..completedAt = null).toJson(),
            answer(3).toJson(),
            answer(3).toJson(),
          ],
        };
        final logs = <String>[];
        await runZoned(
          () async {
            final local = await Cache.loadSubject(backupSubject: remote);
            expect(local, isNot(same(remote)));
            expect(local.progress.map((p) => p.taskId), ['outdated', 'task-3']);
            expect(remote.progress, [answer(1), answer(2)]);
            expect(await Cache.synchronize(remote), same(remote));
          },
          zoneSpecification: ZoneSpecification(
            print: (_, _, _, line) => logs.add(line),
          ),
        );
        expect(
          remote.progress,
          unorderedEquals([answer(1), answer(2), answer(3)]),
        );
        expect(writes.map((request) => request.method), ['POST', 'PATCH']);
        expect(jsonDecode(writes.first.body), answer(3).toJson());
        expect(logs.join('\n'), isNot(contains('private-answer')));
        expect(logs.join('\n'), isNot(contains('FormatException')));
      },
    );

    test(
      'rejects stale answers after partial recovery outside debug mode',
      () async {
        remote.startedAt = DateTime.utc(2026, 1, 3);
        cached['subject_progress'] = [
          answer(2).toJson(),
          {...answer(3).toJson(), 'completed_at': 'invalid'},
        ];

        expect(
          (await Cache.loadSubject(backupSubject: remote)).startedAt,
          DateTime.utc(2026),
        );
        await Cache.synchronize(remote);

        if (isDebugMode) {
          expect(remote.progress, [answer(2)]);
        } else {
          expect(remote.progress, isEmpty);
          expect(cacheWrites, 0);
          expect(writes, isEmpty);
        }
      },
    );

    if (kIsWeb) {
      test('posts recovered progress without a native file provider', () async {
        cached['subject_progress'] = [answer(1).toJson(), null];

        await Cache.synchronize(remote);

        expect(writes.map((request) => request.method), ['POST', 'PATCH']);
        expect(writes.first.url.path, endsWith('/subject_progress'));
        expect(jsonDecode(writes.first.body), answer(1).toJson());
      });
    }

    for (final code in [null, 'INVITE-CODE', 'invite-code']) {
      test('syncs cached invite-code to $code without uploading', () async {
        remote.inviteCode = code;
        remote.progress = [answer(1)];
        cached = remote.toFullJson()..['invite_code'] = 'invite-code';
        if (!kIsWeb) {
          await File('${documents.path}/multimodal-upload/photo.jpg')
              .create(recursive: true);
        }
        final logs = <String>[];
        final synced = await runZoned(
          () => Cache.synchronize(remote),
          zoneSpecification: ZoneSpecification(
            print: (_, _, _, line) => logs.add(line),
          ),
        );
        expect(synced, same(remote));
        expect(synced.inviteCode, code);
        expect(synced.progress, [answer(1)]);
        expect(await Cache.loadSubject(), synced);
        expect(cacheWrites, code == 'invite-code' ? 0 : 1);
        expect(writes, isEmpty);
        expect(logs.join(), isNot(contains('cannot be merged')));
        expect(logs.join().toLowerCase(), isNot(contains('invite-code')));
      });
    }

    for (final failed in [false, true]) {
      test('keeps merged answers when cache write fails: $failed', () async {
        remote.progress = [answer(3)];
        cached['invite_code'] = 'old';
        cached['subject_progress'] = [answer(1).toJson(), answer(2).toJson()];
        failWrite = failed;
        final logs = <String>[];
        final synced = await runZoned(
          () => Cache.synchronize(remote),
          zoneSpecification: ZoneSpecification(
            print: (_, _, _, line) => logs.add(line),
          ),
        );
        expect(Cache.isSynchronizing, isFalse);
        expect(cacheWrites, 1);
        expect(synced.inviteCode, isNull);
        expect(synced.progress, [answer(3), answer(1), answer(2)]);
        expect(writes.map((request) => request.method), [
          'POST',
          'POST',
          'PATCH',
        ]);
        final local = await Cache.loadSubject();
        if (failed) {
          expect(local.progress, [answer(1), answer(2)]);
          expect(logs.join(), isNot(contains('private-write-error')));
        } else {
          expect(local, synced);
        }
      });
    }

    test('caches merged answers when the invite code did not change', () async {
      remote.progress = [answer(2)];
      cached['subject_progress'] = [answer(1).toJson()];

      final synced = await Cache.synchronize(remote);

      expect(cacheWrites, 1);
      expect(synced.progress, [answer(2), answer(1)]);
      expect(await Cache.loadSubject(), synced);
    });

    test('clears a deleted code when the server has more answers', () async {
      remote.progress = [answer(1), answer(2)];
      cached['invite_code'] = 'old';
      cached['subject_progress'] = [answer(1).toJson()];

      final synced = await Cache.synchronize(remote);

      expect(cacheWrites, 1);
      expect(synced.inviteCode, isNull);
      expect(await Cache.loadSubject(), synced);
      expect(writes, isEmpty);
    });

    test('uploads only missing keys when counts differ', () async {
      remote.progress = [answer(1)];
      cached['subject_progress'] = [
        (answer(1)..taskId = 'outdated').toJson(),
        answer(2).toJson(),
        answer(2).toJson(),
      ];
      await Cache.synchronize(remote);
      expect(writes.map((request) => request.method), ['POST', 'PATCH']);
      expect(jsonDecode(writes.first.body), answer(2).toJson());
      expect(remote.progress, unorderedEquals([answer(1), answer(2)]));
    });

    test(
      'does not upload unvalidated rows from the offline fallback',
      () async {
        cached['subject_progress'] = [
          answer(1).toJson(),
          (answer(2)..subjectId = 'other').toJson(),
          (answer(3)..completedAt = null).toJson(),
          {...answer(4).toJson(), 'completed_at': 'invalid'},
          answer(5).toJson(),
        ];
        final local = await Cache.loadSubject();
        expect(local.progress, [answer(1), answer(5)]);
        await Cache.synchronize(local);
        expect(writes, isEmpty);
      },
    );

    for (final blob in [if (!kIsWeb) true, false]) {
      test(
        'keeps and retries answers after a failed ${blob ? 'blob' : 'progress'} upload',
        () async {
          final original = StudySubject.fromJson(remote.toFullJson());
          cached['subject_progress'] = [answer(1).toJson()];
          if (blob) {
            await File('${documents.path}/multimodal-upload/photo.jpg')
                .create(recursive: true);
          }
          cached['invite_code'] = 'old';
          failUpload = true;
          final merged = await Cache.synchronize(remote);
          expect(Cache.isSynchronizing, isFalse);
          expect(
            writes.single.url.path,
            endsWith(blob ? '/photo.jpg' : '/subject_progress'),
          );
          expect(merged.progress, [answer(1)]);
          expect(cacheWrites, 0);
          expect((await Cache.loadSubject()).progress, [answer(1)]);
          await Cache.storeSubject(merged);
          expect(cached['subject_progress'], [answer(1).toJson()]);

          writes.clear();
          failUpload = false;
          await Cache.synchronize(original);
          expect(writes.map((request) => request.method), [
            if (blob) 'POST',
            'POST',
            'PATCH',
          ]);
          expect(jsonDecode(writes[blob ? 1 : 0].body), answer(1).toJson());
          expect(original.progress, [answer(1)]);
        },
      );
    }

    test('keeps the existing answer when only the payload differs', () async {
      remote.progress = [answer(1)];
      cached['subject_progress'] = [(answer(1)..taskId = 'outdated').toJson()];
      await Cache.synchronize(remote);
      expect(remote.progress, [answer(1)]);
      expect(writes, isEmpty);
    });

    test(
      'ignores foreign and incomplete answers in a parseable cache',
      () async {
        cached['subject_progress'] = [
          (answer(1)..subjectId = 'other').toJson(),
          (answer(2)..completedAt = null).toJson(),
          answer(3).toJson(),
        ];
        await Cache.synchronize(remote);
        expect(remote.progress, [answer(3)]);
        expect(writes.map((request) => request.method), ['POST', 'PATCH']);
        expect(jsonDecode(writes.first.body), answer(3).toJson());
      },
    );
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
}
