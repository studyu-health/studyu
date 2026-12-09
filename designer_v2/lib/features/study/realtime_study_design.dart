import 'dart:async';

import 'package:collection/collection.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class const StudyDesignConflict() implements Exception;

class const StudyDesignUnavailable() implements Exception;

const _designFields = {
  'title',
  'description',
  'contact',
  'icon_name',
  'questionnaire',
  'eligibility_criteria',
  'consent',
  'interventions',
  'observations',
  'schedule',
  'report_specification',
};

const _equality = DeepCollectionEquality();
final _rawDesigns = Expando<Map<String, dynamic>>();

Study studyWithRawDesign(Study study, Map<String, dynamic> json) {
  _rawDesigns[study] = _designFields.every(json.containsKey)
      ? _designFromJson(json)
      : null;
  return study;
}

Map<String, dynamic> _designFromJson(Map<String, dynamic> json) => {
  for (final field in _designFields) field: json[field],
};

class StudyDesignSnapshot({
  required final int revision,
  required final Map<String, dynamic> design,
}) {
  factory fromJson(Map<String, dynamic> json) {
    final design = json['design'] as Map<String, dynamic>;
    if (!_designFields.every(design.containsKey)) {
      throw const FormatException('Incomplete study design');
    }
    return StudyDesignSnapshot(
      revision: json['revision'] as int,
      design: _designFromJson(design),
    );
  }

  Study applyTo(Study study) {
    final updated =
        Study.fromJson({...study.toJson(), ...design})
            .copyJsonIgnoredAttributes(from: study, createdAt: true)
          ..fitbitCredentials = study.fitbitCredentials;
    return studyWithRawDesign(updated, design);
  }

  bool matches(Study study) {
    final stored = _rawDesigns[study];
    if (stored != null) return _equality.equals(stored, design);
    return _equality.equals(
      _designFromJson(study.toJson()),
      _designFromJson(applyTo(study).toJson()),
    );
  }
}

class StudyDesignWrite(
  final StudyDesignSnapshot snapshot, {
  required final bool conflict,
});

class const StudyDesignNotice({
  final int? revision,
  final bool refreshAccess = false,
  final bool fetchDesign = true,
});

abstract interface class StudyDesignTransport() {
  Future<StudyDesignSnapshot?> fetch();
  Future<StudyDesignWrite> save(
    Map<String, dynamic> base,
    Map<String, dynamic> edited,
  );

  Stream<StudyDesignNotice> watch();
}

