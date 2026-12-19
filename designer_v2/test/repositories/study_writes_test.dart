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
      'http://${server.address.address}:${server.port}',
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
        response.write(jsonEncode({...study.toJson(), 'updated_at': version}));
      } else {
        final body = jsonDecode(await utf8.decoder.bind(request).join());
        writes.add((request.method, request.uri, body));
        if (conflict) {
          response.statusCode = 406;
          response.write('{"code":"PGRST116","message":"0 rows"}');
        } else if (request.uri.path.endsWith('/launch_study')) {
          response.statusCode = 204;
        } else {
          response.write('{"id":"id"}');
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
    await api.launchStudy(study.asNewlyPublished());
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
