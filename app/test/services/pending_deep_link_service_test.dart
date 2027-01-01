import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/services/deep_link_service.dart';
import 'package:studyu_app/services/deferred_link_service.dart';
import 'package:studyu_app/services/pending_deep_link_service.dart';
import 'package:studyu_core/core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final storage = <String, String>{};

  setUp(() {
    storage.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          final arguments = call.arguments as Map<Object?, Object?>;
          final key = arguments['key'] as String?;
          return switch (call.method) {
            'write' => storage[key!] = arguments['value']! as String,
            'read' => storage[key],
            'delete' => storage.remove(key),
            _ => throw UnimplementedError(call.method),
          };
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('pending invite survives onboarding and a new app state', () async {
    const code = 'AbC%2F123';
    await PendingDeepLinkService.persist(inviteCode: code);
    await channel.invokeMethod<void>('write', {
      'key': 'onboarded',
      'value': 'true',
    });
    await channel.invokeMethod<void>('write', {
      'key': 'has_processed_deferred_link',
      'value': 'true',
    });
    final stored = await PendingDeepLinkService.readStorage();
    final restored = pendingDeferredLinkFromStorageValues(
      inviteCode: stored.inviteCode,
      studyId: stored.studyId,
    );
    expect(restored?.inviteCode, code);
    final newState = AppState();
    PendingDeepLinkService.storeInState(
      state: newState,
      study: Study('study-1', 'owner-1'),
      inviteCode: restored!.inviteCode,
    );
    expect(newState.hasPendingDeepLink, isTrue);
    expect(newState.inviteCode, code);
  });

  test(
    'pending links retain the resolved code across authentication',
    () async {
      addTearDown(DeepLinkService.resetTestOverrides);
      final study = Study('study-1', 'owner-1');
      DeepLinkService.fetchInviteForDeepLink = (_) async => (
        StudyInvite(
          'DEMO-AB12CD',
          study.id,
          preselectedInterventionIds: ['b', 'a'],
        ),
        study,
      );
      final pending = await DeepLinkService.processDeepLink(
        studyId: null,
        inviteCode: ' DeMo-ab12Cd ',
        isAuthenticated: false,
      ) as DeepLinkNeedsAuth;
      await PendingDeepLinkService.persist(inviteCode: pending.inviteCode);
      final stored = await PendingDeepLinkService.readStorage();
      expect(stored.inviteCode, 'DEMO-AB12CD');
      final state = AppState();
      PendingDeepLinkService.storeInState(
        state: state,
        study: pending.study,
        inviteCode: stored.inviteCode,
        preselectedInterventionIds: pending.preselectedInterventionIds,
      );
      expect(state.inviteCode, 'DEMO-AB12CD');
      expect(state.preselectedInterventionIds, ['b', 'a']);
    },
  );

  test('clear removes a pending invite from memory and storage', () async {
    final state = AppState()
      ..setPendingDeepLink(
        study: Study('study-1', 'owner-1'),
        inviteCode: 'invite-1',
        preselectedInterventionIds: ['intervention-1'],
      );
    await PendingDeepLinkService.persist(inviteCode: 'invite-1');

    await PendingDeepLinkService.clear(state);

    expect(state.hasPendingDeepLink, isFalse);
    expect(state.selectedStudy, isNull);
    expect(state.inviteCode, isNull);
    expect(state.preselectedInterventionIds, isNull);
    expect(await PendingDeepLinkService.readStorage(), (
      studyId: null,
      inviteCode: null,
    ));
  });
}
