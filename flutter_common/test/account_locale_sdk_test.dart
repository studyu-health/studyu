import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('a completed locale save keeps the newly signed-in account', () async {
    final requestReceived = Completer<http.Request>();
    final saveResponse = Completer<http.Response>();
    final transport = MockClient((request) {
      requestReceived.complete(request);
      return saveResponse.future;
    });
    final auth = GoTrueClient(
      url: 'https://auth.example.test',
      autoRefreshToken: false,
      httpClient: transport,
    );
    addTearDown(() {
      auth.dispose();
      transport.close();
    });

    final first = _session('first', 'en');
    final second = _session('second', 'ko');
    await auth.setInitialSession(jsonEncode(first));
    final save = AccountLocaleService(auth).save('de');
    final request = await requestReceived.future;

    await auth.setInitialSession(jsonEncode(second));
    saveResponse.complete(
      http.Response(
        jsonEncode(_user('first', 'de')),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await save;

    expect(request.method, 'PUT');
    expect(request.url.path, '/user');
    expect(request.headers['authorization'], 'Bearer first-token');
    expect(jsonDecode(request.body), {
      'data': {'locale': 'de'},
    });
    expect(auth.currentSession?.accessToken, 'second-token');
    expect(auth.currentUser?.id, 'second');
    expect(auth.currentUser?.userMetadata?['locale'], 'ko');
  });
}

Map<String, dynamic> _session(String id, String locale) => {
  'access_token': '$id-token',
  'token_type': 'bearer',
  'user': _user(id, locale),
};

Map<String, dynamic> _user(String id, String locale) => {
  'id': id,
  'aud': 'authenticated',
  'app_metadata': <String, dynamic>{},
  'user_metadata': {'locale': locale},
  'created_at': '2026-01-01T00:00:00Z',
};
