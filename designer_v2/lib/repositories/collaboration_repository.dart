import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/supabase_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum CollaborationEventKind(final String databaseName) {
  accessGranted('access_granted'),
  accessChanged('access_changed'),
  accessRevoked('access_revoked'),
  inviteCreated('invite_created'),
  inviteRevoked('invite_revoked'),
  inviteRestored('invite_restored'),
  invitePreselectionChanged('invite_preselection_changed');

  static CollaborationEventKind fromDatabase(String name) =>
      values.firstWhere((kind) => kind.databaseName == name);
}

class const CollaborationEvent({
  required final int id,
  required final CollaborationEventKind kind,
  required final DateTime occurredAt,
  final String? accountId,
  final String? actorId,
  final Map<String, dynamic>? before,
  final Map<String, dynamic>? after,
}) {
  new fromJson(Map<String, dynamic> json)
    : this(
        id: json['id'] as int,
        kind: CollaborationEventKind.fromDatabase(json['kind'] as String),
        occurredAt: DateTime.parse(json['occurred_at'] as String),
        accountId: json['account_id'] as String?,
        actorId: json['actor_id'] as String?,
        before: json['before_values'] as Map<String, dynamic>?,
        after: json['after_values'] as Map<String, dynamic>?,
      );
}

class const CollaborationNotice({
  required final int id,
  required final CollaborationEventKind kind,
  required final DateTime occurredAt,
  required final bool isRead,
  final String? studyId,
  final String? studyTitle,
}) {
  new fromJson(Map<String, dynamic> json)
    : this(
        id: json['id'] as int,
        kind: CollaborationEventKind.fromDatabase(json['kind'] as String),
        occurredAt: DateTime.parse(json['occurred_at'] as String),
        isRead: json['is_read'] as bool,
        studyId: json['study_id'] as String?,
        studyTitle: json['study_title'] as String?,
      );
}

class const CollaborationInbox({
  required final int unreadCount,
  required final List<CollaborationNotice> notices,
}) {
  new fromJson(Map<String, dynamic> json)
    : this(
        unreadCount: json['unread_count'] as int,
        notices: (json['notices'] as List)
            .cast<Map<String, dynamic>>()
            .map(CollaborationNotice.fromJson)
            .toList(),
      );
}

class const CollaborationRepository(final SupabaseClient client) {
  Future<List<CollaborationEvent>> listActivity(
    String studyId, {
    int? beforeId,
    required int pageSize,
  }) async {
    final rows = await client.rpc<List<dynamic>>(
      'list_collaboration_activity',
      params: {
        'study_uuid': studyId,
        'before_id': beforeId,
        'page_size': pageSize,
      },
    );
    return rows
        .cast<Map<String, dynamic>>()
        .map(CollaborationEvent.fromJson)
        .toList();
  }

  Future<CollaborationInbox> getInbox() async {
    final json = await client.rpc<Map<String, dynamic>>(
      'get_collaboration_inbox',
    );
    return CollaborationInbox.fromJson(json);
  }

  Future<void> markRead({int? noticeId}) async {
    await client.rpc<void>(
      'read_collaboration_notices',
      params: {'notice_id': noticeId},
    );
  }
}

final collaborationRepositoryProvider = Provider.autoDispose(
  (ref) => CollaborationRepository(ref.watch(supabaseClientProvider)),
);

final collaborationAccountProvider = StreamProvider.autoDispose<String?>(
  (ref) => ref
      .watch(authRepositoryProvider)
      .watchAuthStateChanges()
      .map((user) => user?.id)
      .distinct(),
);

final collaborationInboxProvider = FutureProvider.autoDispose
    .family<CollaborationInbox?, String>((ref, accountId) {
      final currentAccount = ref.watch(collaborationAccountProvider).value;
      if (currentAccount != accountId) return null;
      return ref.watch(collaborationRepositoryProvider).getInbox();
    });
