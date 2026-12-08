import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_designer_v2/common_views/dialog.dart';
import 'package:studyu_designer_v2/features/collaboration/collaboration_labels.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/collaboration_repository.dart';

class const NotificationsEntry({
  required final bool closeDrawer,
  required final double leftPadding,
  required final ValueChanged<String> openStudy,
  super.key,
}) extends ConsumerWidget {
  void _open(BuildContext context, WidgetRef ref, String accountId) {
    ref.invalidate(collaborationInboxProvider(accountId));
    final navigator = Navigator.of(context, rootNavigator: true);
    if (closeDrawer) Navigator.of(context).pop();
    showDialog(
      context: navigator.context,
      builder: (context) =>
          _NotificationsPanel(accountId: accountId, openStudy: openStudy),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(collaborationAccountProvider).value;
    if (account == null) return const SizedBox.shrink();

    final unread =
        ref.watch(collaborationInboxProvider(account)).value?.unreadCount ?? 0;
    final theme = Theme.of(context);
    return ListTile(
      leading: Badge.count(
        count: unread,
        isLabelVisible: unread > 0,
        child: Icon(
          Icons.notifications_outlined,
          size: (theme.iconTheme.size ?? 24) * 1.2,
          color: (theme.iconTheme.color ?? theme.colorScheme.onSurface)
              .withValues(alpha: 0.75),
        ),
      ),
      title: Text(tr.collaboration_notifications),
      contentPadding: EdgeInsets.only(left: leftPadding),
      onTap: () => _open(context, ref, account),
    );
  }
}

class const _NotificationsPanel({
  required final String accountId,
  required final ValueChanged<String> openStudy,
}) extends ConsumerStatefulWidget {
  @override
  ConsumerState<_NotificationsPanel> createState() =>
      _NotificationsPanelState();
}

class _NotificationsPanelState() extends ConsumerState<_NotificationsPanel> {
  bool _saving = false;

  Future<void> _markRead([CollaborationNotice? notice]) async {
    final auth = ref.read(authRepositoryProvider);
    if (auth.currentUser?.id != widget.accountId) return;
    setState(() => _saving = true);
    try {
      if (notice?.isRead != true) {
        await ref
            .read(collaborationRepositoryProvider)
            .markRead(noticeId: notice?.id);
      }
      if (!mounted || auth.currentUser?.id != widget.accountId) return;
      final provider = collaborationInboxProvider(widget.accountId);
      if (notice?.studyId != null) {
        // Check the link again after a possible revocation while the panel was open.
        final inbox = await ref.refresh(provider.future);
        if (!mounted || auth.currentUser?.id != widget.accountId) return;
        final studyId = inbox?.notices
            .where((recent) => recent.id == notice!.id)
            .firstOrNull
            ?.studyId;
        if (studyId != null) {
          Navigator.of(context).pop();
          widget.openStudy(studyId);
        }
      } else {
        ref.invalidate(provider);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(tr.sync_failed)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(collaborationAccountProvider).value;
    if (account != widget.accountId) return const SizedBox.shrink();
    final provider = collaborationInboxProvider(widget.accountId);
    final inbox = ref.watch(provider);
    return StandardDialog(
      titleText: tr.collaboration_notifications,
      body: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: !_saving && (inbox.value?.unreadCount ?? 0) > 0
                    ? () => _markRead()
                    : null,
                child: Text(tr.collaboration_mark_all_read),
              ),
            ),
            inbox.when(
              skipLoadingOnRefresh: false,
              loading: () => const LinearProgressIndicator(),
              error: (_, _) => TextButton(
                onPressed: () => ref.invalidate(provider),
                child: Text(tr.action_button_retry),
              ),
              data: (data) => data == null || data.notices.isEmpty
                  ? Text(tr.collaboration_no_notifications)
                  : Column(
                      children: [
                        for (final notice in data.notices) _noticeTile(notice),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actionButtons: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }

  Widget _noticeTile(CollaborationNotice notice) {
    final title = notice.studyId == null
        ? null
        : notice.studyTitle ?? tr.form_field_study_title_default;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        notice.kind.label,
        style: notice.isRead
            ? null
            : const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Text(
        [?title, collaborationDate(context, notice.occurredAt)].join('\n'),
      ),
      trailing: notice.studyId == null ? null : const Icon(Icons.arrow_forward),
      onTap: _saving || (notice.isRead && notice.studyId == null)
          ? null
          : () => _markRead(notice),
    );
  }
}
