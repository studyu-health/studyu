import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('normalizes supported account languages and regional tags', () {
    for (final entry in {
      'en': 'en',
      'en-GB': 'en',
      'de-DE': 'de',
      'de_AT': 'de',
      ' KO-kr ': 'ko',
      'ko': 'ko',
    }.entries) {
      expect(normalizeAccountLocale(entry.key), entry.value);
    }
  });

  test('missing, unsupported, and malformed metadata have no preference', () {
    for (final value in <Object?>[
      null,
      '',
      'fr',
      42,
      true,
      ['de'],
      {'lang': 'de'},
    ]) {
      expect(normalizeAccountLocale(value), isNull);
    }
  });

  test(
    'reads fresh Auth metadata after a backfill instead of cached metadata',
    () async {
      final auth = _AuthClient()
        ..serverMetadata = {'locale': 'de-DE', 'name': 'Example'};
      final service = AccountLocaleService(auth);

      expect(await service.read(), 'de');
      expect(auth.reads, 1);
      expect(auth.updates, isEmpty);
    },
  );

  test('writes only canonical locale through updateUser', () async {
    final auth = _AuthClient();
    await AccountLocaleService(auth).save('ko_KR');

    expect(auth.updates.single.toJson(), {
      'data': {'locale': 'ko'},
    });
  });

  test(
    'clears explicit preference and rejects unsupported languages',
    () async {
      final auth = _AuthClient();
      final service = AccountLocaleService(auth);
      await service.save(null);
      expect(auth.updates.single.data, {'locale': null});
      expect(() => service.save('fr'), throwsArgumentError);
      expect(auth.updates, hasLength(1));
    },
  );

  test('signed-out clients perform no Auth request', () async {
    final auth = _AuthClient()..accountId = null;
    final service = AccountLocaleService(auth);
    expect(await service.read(), isNull);
    await service.save('de');
    expect(auth.reads, 0);
    expect(auth.updates, isEmpty);
  });

  test('serializes overlapping language changes', () async {
    final auth = _AuthClient()..updateBlocker = Completer<void>();
    final service = AccountLocaleService(auth);
    final first = service.save('de');
    final second = service.save('ko');
    await Future<void>.delayed(Duration.zero);
    expect(auth.updates, hasLength(1));

    auth.updateBlocker!.complete();
    await Future.wait([first, second]);
    expect(auth.updates.map((update) => update.data), [
      {'locale': 'de'},
      {'locale': 'ko'},
    ]);
  });

  test('discards queued updates after an account switch', () async {
    final auth = _AuthClient()..updateBlocker = Completer<void>();
    final service = AccountLocaleService(auth);
    final first = service.save('de');
    final second = service.save('ko');
    await Future<void>.delayed(Duration.zero);
    auth.accountId = 'another-user';
    auth.updateBlocker!.complete();
    await Future.wait([first, second]);
    expect(auth.updates, hasLength(1));
  });

  test('discards a read that completes after an account switch', () async {
    final auth = _AuthClient()..readBlocker = Completer<void>();
    final service = AccountLocaleService(auth);
    final pending = service.read();
    auth.accountId = 'another-user';
    auth.readBlocker!.complete();
    expect(await pending, isNull);
  });

  test('a failed update does not block the next language change', () async {
    final auth = _AuthClient()..failNextUpdate = true;
    final service = AccountLocaleService(auth);
    await expectLater(service.save('de'), throwsStateError);
    await service.save('ko');
    expect(auth.updates.last.data, {'locale': 'ko'});
  });
}

class _AuthClient() implements GoTrueClient {
  String? accountId = 'user-id';
  Map<String, dynamic> serverMetadata = {'locale': 'ko'};
  final updates = <UserAttributes>[];
  int reads = 0;
  bool failNextUpdate = false;
  Completer<void>? readBlocker;
  Completer<void>? updateBlocker;

  @override
  User? get currentUser => accountId == null
      ? null
      : User(
          id: accountId!,
          appMetadata: const {},
          userMetadata: const {'locale': 'en'},
          aud: 'authenticated',
          createdAt: '',
        );

  @override
  Future<UserResponse> getUser([String? jwt]) async {
    reads++;
    final id = accountId;
    await readBlocker?.future;
    return UserResponse.fromJson({
      'id': id,
      'app_metadata': <String, dynamic>{},
      'user_metadata': serverMetadata,
      'aud': 'authenticated',
      'created_at': '',
    });
  }

  @override
  Future<UserResponse> updateUser(
    UserAttributes attributes, {
    String? emailRedirectTo,
  }) async {
    updates.add(attributes);
    if (failNextUpdate) {
      failNextUpdate = false;
      throw StateError('offline');
    }
    await updateBlocker?.future;
    return UserResponse.fromJson(currentUser?.toJson() ?? {});
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
