import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/services/deferred_link_service.dart';
import 'package:studyu_app/services/mobile_app_handoff.dart';

void main() {
  final appLink = Uri.parse('studyu-app://invite/AbC-123');
  final storeLink = buildPlayStoreLink(
    packageName: 'health.studyu.app',
    inviteCode: 'AbC-123',
  );

  test(
    'Android intent includes the app package and encoded store fallback',
    () {
      final intent = buildAndroidAppIntent(
        appLink: appLink,
        packageName: 'health.studyu.app',
        storeLink: storeLink,
      );
      expect(intent.toString(), startsWith('intent://invite/AbC-123#Intent;'));
      expect(
        intent.fragment,
        contains('scheme=studyu-app;package=health.studyu.app;'),
      );
      final fallback = intent.fragment
          .split('S.browser_fallback_url=')[1]
          .split(';end')[0];
      expect(Uri.decodeComponent(fallback), storeLink.toString());
    },
  );

  test(
    'Play referrer preserves reserved characters through native parsing',
    () {
      const code = 'AbC/a&b+%2F#part';
      final store = buildPlayStoreLink(
        packageName: 'health.studyu.app',
        inviteCode: code,
      );
      final referrer = store.queryParameters['referrer']!;
      expect(Uri.splitQueryString(referrer)['invite'], code);
      expect(
        parseAndroidDeferredLink(
          inviteCode: null,
          studyId: null,
          referrer: referrer,
        )?.inviteCode,
        code,
      );
      expect(
        parseAndroidDeferredLink(
          inviteCode: code,
          studyId: null,
          referrer: referrer,
        )?.inviteCode,
        code,
      );
    },
  );

  test('public study referrer preserves the study ID', () {
    final store = buildPlayStoreLink(
      packageName: 'health.studyu.app',
      studyId: 'study-1',
    );
    expect(Uri.splitQueryString(store.queryParameters['referrer']!), {
      'study': 'study-1',
    });
  });
}