class SupabaseStudyDesignTransport(
  final SupabaseClient client,
  final StudyID studyId,
  final String accountId,
) implements StudyDesignTransport {
  bool get isCurrentAccount => client.auth.currentUser?.id == accountId;

  void _requireCurrentAccount() {
    if (!isCurrentAccount) throw const StudyDesignUnavailable();
  }

  @override
  Future<StudyDesignSnapshot?> fetch() async {
    _requireCurrentAccount();
    final result = await client.rpc<Map<String, dynamic>?>(
      'get_realtime_study_design',
      params: {'study_uuid': studyId},
    );
    _requireCurrentAccount();
    return result == null ? null : StudyDesignSnapshot.fromJson(result);
  }

  @override
  Future<StudyDesignWrite> save(
    Map<String, dynamic> base,
    Map<String, dynamic> edited,
  ) async {
    _requireCurrentAccount();
    final result = await client.rpc<Map<String, dynamic>>(
      'save_realtime_study_design',
      params: {
        'study_uuid': studyId,
        'base_design': base,
        'edited_design': edited,
      },
    );
    _requireCurrentAccount();
    return StudyDesignWrite(
      StudyDesignSnapshot.fromJson(result),
      conflict: result['conflict'] as bool,
    );
  }

  @override
  Stream<StudyDesignNotice> watch() {
    RealtimeChannel? channel;
    var listening = true;
    DateTime? lastFailedAccessCheck;
    late final StreamController<StudyDesignNotice> notices;
    notices = StreamController<StudyDesignNotice>(
      onListen: () {
        if (!isCurrentAccount) return;
        channel = client.channel(
          'study-design:$studyId',
          opts: const RealtimeChannelConfig(private: true),
        );
        channel!
            .onBroadcast(
              event: 'design_changed',
              callback: (message) {
                final payload = message['payload'];
                final revision = payload is Map ? payload['revision'] : null;
                if (revision is int && isCurrentAccount && listening) {
                  notices.add(StudyDesignNotice(revision: revision));
                }
              },
            )
            .onBroadcast(
              event: 'access_changed',
              callback: (_) {
                if (isCurrentAccount && listening) {
                  notices.add(const StudyDesignNotice(refreshAccess: true));
                }
              },
            )
            .subscribe((status, error) {
              if (!isCurrentAccount || !listening) return;
              switch (status) {
                case RealtimeSubscribeStatus.subscribed:
                  lastFailedAccessCheck = null;
                  notices.add(const StudyDesignNotice(refreshAccess: true));
                case RealtimeSubscribeStatus.channelError:
                case RealtimeSubscribeStatus.timedOut:
                  notices.addError(error ?? const StudyDesignUnavailable());
                  final now = DateTime.now();
                  final last = lastFailedAccessCheck;
                  if (last == null ||
                      now.difference(last) >= const Duration(seconds: 10)) {
                    lastFailedAccessCheck = now;
                    notices.add(
                      const StudyDesignNotice(
                        refreshAccess: true,
                        fetchDesign: false,
                      ),
                    );
                  }
                case RealtimeSubscribeStatus.closed:
                  break;
              }
            });
      },
      onCancel: () async {
        listening = false;
        final activeChannel = channel;
        if (activeChannel != null) await client.removeChannel(activeChannel);
      },
    );
    return notices.stream;
  }

  Future<void> createDraft(Study study) async {
    _requireCurrentAccount();
    try {
      await client.from(Study.tableName).insert(study.toJson());
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow;
    }
    _requireCurrentAccount();
  }

  Future<void> publish({
    required int revision,
    required Participation participation,
    required bool toRegistry,
  }) async {
    _requireCurrentAccount();
    final published = await client.rpc<bool>(
      'publish_realtime_study_design',
      params: {
        'study_uuid': studyId,
        'expected_revision': revision,
        'expected_participation': participation.name,
        'to_registry': toRegistry,
      },
    );
    _requireCurrentAccount();
    if (!published) throw const StudyDesignConflict();
  }

  Future<void> saveParticipation(
    Participation base,
    Participation edited,
  ) async {
    _requireCurrentAccount();
    final table = client.from(Study.tableName);
    final row = await table
        .update({'participation': edited.name})
        .eq('id', studyId)
        .eq('user_id', accountId)
        .eq('status', StudyStatus.draft.name)
        .eq('participation', base.name)
        .select('id')
        .maybeSingle();
    _requireCurrentAccount();
    if (row != null) return;

    final unchanged = await table
        .select('id')
        .eq('id', studyId)
        .eq('user_id', accountId)
        .eq('status', StudyStatus.draft.name)
        .eq('participation', edited.name)
        .maybeSingle();
    _requireCurrentAccount();
    if (unchanged == null) throw const StudyDesignConflict();
  }

  Future<void> saveSettings(Study study) async {
    _requireCurrentAccount();
    await client
        .from(Study.tableName)
        .update({
          'registry_published': study.registryPublished,
          'result_sharing': study.resultSharing.name,
        })
        .eq('id', studyId)
        .select('id')
        .single();
    _requireCurrentAccount();
  }
}

