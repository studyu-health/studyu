import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/supabase_client.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final designerEmailRepositoryProvider = Provider<DesignerEmailRepository>(
  (ref) => DesignerEmailRepository(ref.watch(supabaseClientProvider)),
);

final designerEmailUserProvider = StreamProvider.autoDispose<User?>(
  (ref) => ref.watch(authRepositoryProvider).watchAuthStateChanges(),
);

bool isDesignerEmailAddress(String? email) =>
    email != null && !email.toLowerCase().endsWith('@$fakeStudyUEmailDomain');

bool isInvitationEmail(String email) =>
    email.length <= 254 && RegExp(r'^[^\s@]+@[^\s@]+$').hasMatch(email);

final designerEmailFirstSendProvider = FutureProvider.autoDispose<void>((
  ref,
) async {
  final account = ref.watch(
    designerEmailUserProvider.select(
      (user) => (user.value?.id, user.value?.email),
    ),
  );
  if (!isDesignerEmailAddress(account.$2)) return;
  try {
    await ref
        .watch(designerEmailRepositoryProvider)
        .request('verification_first');
  } on Exception {
    // The verification banner remains available when delivery fails.
  }
});

typedef DesignerEmailAccount = ({String id, String email});

final designerEmailAccountProvider =
    Provider.autoDispose<DesignerEmailAccount?>((ref) {
      final user = ref.watch(designerEmailUserProvider).value;
      final email = user?.email;
      if (user == null || !isDesignerEmailAddress(email)) return null;
      return (id: user.id, email: email!);
    });

final designerInboxProvider = AsyncNotifierProvider.autoDispose
    .family<DesignerInboxController, DesignerInbox, DesignerEmailAccount>(
      (account) => DesignerInboxController(),
      retry: (count, error) => null,
    );

class DesignerInboxController() extends AsyncNotifier<DesignerInbox> {
  @override
  Future<DesignerInbox> build() async {
    final timer = Timer(const Duration(minutes: 1), ref.invalidateSelf);
    ref.onDispose(timer.cancel);
    final data = await ref
        .watch(designerEmailRepositoryProvider)
        .request('inbox');
    return DesignerInbox.fromJson(data);
  }

  void remove(String invitationId) {
    state = state.whenData(
      (inbox) => DesignerInbox(
        inbox.eligible,
        inbox.verified,
        inbox.invitations
            .where((invitation) => invitation.id != invitationId)
            .toList(),
      ),
    );
    ref.invalidateSelf();
  }
}

final currentDesignerInboxProvider =
    Provider.autoDispose<AsyncValue<DesignerInbox>?>((ref) {
      final account = ref.watch(designerEmailAccountProvider);
      return account == null ? null : ref.watch(designerInboxProvider(account));
    });

class DesignerInbox(
  final bool eligible,
  final bool verified,
  final List<DesignerStudyInvitation> invitations,
) {
  factory fromJson(Map<String, dynamic> data) => DesignerInbox(
    data['eligible'] == true,
    data['verified'] == true,
    (data['invitations'] as List)
        .cast<Map<String, dynamic>>()
        .map(DesignerStudyInvitation.fromJson)
        .toList(),
  );
}

class DesignerStudyInvitation.fromJson(Map<String, dynamic> data) {
  final String id = data['id'] as String;
  final String title = data['title'] as String;
  final StudyMembershipRole role = StudyMembershipRole.values.byName(
    data['role'] as String,
  );
  final bool manageInvites = data['manage_invites'] == true;
  final bool monitorProgress = data['monitor_progress'] == true;
}

class const DesignerEmailException(final String? code) implements Exception;

class const DesignerEmailRepository(final SupabaseClient _client) {
  Future<dynamic> _invoke(String action, Map<String, Object> args) async {
    try {
      final response = await _client.functions.invoke(
        'designer-email',
        body: {'action': action, ...args},
      );
      return response.data;
    } on FunctionException catch (error) {
      final details = error.details;
      throw DesignerEmailException(
        details is Map ? details['error'] as String? : null,
      );
    }
  }

  Future<Map<String, dynamic>> request(
    String action, [
    Map<String, Object> args = const {},
  ]) async => (await _invoke(action, args)) as Map<String, dynamic>;

  Future<List<Map<String, dynamic>>> ownerInvitations(String studyId) async =>
      (await _invoke('owner_list', {'study_id': studyId}) as List)
          .cast<Map<String, dynamic>>();

  Future<void> refreshEmail() async {
    await _client.auth.refreshSession();
  }
}
