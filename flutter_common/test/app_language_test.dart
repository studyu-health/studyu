import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  const locales = [Locale('en'), Locale('de'), Locale('ko')];
  late _Storage storage;
  late _AuthClient auth;

  AppLanguage createLanguage() {
    final language = AppLanguage(
      locales,
      accountLocale: AccountLocaleService(auth),
    );
    addTearDown(language.dispose);
    return language;
  }

  setUp(() {
    storage = _Storage();
    auth = _AuthClient();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, storage.handle);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('a pending startup read cannot replace an explicit choice', () async {
    storage.readGate = Completer<void>();
    final language = createLanguage();
    await storage.readStarted.future;
    final change = language.changeLanguage(const Locale('de'));
    storage.readGate!.complete();
    await change;

    expect(language.appLocal, const Locale('de'));
    expect(storage.language, 'de');
    expect(auth.updates.single.data, {'locale': 'de'});
  });

  test(
    'device language clears preferences during a pending startup read',
    () async {
      storage.readGate = Completer<void>();
      final language = createLanguage();
      await storage.readStarted.future;
      final change = language.changeLanguage(null);
      storage.readGate!.complete();
      await change;

      expect(language.appLocal, isNull);
      expect(storage.language, isNull);
      expect(auth.updates.single.data, {'locale': null});
    },
  );

  test('a pending Auth read cannot replace a newer explicit choice', () async {
    final language = createLanguage();
    await language.fetchLocale();
    auth.readGate = Completer<void>();
    final sync = language.synchronizeWithServer();
    await auth.readStarted.future;
    await language.changeLanguage(const Locale('de'));
    auth.readGate!.complete();
    await sync;

    expect(language.appLocal, const Locale('de'));
    expect(storage.language, 'de');
    expect(auth.updates.single.data, {'locale': 'de'});
  });

  test(
    'a change cannot move to another account during a storage write',
    () async {
      final language = createLanguage();
      await language.fetchLocale();
      storage.writeGate = Completer<void>();
      final change = language.changeLanguage(const Locale('de'));
      await storage.writeStarted.future;
      auth.accountId = 'another-user';
      storage.writeGate!.complete();
      await change;

      expect(auth.updates, isEmpty);
    },
  );

  test('sync captures the account before reading local storage', () async {
    final language = createLanguage();
    await language.fetchLocale();
    storage.readStarted = Completer<void>();
    storage.readGate = Completer<void>();
    final sync = language.synchronizeWithServer();
    await storage.readStarted.future;
    auth.accountId = 'another-user';
    storage.readGate!.complete();
    await sync;

    expect(auth.reads, 0);
    expect(auth.updates, isEmpty);
  });

  test('overlapping choices keep the latest locale in all stores', () async {
    final language = createLanguage();
    await language.fetchLocale();
    storage.writeGate = Completer<void>();
    final first = language.changeLanguage(const Locale('de'));
    await storage.writeStarted.future;
    final second = language.changeLanguage(const Locale('ko'));
    storage.writeGate!.complete();
    await Future.wait([first, second]);

    expect(language.appLocal, const Locale('ko'));
    expect(storage.language, 'ko');
    expect(auth.updates.single.data, {'locale': 'ko'});
  });

  test('device language clears the local and Auth preference', () async {
    final language = createLanguage();
    await language.fetchLocale();
    await language.changeLanguage(null);

    expect(language.appLocal, isNull);
    expect(storage.language, isNull);
    expect(auth.updates.single.data, {'locale': null});
  });

  test(
    'a previous account language can display without changing Auth',
    () async {
      final language = createLanguage();
      auth.locales['user-id'] = 'ko';
      await language.synchronizeWithServer();
      expect(language.appLocal, const Locale('ko'));

      auth.accountId = 'another-user';
      await language.synchronizeWithServer();

      expect(language.appLocal, const Locale('ko'));
      expect(auth.locales['another-user'], isNull);
      expect(auth.updates, isEmpty);
    },
  );

  test(
    'an explicit signed-out choice applies once to an unset account',
    () async {
      auth.accountId = null;
      final language = createLanguage();
      await language.changeLanguage(const Locale('de'));

      auth.accountId = 'first';
      await language.synchronizeWithServer();
      expect(auth.locales['first'], 'de');
      expect(auth.updates, hasLength(1));

      auth.accountId = 'second';
      await language.synchronizeWithServer();
      expect(auth.locales['second'], isNull);
      expect(auth.updates, hasLength(1));
    },
  );

  test('a failed signed-out choice stays with its first account', () async {
    auth.accountId = null;
    final language = createLanguage();
    await language.changeLanguage(const Locale('de'));

    auth.accountId = 'first';
    auth.failWrite = true;
    await language.synchronizeWithServer();
    expect(auth.locales['first'], isNull);

    auth.accountId = 'second';
    auth.failWrite = false;
    await language.synchronizeWithServer();
    expect(auth.locales['second'], isNull);
    await language.changeLanguage(const Locale('ko'));

    auth.accountId = 'first';
    await language.synchronizeWithServer();
    expect(auth.locales['first'], 'de');
    expect(language.appLocal, const Locale('de'));
    expect(auth.locales['second'], 'ko');
  });

  test(
    'a read that completes after disposal does not notify listeners',
    () async {
      storage.readGate = Completer<void>();
      final language = AppLanguage(
        locales,
        accountLocale: AccountLocaleService(auth),
      );
      var notifications = 0;
      language.addListener(() => notifications++);
      await storage.readStarted.future;
      language.dispose();
      storage.readGate!.complete();
      await SecureStorage.containsKey(AppLanguage.keyLanguageCode);

      expect(notifications, 0);
    },
  );
}

