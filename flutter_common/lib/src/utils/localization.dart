import 'package:flutter/material.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/src/utils/account_locale.dart';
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
  static const _localLocale = LocalAccountLocale(keyLanguageCode);
  Locale? _appLocale;
  AccountLocaleService? _accountLocaleService;
  AccountLocaleService get _accountLocale => _accountLocaleService ??=
      AccountLocaleService(Supabase.instance.client.auth);
  int _revision = 0;
  bool _disposed = false;
  bool _isPreview = false;

  this : super() {
    _accountLocaleService = accountLocale;
    fetchLocale();
  }

  Locale? get appLocal => _appLocale;

  Future<void> fetchLocale() async {
    if (_isPreview) return;
    final revision = ++_revision;
    final locale = resolveSupportedLocale(
      await _localLocale.read(),
      supportedLocales,
    );
    if (!_isCurrent(revision)) return;
    _appLocale = locale;
    notifyListeners();
  }

  Future<void> synchronizeWithServer() async {
    if (_isPreview) return;
    final revision = ++_revision;
    final userId = _accountLocale.auth.currentUser?.id;
    try {
      final localLocale = resolveSupportedLocale(
        await _localLocale.read(),
        supportedLocales,
      );
      if (!_isCurrentAccount(revision, userId)) return;
      _appLocale = localLocale;
      notifyListeners();
      if (userId == null) return;

      final signedOutChoice = await _localLocale.claimSignedOutChoice(
        userId,
        () => _isCurrentAccount(revision, userId),
      );
      if (!_isCurrentAccount(revision, userId)) return;
      final language = await _accountLocale.read();
      if (!_isCurrentAccount(revision, userId)) return;
      final serverLocale = resolveSupportedLocale(language, supportedLocales);
      if (serverLocale != null) {
        _appLocale = serverLocale;
        await _localLocale.cache(serverLocale.toLanguageTag());
        if (signedOutChoice != null) {
          await _localLocale.completeSignedOutChoice(userId, signedOutChoice);
        }
        if (_isCurrentAccount(revision, userId)) notifyListeners();
        return;
      }

      final selectedLocale = resolveSupportedLocale(
        signedOutChoice,
        supportedLocales,
      );
      if (signedOutChoice != null && selectedLocale != null) {
        _appLocale = selectedLocale;
        await _localLocale.cache(selectedLocale.toLanguageTag());
        if (!_isCurrentAccount(revision, userId)) return;
        notifyListeners();
        if (await _saveToServer(selectedLocale, userId, revision)) {
          await _localLocale.completeSignedOutChoice(userId, signedOutChoice);
        }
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
    _appLocale = supportedLocale;
    if (_isPreview) {
      notifyListeners();
      return;
    }

    final userId = _accountLocale.auth.currentUser?.id;
    await _localLocale.choose(
      supportedLocale?.toLanguageTag(),
      accountId: userId,
    );
    if (!_isCurrentAccount(revision, userId)) return;
    notifyListeners();
    await _saveToServer(supportedLocale, userId, revision);
  }

  bool _isCurrent(int revision) => !_disposed && revision == _revision;

  bool _isCurrentAccount(int revision, String? userId) =>
      _isCurrent(revision) && _accountLocale.auth.currentUser?.id == userId;

  /// A preview has its own display language, even when it uses a real session.
  void enterPreview(String? languageTag) {
    if (_disposed) return;
    _isPreview = true;
    _revision++;
    final locale = resolveSupportedLocale(languageTag, supportedLocales);
    if (locale == null || locale == _appLocale) return;
    _appLocale = locale;
    notifyListeners();
  }

  Future<bool> _saveToServer(
    Locale? locale,
    String? userId,
    int revision,
  ) async {
    if (userId == null || !_isCurrentAccount(revision, userId)) return false;
    try {
      return await _accountLocale.save(locale?.toLanguageTag());
    } catch (e, stackTrace) {
      StudyULogger.warning(
        'Failed to save language to server',
        error: e,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _revision++;
    super.dispose();
  }
}
