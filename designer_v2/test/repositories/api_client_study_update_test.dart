import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/repositories/api_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late List<({String method, Uri uri, String body})> requests;
  late StudyUApiClient apiClient;
  late Study study;
  late bool rowExists;

  setUp(() async {
    requests = [];
    rowExists = true;
    study = Study('study-id', 'me')
      ..status = StudyStatus.closed
      ..registryPublished = true
      ..resultSharing = ResultSharing.public;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final client = SupabaseClient(
      'http://${server.address.address}:${server.port}',
      'test-anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(() async {
      await client.dispose();
      await server.close(force: true);
    });
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      requests.add((method: request.method, uri: request.uri, body: body));
      final response = request.response;
      response.headers.contentType = ContentType.json;
      if (request.method == 'PATCH' && !rowExists) {
        response.statusCode = HttpStatus.notAcceptable;
        response.write('{"code":"PGRST116","message":"0 rows"}');
      } else {
        response.write(jsonEncode(study.toJson()));
      }
      await response.close();
    });
    apiClient = StudyUApiClient(supabaseClient: client);
  });

  test('sends only the given columns and returns the fetched study', () async {
    final updated = await apiClient.updateStudyColumns(study, ['status']);

    expect(updated.id, study.id);
    expect(requests.map((request) => request.method), ['PATCH', 'GET']);
    final update = requests.first;
    expect(update.uri.path, '/rest/v1/study');
    expect(update.uri.queryParameters, containsPair('id', 'eq.study-id'));
    expect(jsonDecode(update.body), {'status': 'closed'});
  });

  test('uses the database names of the settings columns', () async {
    await apiClient.updateStudyColumns(study, [
      'registry_published',
      'result_sharing',
    ]);

    expect(jsonDecode(requests.first.body), {
      'registry_published': true,
      'result_sharing': 'public',
    });
  });

  test('fails when the database updates no row', () async {
    rowExists = false;

    await expectLater(
      apiClient.updateStudyColumns(study, ['status']),
      throwsA(isA<APIException>()),
    );
    expect(requests.map((request) => request.method), ['PATCH']);
  });
}
