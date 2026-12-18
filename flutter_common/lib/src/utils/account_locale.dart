import 'package:gotrue/gotrue.dart';
import 'package:studyu_flutter_common/src/utils/storage.dart';

/// Returns the account language supported by both clients and recovery emails.
String? normalizeAccountLocale(Object? value) {
  if (value is! String) return null;
  final language = value
      .trim()
      .replaceAll('_', '-')
      .split('-')
      .first
      .toLowerCase();
  return const {'en', 'de', 'ko'}.contains(language) ? language : null;
}

/// Separates the display cache from a language explicitly chosen while signed out.
class const LocalAccountLocale(final String key) {
  String get _pendingKey => '$key.pending';
  String _accountPrefix(String accountId) => '$accountId:';

  Future<String?> read() => SecureStorage.read(key);

  Future<void> cache(String languageTag) =>
      SecureStorage.write(key, languageTag);

  Future<void> choose(String? languageTag, {required String? accountId}) =>
      storageLock.synchronized(() async {
        const storage = SecureStorage.storage;
        if (languageTag == null) {
          await storage.delete(key: key);
        } else {
          await storage.write(key: key, value: languageTag);
        }
        if (accountId == null && languageTag != null) {
          await storage.write(key: _pendingKey, value: languageTag);
        } else if (accountId == null) {
          await storage.delete(key: _pendingKey);
        } else {
          final pending = await storage.read(key: _pendingKey);
          if (pending != null &&
              (!pending.contains(':') ||
                  pending.startsWith(_accountPrefix(accountId)))) {
            await storage.delete(key: _pendingKey);
          }
        }
      });

  /// Bind a signed-out choice to one account before any request can fail.
  Future<String?> claimSignedOutChoice(
    String accountId,
    bool Function() isCurrent,
  ) => storageLock.synchronized(() async {
    if (!isCurrent()) return null;
    const storage = SecureStorage.storage;
    final choice = await storage.read(key: _pendingKey);
    if (choice == null || !isCurrent()) return null;
    final prefix = _accountPrefix(accountId);
    if (choice.contains(':')) {
      return choice.startsWith(prefix) ? choice.substring(prefix.length) : null;
    }
    await storage.write(key: _pendingKey, value: '$prefix$choice');
    return choice;
  });

  Future<void> completeSignedOutChoice(String accountId, String choice) =>
      storageLock.synchronized(() async {
        const storage = SecureStorage.storage;
        final boundChoice = '${_accountPrefix(accountId)}$choice';
        if (await storage.read(key: _pendingKey) == boundChoice) {
          await storage.delete(key: _pendingKey);
        }
      });
}

/// Keeps the account language in Auth metadata, where the native mailer reads it.
class AccountLocaleService(final GoTrueClient auth) {
  Future<void> _updates = Future.value();

  Future<String?> read() async {
    final userId = auth.currentUser?.id;
    if (userId == null) return null;

    // Read Auth instead of a cached JWT after the database backfill.
    final response = await auth.getUser();
    if (auth.currentUser?.id != userId || response.user?.id != userId) {
      return null;
    }
    return normalizeAccountLocale(response.user?.userMetadata?['locale']);
  }

  Future<bool> save(String? locale) {
    final language = normalizeAccountLocale(locale);
    if (locale != null && language == null) {
      throw ArgumentError.value(
        locale,
        'locale',
        'Unsupported account language',
      );
    }
    final userId = auth.currentUser?.id;
    if (userId == null) return Future.value(false);

    final operation = _updates.then((_) async {
      // Discard a queued update after an account switch or sign-out.
      if (auth.currentUser?.id != userId) return false;
      await auth.updateUser(UserAttributes(data: {'locale': language}));
      return true;
    });
    _updates = operation.then<void>((_) {}, onError: (_, _) {});
    return operation;
  }
}
