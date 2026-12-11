import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
                snapshot.data ?? 'Could not read secure storage.',
              ].join('\n\n'),
        canCopy: true,
      ),
    );
  }

  Future<String> _loadReport() async {
    final keys = await storageLock.synchronized(() async {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final keys = await _androidStorage.invokeListMethod<String>('readKeys');
        return keys!.toSet();
      }
      return (await SecureStorage.storage.readAll()).keys.toSet();
    });
    final accountKeys = {
      supabasePersistSessionKey,
      userEmailKey,
      userPasswordKey,
      selectedSubjectIdKey,
      cacheSubjectKey,
    };
    final otherKeys = keys.difference(accountKeys).map(_keyLabel).toList()
      ..sort();
    return [
      'Secure storage (${keys.length} entries)',
      for (final key in accountKeys)
        '$key: ${keys.contains(key) ? 'PRESENT' : 'MISSING'}',
      ...otherKeys,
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
