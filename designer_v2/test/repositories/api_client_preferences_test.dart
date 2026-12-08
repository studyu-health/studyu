import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/repositories/api_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('patches only the requested preferences and returns the user', () async {
    const userId = '11111111-1111-4111-8111-111111111111';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final url = 'http://${server.address.address}:${server.port}';
    final client = SupabaseClient(url, 'test-key');
    addTearDown(client.dispose);
    setEnv(url, 'test-key', supabaseClient: client);
    final api = StudyUApiClient(supabaseClient: client);

    final result = api.patchUserPreferences(userId, {'date_format': 'iso'});
    final request = await server.first;
    final body = jsonDecode(await utf8.decoder.bind(request).join());

    expect(request.method, 'POST');
    expect(request.uri.path, '/rest/v1/rpc/patch_user_preferences');
    expect(body, {
      'expected_user_id': userId,
      'preferences_patch': {'date_format': 'iso'},
    });
    request.response.headers.contentType = ContentType.json;
    request.response.write(
      jsonEncode({
        'id': userId,
        'preferences': {'date_format': 'iso', 'time_format': 'h24'},
      }),
    );
    await request.response.close();

    final user = await result;
    expect(user.id, userId);
    expect(user.preferences.dateFormat, DateFormatPreference.iso);
    expect(user.preferences.timeFormat, TimeFormatPreference.h24);
  });
}
