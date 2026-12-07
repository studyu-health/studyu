import 'package:flutter/material.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/src/utils/account_locale.dart';
import 'package:studyu_flutter_common/src/utils/storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Locale? resolveSupportedLocale(String? value, List<Locale> supportedLocales) {
  if (value == null || value.isEmpty) return null;

  final parts = value.replaceAll('_', '-').split('-');
  final languageCode = parts.first.toLowerCase();
  final countryCode = parts.length > 1 ? parts.last.toUpperCase() : null;

  for (final locale in supportedLocales) {
    if (locale.languageCode == languageCode &&
        locale.countryCode == countryCode) {
      return locale;
    }
  }

  for (final locale in supportedLocales) {
    if (locale.languageCode == languageCode) return locale;
  }
  return null;
}

class AppLanguage(
  final List<Locale> supportedLocales, {
  AccountLocaleService? accountLocale,
}) extends ChangeNotifier {
  static const String keyLanguageCode = 'language_code';
  Locale? _appLocale;
  AccountLocaleService? _accountLocaleService;
  AccountLocaleService get _accountLocale => _accountLocaleService ??=
      AccountLocaleService(Supabase.instance.client.auth);
  int _revision = 0;
  bool _disposed = false;

  this : super() {
    _accountLocaleService = accountLocale;
    fetchLocale();
  }

  Locale? get appLocal => _appLocale;

  Future<void> fetchLocale() async {
    final revision = ++_revision;
    final locale = resolveSupportedLocale(
      await SecureStorage.read(keyLanguageCode),
      supportedLocales,
    );
    if (!_isCurrent(revision)) return;
    _appLocale = locale;
    notifyListeners();
  }

  Future<void> synchronizeWithServer() async {
    final revision = ++_revision;
    final userId = _accountLocale.auth.currentUser?.id;
    try {
      final localLocale = resolveSupportedLocale(
        await SecureStorage.read(keyLanguageCode),
        supportedLocales,
      );
      if (!_isCurrentAccount(revision, userId)) return;
      _appLocale = localLocale;
      notifyListeners();
      if (userId == null) return;

      final language = await _accountLocale.read();
      if (!_isCurrentAccount(revision, userId)) return;
      final serverLocale = resolveSupportedLocale(language, supportedLocales);
      if (serverLocale != null) {
        await _setLocalLocale(serverLocale);
        if (_isCurrentAccount(revision, userId)) notifyListeners();
        return;
      }

      if (_appLocale != null) {
        await _saveToServer(_appLocale, userId, revision);
      }
    } catch (e, stackTrace) {
      StudyULogger.warning(
        'Failed to synchronize language with server',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> changeLanguage(Locale? locale) async {
    final supportedLocale = locale == null
        ? null
        : resolveSupportedLocale(locale.toLanguageTag(), supportedLocales);
    if (locale != null && supportedLocale == null) return;

    // An explicit choice invalidates pending startup and server reads.
    final revision = ++_revision;
    final userId = _accountLocale.auth.currentUser?.id;
    await _setLocalLocale(supportedLocale);
    if (!_isCurrentAccount(revision, userId)) return;
    notifyListeners();
    await _saveToServer(supportedLocale, userId, revision);
  }

  bool _isCurrent(int revision) => !_disposed && revision == _revision;

  bool _isCurrentAccount(int revision, String? userId) =>
      _isCurrent(revision) && _accountLocale.auth.currentUser?.id == userId;

  Future<void> _setLocalLocale(Locale? locale) async {
    _appLocale = locale;
    if (locale == null) {
      await SecureStorage.delete(keyLanguageCode);
    } else {
      await SecureStorage.write(keyLanguageCode, locale.toLanguageTag());
    }
  }

  Future<void> _saveToServer(
    Locale? locale,
    String? userId,
    int revision,
  ) async {
    if (userId == null || !_isCurrentAccount(revision, userId)) return;
    try {
      await _accountLocale.save(locale?.toLanguageTag());
    } catch (e, stackTrace) {
      StudyULogger.warning(
        'Failed to save language to server',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _revision++;
    super.dispose();
  }
}
