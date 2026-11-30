import 'dart:async';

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

  testWidgets('iOS opens on tap then falls back to the store once', (
    tester,
  ) async {
    final changes = StreamController<bool>.broadcast(sync: true);
    final opened = <Uri>[];
    final handoff = MobileAppHandoff(
      navigate: opened.add,
      isPageVisible: () => true,
      visibilityChanges: changes.stream,
    );
    expect(opened, isEmpty);
    handoff.open(appLink: appLink, storeLink: storeLink);
    handoff.open(appLink: appLink, storeLink: storeLink);
    expect(opened, [appLink]);
    await tester.pump(const Duration(seconds: 2));
    expect(opened, [appLink, storeLink]);
    handoff.dispose();
    await changes.close();
  });

  testWidgets('no store redirect when the page is hidden without an event', (
    tester,
  ) async {
    final changes = StreamController<bool>.broadcast(sync: true);
    final opened = <Uri>[];
    final handoff = MobileAppHandoff(
      navigate: opened.add,
      isPageVisible: () => false,
      visibilityChanges: changes.stream,
    );
    handoff.open(appLink: appLink, storeLink: storeLink);
    await tester.pump(const Duration(seconds: 2));
    expect(opened, [appLink]);
    expect(handoff.isOpening, isFalse);
    handoff.dispose();
    await changes.close();
  });

  testWidgets('Android opens the store when an intent is silently ignored', (
    tester,
  ) async {
    final changes = StreamController<bool>.broadcast(sync: true);
    final opened = <Uri>[];
    final handoff = MobileAppHandoff(
      navigate: opened.add,
      isPageVisible: () => true,
      visibilityChanges: changes.stream,
    );
    handoff.open(
      appLink: appLink,
      storeLink: storeLink,
      androidPackageName: 'health.studyu.app',
    );
    final intent = opened.single;
    expect(intent.scheme, 'intent');
    expect(handoff.isOpening, isTrue);
    await tester.pump(const Duration(seconds: 2));
    expect(opened, [intent, storeLink]);
    expect(opened.last.scheme, 'https');
    expect(handoff.isOpening, isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(opened, [intent, storeLink]);
    handoff.dispose();
    await changes.close();
  });

  for (final packageName in [null, 'health.studyu.app']) {
    final platform = packageName == null ? 'iOS' : 'Android';

    testWidgets('$platform cancels the store redirect after hiding', (
      tester,
    ) async {
      final changes = StreamController<bool>.broadcast(sync: true);
      final opened = <Uri>[];
      final handoff = MobileAppHandoff(
        navigate: opened.add,
        isPageVisible: () => true,
        visibilityChanges: changes.stream,
      );
      handoff.open(
        appLink: appLink,
        storeLink: storeLink,
        androidPackageName: packageName,
      );
      changes.add(false);
      changes.add(true);
      await tester.pump(const Duration(seconds: 3));
      expect(opened, hasLength(1));
      expect(opened, isNot(contains(storeLink)));
      expect(handoff.isOpening, isFalse);
      handoff.dispose();
      await changes.close();
    });

    testWidgets('$platform reports store navigation failure and allows retry', (
      tester,
    ) async {
      final changes = StreamController<bool>.broadcast(sync: true);
      var errors = 0;
      final opened = <Uri>[];
      final handoff = MobileAppHandoff(
        navigate: (uri) {
          if (uri == storeLink) throw StateError('Navigation blocked');
          opened.add(uri);
        },
        isPageVisible: () => true,
        visibilityChanges: changes.stream,
      );
      handoff.open(
        appLink: appLink,
        storeLink: storeLink,
        androidPackageName: packageName,
        onFallbackError: () => errors++,
      );
      await tester.pump(const Duration(seconds: 2));
      expect(errors, 1);
      expect(handoff.isOpening, isFalse);
      handoff.open(
        appLink: appLink,
        storeLink: storeLink,
        androidPackageName: packageName,
      );
      expect(opened, [opened.first, opened.first]);
      handoff.dispose();
      await changes.close();
    });

    testWidgets('$platform cancels the store redirect on disposal', (
      tester,
    ) async {
      final changes = StreamController<bool>.broadcast(sync: true);
      final opened = <Uri>[];
      final handoff = MobileAppHandoff(
        navigate: opened.add,
        isPageVisible: () => true,
        visibilityChanges: changes.stream,
      );
      handoff.open(
        appLink: appLink,
        storeLink: storeLink,
        androidPackageName: packageName,
      );
      handoff.dispose();
      await tester.pump(const Duration(seconds: 2));
      expect(opened, hasLength(1));
      expect(opened, isNot(contains(storeLink)));
      await changes.close();
    });
  }
}
