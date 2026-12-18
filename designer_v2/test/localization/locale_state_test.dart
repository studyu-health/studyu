import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_designer_v2/localization/account_locale_provider.dart';
import 'package:studyu_designer_v2/localization/locale_providers.dart';
import 'package:studyu_designer_v2/localization/locale_state.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  late _Storage storage;

  setUp(() {
    storage = _Storage();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, storage.handle);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  ProviderContainer createContainer(
    _AuthClient auth, {
    Locale platformLocale = const Locale('en'),
  }) {
    final container = ProviderContainer(
      overrides: [
        accountLocaleProvider.overrideWithValue(AccountLocaleService(auth)),
        supportedLocalesProvider.overrideWith(
          (ref) => const [Locale('en'), Locale('de'), Locale('ko')],
        ),
        platformLocaleProvider.overrideWith((ref) => platformLocale),
      ],
    );
    container.listen(localeStateProvider, (_, _) {});
    addTearDown(() async {
      container.dispose();
      await auth.events.close();
    });
    return container;
  }

  Future<void> settle(ProviderContainer container) async {
    await Future<void>.delayed(Duration.zero);
    await container.pump();
  }

  test(
    'startup prefers the stored account locale over the device locale',
    () async {
      storage.values['lang'] = 'ko';
      final auth = _AuthClient()..locales['first'] = 'de';
      final container = createContainer(auth);

      await settle(container);

      expect(container.read(localeStateProvider).locale, const Locale('de'));
      expect(storage.values['lang'], 'de');
      expect(auth.updates, isEmpty);
    },
  );

  test('signed-out startup restores the local preference', () async {
    storage.values['lang'] = 'ko-KR';
    final auth = _AuthClient()..accountId = null;
    final container = createContainer(auth);

    await settle(container);

    expect(container.read(localeStateProvider).locale, const Locale('ko'));
    expect(auth.reads, 0);
    expect(auth.updates, isEmpty);
  });

  test('a missing account locale leaves the display cache local', () async {
    storage.values['lang'] = 'de';
    final auth = _AuthClient();
    final container = createContainer(auth);

    await settle(container);

    expect(container.read(localeStateProvider).locale, const Locale('de'));
    expect(auth.updates, isEmpty);
  });

  test('a German browser with no explicit choice leaves Auth unset', () async {
    final auth = _AuthClient()..accountId = null;
    final container = createContainer(auth, platformLocale: const Locale('de'));

    await settle(container);
    expect(container.read(localeStateProvider).locale, const Locale('de'));
    expect(storage.values, isEmpty);

    auth.switchAccount('first');
    await settle(container);
    expect(container.read(localeStateProvider).locale, const Locale('de'));
    expect(auth.updates, isEmpty);
    expect(auth.locales['first'], isNull);
  });

  test('switching accounts preserves an unset locale in Auth', () async {
    final auth = _AuthClient()..locales['first'] = 'ko';
    final container = createContainer(auth);

    await settle(container);
    expect(storage.values['lang'], 'ko');

    auth.switchAccount('second');
    await settle(container);
    expect(auth.updates, isEmpty);
    expect(auth.locales['second'], isNull);
  });

  test(
    'an explicit signed-out choice applies once to an unset account',
    () async {
      final auth = _AuthClient()..accountId = null;
      final container = createContainer(auth);
      await settle(container);
      await container
          .read(localeStateProvider.notifier)
          .setLocale(const Locale('de'));

      auth.switchAccount('first');
      await settle(container);
      expect(auth.locales['first'], 'de');
      expect(auth.updates, hasLength(1));

      auth.switchAccount('second');
      await settle(container);
      expect(auth.locales['second'], isNull);
      expect(auth.updates, hasLength(1));
    },
  );

  test(
    'a supported account locale takes precedence over a signed-out choice',
    () async {
      final auth = _AuthClient()
        ..accountId = null
        ..locales['first'] = 'ko';
      final container = createContainer(auth);
      await settle(container);
      await container
          .read(localeStateProvider.notifier)
          .setLocale(const Locale('de'));

      auth.switchAccount('first');
      await settle(container);
      expect(container.read(localeStateProvider).locale, const Locale('ko'));

      auth.switchAccount('second');
      await settle(container);
      expect(auth.locales['second'], isNull);
      expect(auth.updates, isEmpty);
    },
  );

  test('a failed signed-out choice stays with its first account', () async {
    final auth = _AuthClient()..accountId = null;
    final container = createContainer(auth);
    await settle(container);
    await container
        .read(localeStateProvider.notifier)
        .setLocale(const Locale('de'));

    auth.failRead = true;
    auth.switchAccount('first');
    await settle(container);
    expect(auth.locales['first'], isNull);

    auth.failRead = false;
    auth.switchAccount('second');
    await settle(container);
    expect(auth.locales['second'], isNull);
    await container
        .read(localeStateProvider.notifier)
        .setLocale(const Locale('ko'));

    auth.failWrite = true;
    auth.switchAccount('first');
    await settle(container);
    expect(container.read(localeStateProvider).locale, const Locale('de'));
    expect(auth.locales['first'], isNull);

    auth.failWrite = false;
    await container.read(localeStateProvider.notifier).restoreFromStorage();
    expect(auth.locales['first'], 'de');
    expect(auth.locales['second'], 'ko');
  });

  test(
    'an unavailable account read does not overwrite the account locale',
    () async {
      storage.values['lang'] = 'de';
      final auth = _AuthClient()..failRead = true;
      final container = createContainer(auth);

      await settle(container);

      expect(container.read(localeStateProvider).locale, const Locale('de'));
      expect(auth.updates, isEmpty);
    },
  );

  test('sign-in restores the new account locale', () async {
    final auth = _AuthClient()
      ..accountId = null
      ..locales['second'] = 'ko';
    final container = createContainer(auth);
    await settle(container);

    auth.switchAccount('second');
    await settle(container);

    expect(container.read(localeStateProvider).locale, const Locale('ko'));
    expect(storage.values['lang'], 'ko');
    expect(auth.reads, 1);
    expect(auth.updates, isEmpty);
  });

  test(
    'an explicit choice saves through Auth and ignores its userUpdated event',
    () async {
      final auth = _AuthClient()..locales['first'] = 'en';
      final container = createContainer(auth);
      await settle(container);

      await container
          .read(localeStateProvider.notifier)
          .setLocale(const Locale('de', 'AT'));
      await settle(container);

      expect(container.read(localeStateProvider).locale, const Locale('de'));
      expect(storage.values['lang'], 'de');
      expect(auth.updates.single.attributes.data, {'locale': 'de'});
      expect(auth.reads, 1);

      await container
          .read(localeStateProvider.notifier)
          .setLocale(const Locale('fr'));
      expect(container.read(localeStateProvider).locale, const Locale('de'));
      expect(auth.updates, hasLength(1));
    },
  );

  test('a slow startup restore cannot replace a newer user choice', () async {
    final blocker = Completer<void>();
    final auth = _AuthClient()
      ..locales['first'] = 'de'
      ..nextReadBlocker = blocker;
    final container = createContainer(auth);

    await container
        .read(localeStateProvider.notifier)
        .setLocale(const Locale('ko'));
    blocker.complete();
    await settle(container);

    expect(container.read(localeStateProvider).locale, const Locale('ko'));
    expect(storage.values['lang'], 'ko');
    expect(auth.updates.single.attributes.data, {'locale': 'ko'});
  });

  test(
    'a stale account read cannot apply or save a fallback to another account',
    () async {
      storage.values['lang'] = 'en';
      final blocker = Completer<void>();
      final auth = _AuthClient()
        ..locales['first'] = 'de'
        ..locales['second'] = 'ko'
        ..nextReadBlocker = blocker;
      final container = createContainer(auth);

      auth.switchAccount('second');
      await settle(container);
      blocker.complete();
      await settle(container);

      expect(container.read(localeStateProvider).locale, const Locale('ko'));
      expect(storage.values['lang'], 'ko');
      expect(auth.updates, isEmpty);
    },
  );

  test(
    'an account switch also cancels a pending local-storage fallback',
    () async {
      storage.values['lang'] = 'de';
      final blocker = Completer<void>();
      storage.nextReadBlocker = blocker;
      final auth = _AuthClient()..locales['second'] = 'ko';
      final container = createContainer(auth);
      await settle(container);

      auth.switchAccount('second');
      await settle(container);
      blocker.complete();
      await settle(container);

      expect(container.read(localeStateProvider).locale, const Locale('ko'));
      expect(storage.values['lang'], 'ko');
      expect(auth.updates, isEmpty);
    },
  );

  test(
    'disposal cancels the auth listener and ignores a pending restore',
    () async {
      final blocker = Completer<void>();
      final auth = _AuthClient()..nextReadBlocker = blocker;
      final container = createContainer(auth);

      container.dispose();
      blocker.complete();
      await Future<void>.delayed(Duration.zero);

      expect(auth.events.hasListener, isFalse);
      expect(auth.updates, isEmpty);
    },
  );
}

