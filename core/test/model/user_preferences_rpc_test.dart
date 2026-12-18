@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:studyu_core/core.dart';
import 'package:supabase/supabase.dart';
import 'package:test/test.dart';

void main() {
  test(
    'patch RPC sends the expected account and only the changed preference',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final url = 'http://${server.address.address}:${server.port}';
      final supabase = SupabaseClient(url, 'test-key');
      addTearDown(supabase.dispose);
      setEnv(url, 'test-key', supabaseClient: supabase);

      const userId = '11111111-1111-4111-8111-111111111111';
      final result = StudyUUser.patchPreferences(userId, {'date_format': null});
      final request = await server.first;
      final body = jsonDecode(await utf8.decoder.bind(request).join());

      expect(request.method, 'POST');
      expect(request.uri.path, '/rest/v1/rpc/patch_user_preferences');
      expect(body, {
        'expected_user_id': userId,
        'preferences_patch': {'date_format': null},
      });
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'id': userId,
          'preferences': {'time_format': 'h12'},
        }),
      );
      await request.response.close();

      final user = await result;
      expect(user.id, userId);
      expect(user.preferences.dateFormat, isNull);
      expect(user.preferences.timeFormat, TimeFormatPreference.h12);
    },
  );
}
