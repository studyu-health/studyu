import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/email/email_status.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/repositories/designer_email_repository.dart';
import 'package:studyu_designer_v2/routing/router.dart';
import 'package:studyu_designer_v2/routing/router_intent.dart';

class const StudyInvitations({
  required final List<DesignerStudyInvitation> invitations,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            strings.designer_invitations,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 206),
          child: ListView(
            shrinkWrap: true,
            primary: false,
            children: [
              for (final invite in invitations)
                ListTile(
                  leading: const Icon(Icons.mail_outline),
                  title: Text(invite.title),
                  subtitle: Text(strings.designer_invitation_pending),
                  onTap: () async {
                    final study = await showDialog<String>(
                      context: context,
                      builder: (_) => StudyInvitationDialog(invitation: invite),
                    );
                    if (!context.mounted) return;
                    if (study != null) {
                      ref
                          .read(routerProvider)
                          .dispatch(RoutingIntents.study(study));
                    }
                  },
                ),
            ],
          ),
        ),
        const Divider(),
      ],
    );
  }
}

class const StudyInvitationDialog({
  required final DesignerStudyInvitation invitation,
  super.key,
}) extends ConsumerStatefulWidget {
  @override
  ConsumerState<StudyInvitationDialog> createState() =>
      _StudyInvitationDialogState();
}

class _StudyInvitationDialogState()
    extends ConsumerState<StudyInvitationDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _respond(bool accept) async {
    final account = ref.read(designerEmailAccountProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(designerEmailRepositoryProvider).request(
        accept ? 'invite_accept' : 'invite_decline',
        {'id': widget.invitation.id},
      );
      if (!mounted || ref.read(designerEmailAccountProvider) != account) return;
      if (account != null) {
        ref
            .read(designerInboxProvider(account).notifier)
            .remove(widget.invitation.id);
      }
      Navigator.pop(context, result['study_id'] as String?);
    } on Exception catch (error) {
      if (mounted) {
        setState(
          () => _error = emailErrorText(AppLocalizations.of(context)!, error),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(widget.invitation.title),
      content: InvitationPermissions(
        invitation: widget.invitation,
        busy: _busy,
        error: _error,
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(strings.dialog_close),
        ),
        TextButton(
          onPressed: _busy ? null : () => _respond(false),
          child: Text(strings.designer_invitation_decline),
        ),
        FilledButton(
          onPressed: _busy ? null : () => _respond(true),
          child: Text(strings.designer_invitation_accept),
        ),
      ],
    );
  }
}

class const InvitationPermissions({
  required final DesignerStudyInvitation invitation,
  final bool busy = false,
  final String? error,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          invitation.role == StudyMembershipRole.editor
              ? strings.study_access_editor
              : strings.study_access_view_and_test,
        ),
        if (invitation.manageInvites) Text(strings.study_access_manage_invites),
        if (invitation.monitorProgress)
          Text(strings.study_access_monitor_progress),
        if (busy) const LinearProgressIndicator(),
        if (error != null) Semantics(liveRegion: true, child: Text(error!)),
      ],
    );
  }
}
