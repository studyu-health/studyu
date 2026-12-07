import 'package:supabase_flutter/supabase_flutter.dart';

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

  Future<void> save(String? locale) {
    final language = normalizeAccountLocale(locale);
    if (locale != null && language == null) {
      throw ArgumentError.value(
        locale,
        'locale',
        'Unsupported account language',
      );
    }
    final userId = auth.currentUser?.id;
    if (userId == null) return Future.value();

    final operation = _updates.then((_) async {
      // Discard a queued update after an account switch or sign-out.
      if (auth.currentUser?.id != userId) return;
      await auth.updateUser(UserAttributes(data: {'locale': language}));
    });
    _updates = operation.then<void>((_) {}, onError: (_, _) {});
    return operation;
  }
}
