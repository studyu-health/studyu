import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/common_views/dialog.dart';
import 'package:studyu_designer_v2/features/collaboration/study_activity_view.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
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
  var _showActivity = false;
  late Future<List<Map<String, dynamic>>> _members;

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  static final _email = RegExp(r'^[^\s@]+@[^\s@]+$');

  @override
  void initState() {
    super.initState();
    _members = _load();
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
          final account = _account.text.trim();
          if (_uuid.hasMatch(account)) {
            await table.insert({
              'study_id': widget.studyId,
              'account_id': account,
              ...values,
            });
          } else {
            final granted = await client.rpc<bool>(
              'grant_study_access_by_email',
              params: {
                'study_uuid': widget.studyId,
                'recipient_email': account,
                'member_role': _role.name,
                'can_manage_invites': _manageInvites,
                'can_monitor_progress': _monitorProgress,
              },
            );
            if (!granted) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(tr.study_access_email_not_found)),
                );
              }
              return;
            }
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
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tr.study_access_save_failed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StandardDialog(
      titleText: tr.study_manage_access,
      body: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DefaultTabController(
              length: 2,
              child: TabBar(
                onTap: (index) => setState(() => _showActivity = index == 1),
                tabs: [
                  Tab(text: tr.collaboration_access_tab),
                  Tab(text: tr.collaboration_activity),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_showActivity)
              StudyActivityView(
                key: ObjectKey(_members),
                studyId: widget.studyId,
              )
            else
              _buildAccessControls(),
          ],
        ),
      ),
    );
  }

  Widget _buildAccessControls() => Column(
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
                    ? tr.study_access_email_or_uuid
                    : tr.account_uuid,
              ),
              validator: (value) {
                final account = value?.trim() ?? '';
                return _uuid.hasMatch(account) || _email.hasMatch(account)
                    ? null
                    : tr.study_access_invalid_account;
              },
            ),
            DropdownButton<StudyMembershipRole>(
              value: _role,
              items: [
                for (final role in StudyMembershipRole.values)
                  DropdownMenuItem(value: role, child: Text(_roleLabel(role))),
              ],
              onChanged: _busy ? null : (role) => setState(() => _role = role!),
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
                        ? tr.study_access_grant
                        : tr.dialog_save,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ],
  );
}
