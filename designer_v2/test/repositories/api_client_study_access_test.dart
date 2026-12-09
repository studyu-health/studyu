import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/dashboard/studies_filter.dart';
import 'package:studyu_designer_v2/features/study/realtime_study_design.dart';
import 'package:studyu_designer_v2/repositories/api_client.dart';
import 'package:studyu_designer_v2/repositories/study_repository_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const studyId = 'shared-study';
  const member = User(
    id: 'member',
    appMetadata: {},
    userMetadata: {},
    aud: 'authenticated',
    createdAt: '',
  );
  const sharedDesign = {
    'id': studyId,
    'title': 'Shared study',
    'user_id': 'owner',
    'participation': 'invite',
    'result_sharing': 'private',
    'status': 'draft',
    'membership_role': 'editor',
    'manage_invites': true,
    'monitor_progress': false,
  };
  late List<_CapturedRequest> requests;
  late SupabaseClient client;
  late StudyUApiClient api;
  late Object? Function(_CapturedRequest) respond;

  Future<void> signIn() async {
    final tokenHeader = base64Url.encode(
      utf8.encode('{"alg":"HS256","typ":"JWT"}'),
    );
    final tokenPayload = base64Url.encode(utf8.encode('{"exp":4102444800}'));
    await client.auth.setInitialSession(
      jsonEncode({
        'access_token': '$tokenHeader.$tokenPayload.test',
        'token_type': 'bearer',
        'user': member.toJson(),
      }),
    );
  }

  setUp(() async {
    requests = [];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    client = SupabaseClient(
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
      final captured = _CapturedRequest(
        request.method,
        request.uri,
        body.isEmpty ? null : jsonDecode(body),
      );
      requests.add(captured);
      request.response.headers.contentType = ContentType.json;
      if (request.headers.value('prefer') == 'count=exact') {
        request.response.headers.set('content-range', '0-0/1');
      }
      request.response.write(jsonEncode(respond(captured)));
      await request.response.close();
    });
  });

  test(
    'dashboard requests obtain shared cards and membership metadata',
    () async {
      respond = (_) => [sharedDesign];

      final dashboard = await api.getUserStudies();
      final page = await api.getUserStudiesPage(
        offset: 0,
        limit: 20,
        sortBy: StudiesTableColumn.title,
        ascending: true,
        preset: StudiesFilter.shared,
        currentUser: member,
      );
      final pinned = await api.getPinnedUserStudies(pinnedIds: {studyId});

      expect(page.totalCount, 1);
      for (final study in [
        dashboard.single,
        page.studies.single,
        pinned.single,
      ]) {
        expect(study.id, studyId);
        expect(study.membership?.role, StudyMembershipRole.editor);
        expect(study.membership?.manageInvites, isTrue);
        expect(study.membership?.monitorProgress, isFalse);
      }

      expect(requests, hasLength(3));
      for (final request in requests) {
        expect(request.method, 'GET');
        expect(request.uri.path, '/rest/v1/designer_study_cards');
        final columns = request.uri.queryParameters['select']!.split(',');
        expect(
          columns,
          containsAll([
            'membership_role',
            'manage_invites',
            'monitor_progress',
          ]),
        );
        expect(columns, isNot(contains('collaborator_emails')));
      }
      expect(
        requests[1].uri.queryParameters,
        containsPair('membership_role', 'not.is.null'),
      );
      expect(
        requests[2].uri.queryParameters,
        containsPair('id', 'in.("$studyId")'),
      );
    },
  );

  test('shared design lookup uses the RPC result and membership', () async {
    respond = (_) => sharedDesign;

    final study = await api.fetchStudy(studyId, withParticipantActivity: false);

    expect(study.title, 'Shared study');
    expect(study.membership?.role, StudyMembershipRole.editor);
    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.uri.path, '/rest/v1/rpc/get_shared_study_design');
    expect(request.body, {'study_uuid': studyId});
  });

  test('null shared design falls back to the study record', () async {
    final ownedDesign = Study(studyId, member.id)..title = 'Owned study';
    respond = (request) =>
        request.method == 'POST' ? null : ownedDesign.toJson();

    final study = await api.fetchStudy(studyId, withParticipantActivity: false);

    expect(study.title, ownedDesign.title);
    expect(study.membership, isNull);
    expect(requests.map((request) => request.uri.path), [
      '/rest/v1/rpc/get_shared_study_design',
      '/rest/v1/study',
    ]);
    expect(
      requests.last.uri.queryParameters,
      containsPair('id', 'eq.$studyId'),
    );
  });

  test('saving a shared design sends design data through the RPC', () async {
    await signIn();
    expect(client.auth.currentUser?.id, member.id);

    final edited = Study.fromJson(sharedDesign)..title = 'Edited study';
    respond = (_) => {...sharedDesign, 'title': 'Edited study'};

    final saved = await api.saveStudy(edited);

    expect(saved.title, 'Edited study');
    expect(saved.membership?.role, StudyMembershipRole.editor);
    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.uri.path, '/rest/v1/rpc/save_shared_study_design');
    expect(request.body, {'study_uuid': studyId, 'design': edited.toJson()});
  });

  test('publishes the exact reviewed revision through the study RPC', () async {
    await signIn();
    final transport = SupabaseStudyDesignTransport(client, studyId, member.id);
    respond = (_) => false;

    await expectLater(
      transport.publish(
        revision: 42,
        participation: Participation.invite,
        toRegistry: true,
      ),
      throwsA(isA<StudyDesignConflict>()),
    );

    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.uri.path, '/rest/v1/rpc/publish_realtime_study_design');
    expect(request.body, {
      'study_uuid': studyId,
      'expected_revision': 42,
      'expected_participation': 'invite',
      'to_registry': true,
    });
  });

  test('accepts a participation retry if the owner draft already has the desired value', () async {
    await signIn();
    final transport = SupabaseStudyDesignTransport(client, studyId, member.id);
    respond = (request) => request.method == 'PATCH'
        ? null
        : [
            {'id': studyId},
          ];

    await transport.saveParticipation(Participation.invite, Participation.open);

    expect(requests.map((request) => request.method), ['PATCH', 'GET']);
    final (write, check) = (requests.first, requests.last);
    expect(write.body, {'participation': 'open'});
    expect(write.uri.queryParameters['participation'], 'eq.invite');
    expect(check.uri.queryParameters, containsPair('participation', 'eq.open'));
    expect(check.uri.queryParameters, containsPair('user_id', 'eq.member'));
    expect(check.uri.queryParameters, containsPair('status', 'eq.draft'));
  });

  test('saves study settings with a column-only update', () async {
    await signIn();
    final transport = SupabaseStudyDesignTransport(client, studyId, member.id);
    respond = (_) => {'id': studyId};
    final study = Study(studyId, member.id)
      ..registryPublished = true
      ..resultSharing = ResultSharing.public;

    await transport.saveSettings(study);

    final request = requests.single;
    expect(request.method, 'PATCH');
    expect(request.uri.path, '/rest/v1/study');
    expect(request.uri.queryParameters['id'], 'eq.$studyId');
    expect(request.body, {
      'registry_published': true,
      'result_sharing': 'public',
    });
  });
}

class const _CapturedRequest(
  final String method,
  final Uri uri,
  final Object? body,
);
