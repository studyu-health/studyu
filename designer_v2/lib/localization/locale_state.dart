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

  static const _localLocale = LocalAccountLocale('lang');

  /// Apply a supported locale and save an explicit account preference.
  Future<void> setLocale(Locale locale) async {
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
    final accountId = service.auth.currentUser?.id;
    await Future.wait([
      _localLocale.choose(languageTag, accountId: accountId),
      // Capture the account before waiting for local storage.
      if (accountId != null) _saveAccountLocale(service, languageTag),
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
    String? signedOutChoice;
    var serverReadSucceeded = false;
    try {
      if (accountId != null) {
        signedOutChoice = await _localLocale.claimSignedOutChoice(
          accountId,
          isCurrent,
        );
        if (!isCurrent()) return false;
      }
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
      await _localLocale.cache(serverLocale.toLanguageTag());
      if (accountId != null && signedOutChoice != null) {
        await _localLocale.completeSignedOutChoice(accountId, signedOutChoice);
      }
      return true;
    }

    final localLocale = resolveSupportedLocale(
      await _localLocale.read(),
      supportedLocales,
    );
    if (!isCurrent()) return false;
    final selectedLocale = resolveSupportedLocale(
      signedOutChoice,
      supportedLocales,
    );
    state = LocaleState(
      selectedLocale ??
          localLocale ??
          resolveSupportedLocale(
            platformLocale.toLanguageTag(),
            supportedLocales,
          ) ??
          fallbackLocale,
    );
    if (serverReadSucceeded &&
        accountId != null &&
        signedOutChoice != null &&
        selectedLocale != null) {
      await _localLocale.cache(selectedLocale.toLanguageTag());
      if (!isCurrent()) return false;
      if (await _saveAccountLocale(service, signedOutChoice)) {
        await _localLocale.completeSignedOutChoice(accountId, signedOutChoice);
      }
    }
    return selectedLocale != null || localLocale != null;
  }

  Future<bool> _saveAccountLocale(
    AccountLocaleService service,
    String languageTag,
  ) async {
    try {
      return await service.save(languageTag);
    } catch (_) {
      return false;
    }
  }
}
