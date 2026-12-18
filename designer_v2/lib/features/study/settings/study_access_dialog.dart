import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/common_views/dialog.dart';
import 'package:studyu_designer_v2/features/email/email_status.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/designer_email_repository.dart';
import 'package:studyu_designer_v2/repositories/supabase_client.dart';

class const StudyAccessDialog({required final String studyId, super.key})
    extends ConsumerStatefulWidget {
  @override
  ConsumerState<StudyAccessDialog> createState() => _StudyAccessDialogState();
}

class _StudyAccessDialogState() extends ConsumerState<StudyAccessDialog> {
  final _form = GlobalKey<FormState>();
  final _account = TextEditingController();
  String? _selectedAccount;
  var _role = StudyMembershipRole.viewer;
  var _manageInvites = false;
  var _monitorProgress = false;
  var _busy = false;
  late Future<List<Map<String, dynamic>>> _members;

  late Future<List<Map<String, dynamic>>> _invitations;

  @override
  void initState() {
    super.initState();
    _members = _load();
    _invitations = _loadInvitations();
  }

  @override
  void dispose() {
    _account.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _load() => ref
      .read(supabaseClientProvider)
      .from('study_membership')
      .select('account_id,role,manage_invites,monitor_progress')
      .eq('study_id', widget.studyId)
      .order('account_id');

  String _roleLabel(StudyMembershipRole role) => switch (role) {
    StudyMembershipRole.viewer => tr.study_access_view_and_test,
    StudyMembershipRole.editor => tr.study_access_editor,
  };

  void _edit([Map<String, dynamic>? member]) {
    _selectedAccount = member?['account_id'] as String?;
    _account.text = _selectedAccount ?? '';
    _role = member == null
        ? StudyMembershipRole.viewer
        : StudyMembershipRole.values.byName(member['role'] as String);
    _manageInvites = member?['manage_invites'] == true;
    _monitorProgress = member?['monitor_progress'] == true;
  }

  Future<void> _mutate({bool revoke = false}) async {
    if (!revoke && !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final client = ref.read(supabaseClientProvider);
    final table = client.from('study_membership');
    try {
      if (revoke) {
        await table
            .delete()
            .eq('study_id', widget.studyId)
            .eq('account_id', _selectedAccount!)
            .select('account_id')
            .single();
      } else {
        final values = {
          'role': _role.name,
          'manage_invites': _manageInvites,
          'monitor_progress': _monitorProgress,
        };
        if (_selectedAccount == null) {
          await ref.read(designerEmailRepositoryProvider).request(
            'invite_send',
            {
              'study_id': widget.studyId,
              'email': _account.text.trim(),
              ...values,
            },
          );
          if (mounted) {
            showEmailStatus(context, tr.designer_invitation_requested);
          }
        } else {
          await table
              .update(values)
              .eq('study_id', widget.studyId)
              .eq('account_id', _selectedAccount!)
              .select('account_id')
              .single();
        }
      }
      if (!mounted) return;
      setState(() {
        _edit();
        _members = _load();
        _invitations = _loadInvitations();
      });
    } on Exception catch (error) {
      if (!mounted) return;
      showEmailStatus(
        context,
        error is DesignerEmailException
            ? emailErrorText(AppLocalizations.of(context)!, error)
            : tr.study_access_save_failed,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<List<Map<String, dynamic>>> _loadInvitations() => ref
      .read(designerEmailRepositoryProvider)
      .ownerInvitations(widget.studyId);

  Future<void> _updateInvitation(String id, {required bool resend}) async {
    setState(() => _busy = true);
    try {
      await ref.read(designerEmailRepositoryProvider).request(
        resend ? 'invite_resend' : 'invite_cancel',
        {'study_id': widget.studyId, 'id': id},
      );
    } on Exception catch (error) {
      if (mounted) {
        showEmailStatus(
          context,
          emailErrorText(AppLocalizations.of(context)!, error),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _invitations = _loadInvitations();
        });
      }
    }
  }

  Widget _pendingInvitations() => FutureBuilder(
    future: _invitations,
    builder: (context, snapshot) {
      if (snapshot.hasError) return Text(tr.designer_invitations_load_failed);
      if (!snapshot.hasData) return const LinearProgressIndicator();
      if (snapshot.data!.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr.designer_invitations,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final invite in snapshot.data!)
            ListTile(
              leading: const Icon(Icons.mail_outline),
              title: Text(invite['email'] as String),
              subtitle: Text(
                invite['delivery_failed'] == true
                    ? tr.designer_invitation_delivery_failed
                    : invite['expired'] == true
                    ? tr.designer_invitation_expired
                    : tr.designer_invitation_pending,
              ),
              trailing: PopupMenuButton<bool>(
                enabled: !_busy,
                onSelected: (resend) =>
                    _updateInvitation(invite['id'] as String, resend: resend),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: true,
                    child: Text(tr.designer_email_resend),
                  ),
                  PopupMenuItem(
                    value: false,
                    child: Text(tr.designer_invitation_cancel),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    return StandardDialog(
      titleText: tr.study_manage_access,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FutureBuilder(
            future: _members,
            builder: (context, snapshot) {
              if (snapshot.hasError) return Text(tr.sync_failed);
              if (!snapshot.hasData) return const LinearProgressIndicator();
              return Column(
                children: [
                  for (final member in snapshot.data!)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(member['account_id'] as String),
                      subtitle: Text(
                        _roleLabel(
                          StudyMembershipRole.values.byName(
                            member['role'] as String,
                          ),
                        ),
                      ),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: _busy ? null : () => setState(() => _edit(member)),
                    ),
                ],
              );
            },
          ),
          _pendingInvitations(),
          const Divider(),
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _account,
                  enabled: _selectedAccount == null && !_busy,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: _selectedAccount == null
                        ? tr.designer_email_address
                        : tr.account_uuid,
                  ),
                  validator: (value) {
                    final account = value?.trim() ?? '';
                    return _selectedAccount != null ||
                            isInvitationEmail(account)
                        ? null
                        : tr.designer_email_invalid;
                  },
                ),
                DropdownButton<StudyMembershipRole>(
                  value: _role,
                  items: [
                    for (final role in StudyMembershipRole.values)
                      DropdownMenuItem(
                        value: role,
                        child: Text(_roleLabel(role)),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (role) => setState(() => _role = role!),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr.study_access_manage_invites),
                  value: _manageInvites,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _manageInvites = value!),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr.study_access_monitor_progress),
                  value: _monitorProgress,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _monitorProgress = value!),
                ),
                OverflowBar(
                  spacing: 8,
                  children: [
                    if (_selectedAccount != null) ...[
                      TextButton(
                        onPressed: _busy ? null : () => setState(() => _edit()),
                        child: Text(tr.dialog_cancel),
                      ),
                      TextButton(
                        onPressed: _busy ? null : () => _mutate(revoke: true),
                        child: Text(tr.study_access_revoke),
                      ),
                    ],
                    FilledButton(
                      onPressed: _busy ? null : _mutate,
                      child: Text(
                        _selectedAccount == null
                            ? tr.designer_invitation_send
                            : tr.dialog_save,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
