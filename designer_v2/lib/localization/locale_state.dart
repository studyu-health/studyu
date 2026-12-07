import 'dart:async';

import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:studyu_designer_v2/constants.dart';
import 'package:studyu_designer_v2/localization/account_locale_provider.dart';
import 'package:studyu_designer_v2/localization/locale_providers.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';

part 'locale_state.g.dart';

Locale fallbackLocale = Locale(
  Config.defaultLocale.first,
  Config.defaultLocale.last,
);

@immutable
class const LocaleState(final Locale locale) {
  LocaleState copyWith({Locale? locale}) {
    return LocaleState(locale ?? this.locale);
  }
}

@riverpod
class LocaleStateNotifier() extends _$LocaleStateNotifier {
  int _revision = 0;

  @override
  LocaleState build() {
    final service = ref.watch(accountLocaleProvider);
    var accountId = service.auth.currentUser?.id;
    final subscription = service.auth.onAuthStateChange.listen((_) {
      final nextAccountId = service.auth.currentUser?.id;
      if (accountId == nextAccountId) return;
      accountId = nextAccountId;
      unawaited(restoreFromStorage());
    });
    ref.onDispose(subscription.cancel);
    unawaited(restoreFromStorage());
    return LocaleState(fallbackLocale);
  }

  static const _localStorageKey = 'lang';

  /// Apply a supported locale and save an explicit account preference.
  Future<void> setLocale(Locale locale, {bool persistToServer = true}) async {
    final supportedLocale = resolveSupportedLocale(
      locale.toLanguageTag(),
      ref.read(supportedLocalesProvider),
    );
    if (supportedLocale == null) return;

    // A user choice takes precedence over an earlier asynchronous restore.
    _revision++;
    state = LocaleState(supportedLocale);
    final languageTag = supportedLocale.toLanguageTag();
    final service = ref.read(accountLocaleProvider);
    await Future.wait([
      SecureStorage.write(_localStorageKey, languageTag),
      // Capture the account before waiting for local storage.
      if (persistToServer) _saveAccountLocale(service, languageTag),
    ]);
  }

  /// Restore Locale from the server, local storage, or platform settings.
  Future<bool> restoreFromStorage() async {
    final revision = ++_revision;
    final service = ref.read(accountLocaleProvider);
    final accountId = service.auth.currentUser?.id;
    final supportedLocales = ref.read(supportedLocalesProvider);
    final platformLocale = ref.read(platformLocaleProvider);

    bool isCurrent() =>
        ref.mounted &&
        revision == _revision &&
        accountId == service.auth.currentUser?.id;

    String? storedLanguage;
    var serverReadSucceeded = false;
    try {
      storedLanguage = await service.read();
      serverReadSucceeded = true;
    } catch (_) {}
    if (!isCurrent()) return false;

    final serverLocale = resolveSupportedLocale(
      storedLanguage,
      supportedLocales,
    );
    if (serverLocale != null) {
      state = LocaleState(serverLocale);
      await save();
      return true;
    }

    final loadedState = await load();
    if (!isCurrent()) return false;
    if (loadedState != null) {
      state = loadedState;
      // An unavailable server is not evidence that the account has no locale.
      if (serverReadSucceeded && accountId != null) {
        await _saveAccountLocale(service, loadedState.locale.toLanguageTag());
      }
      return true;
    }

    await setLocale(platformLocale, persistToServer: false);
    return false;
  }

  Future<LocaleState?> load() async {
    final supportedLocales = ref.read(supportedLocalesProvider);
    final locale = resolveSupportedLocale(
      await SecureStorage.read(_localStorageKey),
      supportedLocales,
    );
    return locale == null ? null : LocaleState(locale);
  }

  Future<void> save() async {
    await SecureStorage.write(_localStorageKey, state.locale.toLanguageTag());
  }

  Future<void> _saveAccountLocale(
    AccountLocaleService service,
    String languageTag,
  ) async {
    try {
      await service.save(languageTag);
    } catch (_) {}
  }
}
