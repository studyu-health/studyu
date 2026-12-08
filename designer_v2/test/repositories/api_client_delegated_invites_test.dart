import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study_invite.dart';
import 'package:studyu_designer_v2/repositories/api_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const studyId = 'shared-study';
  late List<({String method, Uri uri, Object? body})> requests;
  late StudyUApiClient api;
  late Object? Function(Uri) respond;

  setUp(() async {
    requests = [];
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
      final body = await utf8.decoder.bind(request).join();
      requests.add((
        method: request.method,
        uri: request.uri,
        body: body.isEmpty ? null : jsonDecode(body),
      ));
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(respond(request.uri)));
      await request.response.close();
    });
  });

  test(
    'delegated recruitment lists and counts invite codes with the same search',
    () async {
      respond = (uri) => switch (uri.pathSegments.last) {
        'list_delegated_study_invites' => [
          {'code': 'invite', 'study_invite_participant_count': 7},
        ],
        'count_delegated_study_invites' => 42,
        _ => null,
      };

      final invites = await api.fetchDelegatedStudyInvitesPage(
        studyId,
        offset: 20,
        limit: 10,
        query: 'invite',
        sortBy: InviteCodesSortColumn.enrolled,
        ascending: false,
      );
      final count = await api.countDelegatedStudyInvites(
        studyId,
        query: 'invite',
      );

      expect(invites.single.studyId, studyId);
      expect(invites.single.code, 'invite');
      expect(invites.single.participantCount, 7);
      expect(count, 42);
      expect(requests.map((request) => request.uri.pathSegments.last), [
        'list_delegated_study_invites',
        'count_delegated_study_invites',
      ]);
      expect(requests.first.body, {
        'study_uuid': studyId,
        'page_offset': 20,
        'page_size': 10,
        'search_query': 'invite',
        'sort_by_enrolled': true,
        'ascending': false,
      });
      expect(requests.last.body, {
        'study_uuid': studyId,
        'search_query': 'invite',
      });
    },
  );

  test('delegated recruitment saves and revokes an edited invite', () async {
    respond = (uri) => switch (uri.pathSegments.last) {
      'save_delegated_study_invite' => 'saved-code',
      _ => null,
    };
    final edited = StudyInvite(
      'requested-code',
      studyId,
      preselectedInterventionIds: ['intervention-a'],
      participantCount: 2,
    );

    final saved = await api.saveDelegatedStudyInvite(
      edited,
      editExisting: true,
    );
    await api.deleteStudyInvite(saved);
    await api.deleteStudyInvites(studyId);

    expect(saved.code, 'saved-code');
    expect(saved.studyId, studyId);
    expect(saved.preselectedInterventionIds, ['intervention-a']);
    expect(saved.participantCount, 2);
    expect(requests.map((request) => request.uri.pathSegments.last), [
      'save_delegated_study_invite',
      'revoke_delegated_study_invite',
      'revoke_delegated_study_invite',
    ]);
    expect(requests.map((request) => request.body), [
      {
        'study_uuid': studyId,
        'requested_code': edited.code,
        'intervention_ids': edited.preselectedInterventionIds,
        'edit_existing': true,
      },
      {'study_uuid': studyId, 'invite_code': saved.code},
      {'study_uuid': studyId},
    ]);
  });

  test('invite lookup normalizes the code and returns study details', () async {
    respond = (_) => (Study(studyId, 'owner')..title = 'Shared study').toJson();

    final study = await api.fetchStudyFromInvite('  ABC  ');

    expect(study.id, studyId);
    expect(study.title, 'Shared study');
    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.uri.path, '/rest/v1/rpc/get_study_record_from_invite');
    expect(request.body, {'invite_code': 'abc'});
  });

  test('a missing invite lookup reports a study invite error', () async {
    respond = (_) => null;

    await expectLater(
      api.fetchStudyFromInvite('missing'),
      throwsA(isA<StudyInviteNotFoundException>()),
    );
  });
}