class _Storage() {
  final values = <String, String>{AppLanguage.keyLanguageCode: 'en'};
  String? get language => values[AppLanguage.keyLanguageCode];
  Completer<void>? readGate;
  Completer<void>? writeGate;
  Completer<void> readStarted = Completer<void>();
  final writeStarted = Completer<void>();

  Future<Object?> handle(MethodCall call) async {
    final arguments = call.arguments as Map;
    final key = arguments['key'] as String;
    switch (call.method) {
      case 'read':
        final value = values[key];
        if (key == AppLanguage.keyLanguageCode) {
          if (!readStarted.isCompleted) readStarted.complete();
          await readGate?.future;
        }
        return value;
      case 'write':
        if (key == AppLanguage.keyLanguageCode) {
          if (!writeStarted.isCompleted) writeStarted.complete();
          await writeGate?.future;
        }
        values[key] = arguments['value'] as String;
        return null;
      case 'delete':
        values.remove(key);
        return null;
      case 'containsKey':
        return values.containsKey(key);
      default:
        throw StateError('Unexpected storage call: ${call.method}');
    }
  }
}

class _AuthClient() implements GoTrueClient {
  String? accountId = 'user-id';
  final locales = <String, String?>{'user-id': 'en'};
  final updates = <UserAttributes>[];
  int reads = 0;
  bool failWrite = false;
  Completer<void>? readGate;
  final readStarted = Completer<void>();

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

  @override
  Future<UserResponse> getUser([String? jwt]) async {
    reads++;
    final user = currentUser;
    if (!readStarted.isCompleted) readStarted.complete();
    await readGate?.future;
    return UserResponse.fromJson(user?.toJson() ?? {});
  }

  @override
  Future<UserResponse> updateUser(
    UserAttributes attributes, {
    String? emailRedirectTo,
  }) async {
    if (failWrite) throw StateError('offline');
    updates.add(attributes);
    locales[accountId!] = (attributes.data! as Map)['locale'] as String?;
    return UserResponse.fromJson(currentUser?.toJson() ?? {});
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
