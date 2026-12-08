import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/designer_email_repository.dart';
import 'package:studyu_designer_v2/repositories/supabase_client.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const accountId = 'account';
  const originalEmail = 'researcher@example.test';
  const updatedEmail = 'updated@example.test';
  final tokenHeader = base64Url.encode(
    utf8.encode('{"alg":"HS256","typ":"JWT"}'),
  );
  final tokenPayload = base64Url.encode(utf8.encode('{"exp":4102444800}'));
  Map<String, Object> session(String email) => {
    'access_token': '$tokenHeader.$tokenPayload.test',
    'refresh_token': 'fixture-refresh',
    'token_type': 'bearer',
    'user': {'id': accountId, 'email': email},
  };

  late List<({Uri uri, Object? body})> requests;
  late SupabaseClient client;
  late DesignerEmailRepository repository;
  late Object? responseBody;
  late int responseStatus;

  setUp(() async {
    requests = [];
    responseBody = <String, Object>{};
    responseStatus = HttpStatus.ok;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    client = SupabaseClient(
      'http://${server.address.address}:${server.port}',
      'test-anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    repository = DesignerEmailRepository(client);
    addTearDown(() async {
      await client.dispose();
      await server.close(force: true);
    });
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      requests.add((
        uri: request.uri,
        body: body.isEmpty ? null : jsonDecode(body),
      ));
      request.response
        ..headers.contentType = ContentType.json
        ..statusCode = responseStatus
        ..write(jsonEncode(responseBody));
      await request.response.close();
    });
  });

  test(
    'email actions pass their arguments to the Designer Edge Function',
    () async {
      responseBody = {'verified': true};
      final verified = await repository.request('verification_confirm', {
        'token': 'fixture-token',
      });
      expect(verified, {'verified': true});
      expect(requests.single.uri.path, '/functions/v1/designer-email');
      expect(requests.single.body, {
        'action': 'verification_confirm',
        'token': 'fixture-token',
      });
    },
  );

  test('owner invitation list uses the selected study', () async {
    responseBody = [
      {'id': 'invitation', 'email': originalEmail, 'role': 'viewer'},
    ];
    final invitations = await repository.ownerInvitations('study');

    expect(invitations.single['email'], originalEmail);
    expect(requests.single.body, {'action': 'owner_list', 'study_id': 'study'});
  });

  test('an Edge Function error preserves its application error code', () async {
    responseStatus = HttpStatus.tooManyRequests;
    responseBody = {'error': 'rate_limit'};

    await expectLater(
      repository.request('verification_resend'),
      throwsA(
        isA<DesignerEmailException>().having(
          (error) => error.code,
          'code',
          'rate_limit',
        ),
      ),
    );
  });

  test('refreshing a changed email publishes the new address', () async {
    final auth = AuthRepository(supabaseClient: client);
    addTearDown(auth.dispose);
    await client.auth.setInitialSession(jsonEncode(session(originalEmail)));
    final original = await auth.watchAuthStateChanges().firstWhere(
      (user) => user?.email == originalEmail,
    );
    expect(original?.id, accountId);

    responseBody = session(updatedEmail);
    final changed = auth.watchAuthStateChanges().firstWhere(
      (user) => user?.email == updatedEmail,
    );
    await repository.refreshEmail();

    expect((await changed)?.id, accountId);
    expect(auth.currentUser?.email, updatedEmail);
    expect(requests.single.uri.path, '/auth/v1/token');
    expect(requests.single.uri.queryParameters['grant_type'], 'refresh_token');
    expect(requests.single.body, {'refresh_token': 'fixture-refresh'});
  });

  test('inbox loads the active account and applies a local removal', () async {
    final container = ProviderContainer.test(
      overrides: [
        designerEmailUserProvider.overrideWith(
          (ref) => Stream.value(
            User.fromJson({'id': accountId, 'email': originalEmail}),
          ),
        ),
        supabaseClientProvider.overrideWithValue(client),
      ],
    );
    responseBody = {
      'eligible': true,
      'verified': true,
      'invitations': [
        {
          'id': 'invitation',
          'title': 'Sleep study',
          'role': 'editor',
          'manage_invites': true,
          'monitor_progress': false,
        },
      ],
    };

    final subscription = container.listen(
      currentDesignerInboxProvider,
      (_, _) {},
    );
    await container.read(designerEmailUserProvider.future);
    final account = container.read(designerEmailAccountProvider)!;
    expect(account, (id: accountId, email: originalEmail));
    final inboxProvider = designerInboxProvider(account);
    final inbox = await container.read(inboxProvider.future);
    final invitation = inbox.invitations.single;

    expect(subscription.read()?.value, inbox);
    expect(inbox.eligible, isTrue);
    expect(inbox.verified, isTrue);
    expect(invitation.title, 'Sleep study');
    expect(invitation.role, StudyMembershipRole.editor);
    expect(invitation.manageInvites, isTrue);
    expect(invitation.monitorProgress, isFalse);
    expect(requests.single.body, {'action': 'inbox'});

    responseBody = {'eligible': true, 'verified': true, 'invitations': []};
    container.read(inboxProvider.notifier).remove(invitation.id);
    expect(subscription.read()?.value?.invitations, isEmpty);
    expect((await container.read(inboxProvider.future)).invitations, isEmpty);
  });

  test('verification first send tolerates delivery failure', () async {
    final container = ProviderContainer.test(
      overrides: [
        designerEmailUserProvider.overrideWith(
          (ref) => Stream.value(
            User.fromJson({'id': accountId, 'email': originalEmail}),
          ),
        ),
        supabaseClientProvider.overrideWithValue(client),
      ],
    );
    responseBody = {'error': 'delivery_failed'};
    responseStatus = HttpStatus.badGateway;
    container.listen(designerEmailUserProvider, (_, _) {});
    await container.read(designerEmailUserProvider.future);

    await container.read(designerEmailFirstSendProvider.future);

    expect(requests.single.body, {'action': 'verification_first'});
  });

  test(
    'a generated participant address does not load an inbox or send email',
    () async {
      final container = ProviderContainer.test(
        overrides: [
          designerEmailUserProvider.overrideWith(
            (ref) => Stream.value(
              User.fromJson({
                'id': accountId,
                'email': 'participant@$fakeStudyUEmailDomain',
              }),
            ),
          ),
          supabaseClientProvider.overrideWithValue(client),
        ],
      );
      container.listen(designerEmailUserProvider, (_, _) {});
      await container.read(designerEmailUserProvider.future);

      await container.read(designerEmailFirstSendProvider.future);

      expect(container.read(designerEmailAccountProvider), isNull);
      expect(container.read(currentDesignerInboxProvider), isNull);
      expect(requests, isEmpty);
    },
  );
}