class _Storage() {
  final values = <String, String>{};
  Completer<void>? nextReadBlocker;

  Future<Object?> handle(MethodCall call) async {
    final arguments = call.arguments as Map<dynamic, dynamic>;
    final key = arguments['key'] as String;
    if (call.method == 'read') {
      final value = values[key];
      if (key == 'lang') {
        final blocker = nextReadBlocker;
        nextReadBlocker = null;
        await blocker?.future;
      }
      return value;
    }
    if (call.method == 'write') {
      values[key] = arguments['value'] as String;
      return null;
    }
    if (call.method == 'delete') {
      values.remove(key);
      return null;
    }
    throw UnsupportedError('Unexpected storage method: ${call.method}');
  }
}

class _AuthClient() implements GoTrueClient {
  final events = StreamController<AuthState>.broadcast();
  String? accountId = 'first';
  final locales = <String, String>{};
  final updates = <({String accountId, UserAttributes attributes})>[];
  int reads = 0;
  bool failRead = false;
  bool failWrite = false;
  Completer<void>? nextReadBlocker;

  @override
  Stream<AuthState> get onAuthStateChange => events.stream;

  @override
  User? get currentUser => accountId == null
      ? null
      : User(
          id: accountId!,
          appMetadata: const {},
          userMetadata: {'locale': locales[accountId]},
          aud: 'authenticated',
          createdAt: '',
        );

  void switchAccount(String? id) {
    accountId = id;
    _emit(id == null ? AuthChangeEvent.signedOut : AuthChangeEvent.signedIn);
  }

  void _emit(AuthChangeEvent event) {
    final user = currentUser;
    events.add(
      AuthState(
        event,
        user == null
            ? null
            : Session(
                accessToken: 'test-token',
                tokenType: 'bearer',
                user: user,
              ),
      ),
    );
  }

  @override
  Future<UserResponse> getUser([String? jwt]) async {
    reads++;
    if (failRead) throw StateError('offline');
    final user = currentUser;
    final blocker = nextReadBlocker;
    nextReadBlocker = null;
    await blocker?.future;
    return UserResponse.fromJson(user!.toJson());
  }

  @override
  Future<UserResponse> updateUser(
    UserAttributes attributes, {
    String? emailRedirectTo,
  }) async {
    if (failWrite) throw StateError('offline');
    updates.add((accountId: accountId!, attributes: attributes));
    final metadata = attributes.data! as Map<String, dynamic>;
    locales[accountId!] = metadata['locale'] as String;
    _emit(AuthChangeEvent.userUpdated);
    return UserResponse.fromJson(currentUser!.toJson());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
