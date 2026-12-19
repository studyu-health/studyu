import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/repositories/api_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const version = '2026-12-18T12:00:00.123456+00:00';
  late StudyUApiClient api;
  late Study study;
  late List<(String, Uri, Object?)> writes;
  var conflict = false;

  setUp(() async {
    writes = [];
    conflict = false;
    study = Study.fromJson({
      ...Study('id', 'owner').toJson(),
      'updated_at': version,
    });
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final client = SupabaseClient(
      Uri(
        scheme: 'http',
        host: server.address.address,
        port: server.port,
      ).toString(),
      'test-anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    api = StudyUApiClient(supabaseClient: client);
    addTearDown(() async {
      await client.dispose();
      await server.close(force: true);
    });
    server.listen((request) async {
      final response = request.response;
      response.headers.contentType = ContentType.json;
      if (request.method == 'GET') {
        response.statusCode = 503;
      } else {
        final body = jsonDecode(await utf8.decoder.bind(request).join());
        writes.add((request.method, request.uri, body));
        if (conflict) {
          response.statusCode = 406;
          response.write('{"code":"PGRST116","message":"0 rows"}');
        } else {
          response.write(
            jsonEncode({
              ...study.toJson(),
              if (request.uri.path.endsWith('/launch_study'))
                'status': 'running',
              'updated_at': '2026-12-19T00:00:00.123456Z',
            }),
          );
        }
      }
      await response.close();
    });
  });

  test('close cannot restore public results or change the schedule', () async {
    await api.closeStudy(study..resultSharing = ResultSharing.public);
    final (method, uri, body) = writes.single;
    expect(method, 'PATCH');
    expect(uri.queryParameters, containsPair('id', 'eq.id'));
    expect(uri.queryParameters, containsPair('status', 'eq.running'));
    expect(body, {'status': 'closed'});
  });

  for (final status in [StudyStatus.running, StudyStatus.closed]) {
    test('withdraws results on $status without rewriting the study', () async {
      await api.saveStudy(study..status = status);
      final (method, uri, body) = writes.single;
      expect(method, 'PATCH');
      expect(uri.queryParameters, containsPair('updated_at', 'eq.$version'));
      expect(body, {'registry_published': false, 'result_sharing': 'private'});
    });
  }

  test(
    'uses the committed insert version for the next edit without a GET',
    () async {
      study.serverVersion = null;
      final created = await api.saveStudy(study);
      expect(created.serverVersion, '2026-12-19T00:00:00.123456Z');
      await api.saveStudy(created..title = 'Edit');
      expect(writes.map((w) => w.$1), ['POST', 'PATCH']);
      expect(
        writes.last.$2.queryParameters['updated_at'],
        'eq.${created.serverVersion}',
      );
    },
  );

  test(
    'withdrawal only changes result sharing even on a stale revision',
    () async {
      await api.withdrawResults(study..status = StudyStatus.running);
      final (method, uri, body) = writes.single;
      expect(method, 'PATCH');
      expect(body, {'result_sharing': 'private'});
      expect(uri.queryParameters['id'], 'eq.id');
      expect(uri.queryParameters.containsKey('updated_at'), isFalse);
    },
  );

  test('a stale draft write fails without an upsert fallback', () async {
    conflict = true;
    await expectLater(api.saveStudy(study), throwsA(isA<APIException>()));
    final (method, uri, _) = writes.single;
    expect(method, 'PATCH');
    expect(uri.queryParameters, containsPair('status', 'eq.draft'));
    expect(uri.queryParameters, containsPair('updated_at', 'eq.$version'));
  });

  test('launch sends the original version and no draft fields', () async {
    expect(study.toJson(), isNot(contains('updated_at')));
    final launched = await api.launchStudy(study.asNewlyPublished());
    expect(launched.isRunning, isTrue);
    expect(launched.serverVersion, isNot(version));
    final (method, uri, body) = writes.single;
    expect(method, 'POST');
    expect(uri.path, '/rest/v1/rpc/launch_study');
    expect(body, {
      'study_key': 'id',
      'expected_updated_at': version,
      'to_registry': false,
    });
  });
}
