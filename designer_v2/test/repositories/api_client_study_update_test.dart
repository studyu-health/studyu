import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/repositories/api_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late List<({String method, Uri uri, String body})> requests;
  late StudyUApiClient apiClient;
  late Study study;
  late bool rowExists;

  setUp(() {
    requests = [];
    rowExists = true;
    study = Study('study-id', 'me')
      ..status = StudyStatus.closed
      ..registryPublished = true
      ..resultSharing = ResultSharing.public;
    final client = SupabaseClient(
      'https://supabase.test',
      'test-anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add((
          method: request.method,
          uri: request.url,
          body: request.body,
        ));
        final noRow = request.method == 'PATCH' && !rowExists;
        return Response(
          noRow
              ? '{"code":"PGRST116","message":"0 rows"}'
              : jsonEncode(study.toJson()),
          noRow ? 406 : 200,
          headers: {'content-type': 'application/json; charset=utf-8'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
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
