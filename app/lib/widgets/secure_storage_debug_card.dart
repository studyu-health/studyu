import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/widgets/debug_information_card.dart';
import 'package:studyu_core/core.dart' show StudyUAnalytics;
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show supabasePersistSessionKey;

class const SecureStorageDebugCard({
  super.key,
  final String? cachedInformation,
  final bool isLoadingCachedInformation = false,
}) extends StatefulWidget {
  @override
  State<SecureStorageDebugCard> createState() => _SecureStorageDebugCardState();
}

class _SecureStorageDebugCardState() extends State<SecureStorageDebugCard> {
  static const _androidStorage = MethodChannel(
    'health.studyu.app/secure_storage_diagnostics',
  );
  late final Future<String> _report = _loadReport();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _report,
      builder: (context, snapshot) => DebugInformationCard(
        information:
            widget.isLoadingCachedInformation ||
                snapshot.connectionState != ConnectionState.done
            ? null
            : [
                if (widget.cachedInformation case final information?)
                  information.trimRight(),
                snapshot.data ??
                    AppLocalizations.of(context)!.secure_storage_read_failed,
              ].join('\n\n'),
        canCopy: true,
      ),
    );
  }

  Future<String> _loadReport() async {
    final accountKeys = {
      supabasePersistSessionKey,
      userEmailKey,
      userPasswordKey,
      selectedSubjectIdKey,
      cacheSubjectKey,
    };
    final Set<String> presentKeys;
    Set<String>? keys;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      keys = (await _androidStorage.invokeListMethod<String>('readKeys'))!
          .toSet();
      presentKeys = keys.intersection(accountKeys);
    } else {
      // containsKey() does not decrypt, so an unreadable value elsewhere
      // cannot hide the account keys.
      presentKeys = {
        for (final key in accountKeys)
          if (await SecureStorage.containsKey(key)) key,
      };
      try {
        final values = await storageLock.synchronized(
          SecureStorage.storage.readAll,
        );
        keys = {...values.keys, ...presentKeys};
      } catch (_) {
        keys = null;
      }
    }
    final otherKeys = keys?.difference(accountKeys).map(_keyLabel).toList()
      ?..sort();
    // Support staff read this report, so it stays in English in all locales.
    return [
      if (keys == null)
        'Secure storage (could not list other entries)'
      else
        'Secure storage (${keys.length} entries)',
      for (final key in accountKeys)
        '$key: ${presentKeys.contains(key) ? 'PRESENT' : 'MISSING'}',
      ...?otherKeys,
    ].join('\n');
  }

  String _keyLabel(String key) {
    const publicKeys = {
      'dashboard_showcase_completed',
      'debug_install_referrer',
      'has_processed_deferred_link',
      'onboarded',
      'pending_deferred_link_invite',
      'pending_deferred_link_study',
      'selected_study_object_id',
      AppLanguage.keyLanguageCode,
      StudyUAnalytics.keyStudyUAnalytics,
    };
    if (publicKeys.contains(key)) return key;

    // Keep key families visible without copying their subject or user IDs.
    const prefixes = [
      'date_format_dirty_',
      'time_format_dirty_',
      'date_format_',
      'time_format_',
      'fitbit_credentials_',
      'recovery_phrase_pending_',
    ];
    for (final prefix in prefixes) {
      if (key.startsWith(prefix)) return '$prefix[redacted]';
    }
    return '[Unrecognized key]';
  }
}