class RealtimeStudyDesign({
  required final StudyDesignTransport transport,
  required final void Function(StudyDesignSnapshot snapshot) onSnapshot,
  required final Future<void> Function() reloadStudy,
  required final void Function(Object error, StackTrace stackTrace)
  onRefreshError,
}) {
  StreamSubscription<StudyDesignNotice>? _subscription;
  Future<void> _tail = Future.value();
  int? _revision;
  bool _disposed = false;

  void start() {
    _subscription = transport.watch().listen(
      _scheduleRefresh,
      onError: onRefreshError,
    );
    _scheduleRefresh(const StudyDesignNotice());
  }

  void _scheduleRefresh(StudyDesignNotice notice) {
    final revision = notice.revision;
    if (_disposed || (revision != null && revision <= (_revision ?? -1))) {
      return;
    }
    unawaited(
      _enqueue(() async {
        if (revision != null && revision <= (_revision ?? -1)) return;
        try {
          if (notice.refreshAccess) {
            await reloadStudy();
            _requireActive();
          }
          if (notice.fetchDesign) await _fetch();
        } catch (error, stackTrace) {
          if (!_disposed) onRefreshError(error, stackTrace);
        }
      }).onError<StudyDesignUnavailable>((_, _) {}),
    );
  }

  Future<StudyDesignSnapshot?> _fetch() async {
    final snapshot = await transport.fetch();
    _requireActive();
    if (snapshot == null) {
      await reloadStudy();
    } else {
      _accept(snapshot);
    }
    return snapshot;
  }

  Future<StudyDesignSnapshot> save({
    required Study base,
    required Study edited,
    Future<void> Function()? saveMetadata,
  }) {
    final baseModel = _designFromJson(base.toJson());
    final rawBase = _rawDesigns[base] ?? baseModel;
    final desired = _applyMapEdit(
      rawBase,
      baseModel,
      _designFromJson(edited.toJson()),
    );
    return _enqueue(() async {
      final result = await transport.save(rawBase, desired);
      _requireActive();
      _accept(result.snapshot);
      if (result.conflict) throw const StudyDesignConflict();
      studyWithRawDesign(edited, desired);
      if (saveMetadata != null) await saveMetadata();
      return result.snapshot;
    });
  }

  Future<void> refresh() => _enqueue(() async {
    if (await _fetch() == null) throw const StudyDesignUnavailable();
  });

  Future<void> publish(
    Study reviewed,
    Future<void> Function(int revision) publish,
  ) => _enqueue(() async {
    final snapshot = await _fetch();
    if (snapshot == null) throw const StudyDesignUnavailable();
    if (!snapshot.matches(reviewed)) throw const StudyDesignConflict();
    try {
      await publish(snapshot.revision);
    } on StudyDesignConflict {
      await _fetch();
      rethrow;
    }
  });

  void _accept(StudyDesignSnapshot snapshot) {
    if (snapshot.revision < (_revision ?? -1)) return;
    _revision = snapshot.revision;
    onSnapshot(snapshot);
  }

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final next = _tail.then((_) {
      _requireActive();
      return operation();
    });
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  void _requireActive() {
    if (_disposed) throw const StudyDesignUnavailable();
  }

  void dispose() {
    _disposed = true;
    unawaited(_subscription?.cancel());
  }
}

// Keep stored values that the form serializer does not represent.
Object? _applyEdit(Object? raw, Object? base, Object? edited) {
  if (_equality.equals(base, edited)) return raw;
  if (raw is Map<String, dynamic> &&
      base is Map<String, dynamic> &&
      edited is Map<String, dynamic>) {
    return _applyMapEdit(raw, base, edited);
  }
  if (raw is List && base is List && edited is List) {
    final rawItems = _itemsById(raw);
    final baseItems = _itemsById(base);
    final editedItems = _itemsById(edited);
    if (rawItems != null && baseItems != null && editedItems != null) {
      return [
        for (final entry in editedItems.entries)
          if (rawItems.containsKey(entry.key) &&
              baseItems.containsKey(entry.key))
            _applyEdit(rawItems[entry.key], baseItems[entry.key], entry.value)
          else
            entry.value,
      ];
    }
  }
  return edited;
}

Map<String, dynamic> _applyMapEdit(
  Map<String, dynamic> raw,
  Map<String, dynamic> base,
  Map<String, dynamic> edited,
) => {
  ...raw,
  for (final key in edited.keys)
    if (!_equality.equals(base[key], edited[key]) || !base.containsKey(key))
      key: _applyEdit(raw[key], base[key], edited[key]),
}..removeWhere((key, _) => base.containsKey(key) && !edited.containsKey(key));

Map<String, Map<String, dynamic>>? _itemsById(List items) {
  final result = <String, Map<String, dynamic>>{};
  for (final item in items) {
    if (item is! Map<String, dynamic> || item['id'] is! String) return null;
    final id = item['id'] as String;
    if (result.containsKey(id)) return null;
    result[id] = item;
  }
  return result;
}
