import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_core/env.dart' as env;
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/supabase_client.dart';
import 'package:studyu_designer_v2/services/clipboard.dart';

class const DelegatedRecruitView({required final Study study, super.key})
    extends ConsumerStatefulWidget {
  @override
  ConsumerState<DelegatedRecruitView> createState() =>
      _DelegatedRecruitViewState();
}

class _DelegatedRecruitViewState() extends ConsumerState<DelegatedRecruitView> {
  static const _pageSize = 25;
  var _offset = 0;
  var _saving = false;
  late Future<List<Map<String, dynamic>>> _rows;

  @override
  void initState() {
    super.initState();
    _rows = _load();
  }

  Future<List<Map<String, dynamic>>> _load() => ref
      .read(supabaseClientProvider)
      .rpc<List<Map<String, dynamic>>>(
        'list_delegated_study_invites',
        params: {
          'study_uuid': widget.study.id,
          'page_offset': _offset,
          'page_size': _pageSize + 1,
        },
      );

  void _page(int offset) {
    setState(() {
      _offset = offset;
      _rows = _load();
    });
  }

  Future<void> _mutate({String? code}) async {
    setState(() => _saving = true);
    final client = ref.read(supabaseClientProvider);
    try {
      if (code == null) {
        await client.rpc<String>(
          'create_delegated_study_invite',
          params: {'study_uuid': widget.study.id},
        );
      } else {
        await client.rpc<bool>(
          'revoke_delegated_study_invite',
          params: {'study_uuid': widget.study.id, 'invite_code': code},
        );
      }
      if (mounted) _page(code == null ? 0 : _offset);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tr.sync_failed)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _share(String code) async {
    final link = env.generateAppDeepLink('invite/$code');
    await ref.read(clipboardServiceProvider).copy(link);
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(tr.notification_invite_link_copied)));
  }

  Future<void> _revoke(String code) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr.delegated_invite_revoke),
        content: Text(code),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr.dialog_cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr.delegated_invite_revoke),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) await _mutate(code: code);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              tr.code_list_section_title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            if (widget.study.participation == Participation.invite &&
                !widget.study.isClosed)
              FilledButton.icon(
                key: const ValueKey('delegated_invite_create'),
                onPressed: _saving ? null : () => _mutate(),
                icon: const Icon(Icons.add),
                label: Text(tr.delegated_invite_create),
              ),
          ],
        ),
        const SizedBox(height: 16),
        FutureBuilder(
          future: _rows,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) {
              return TextButton.icon(
                onPressed: () => _page(_offset),
                icon: const Icon(Icons.refresh),
                label: Text(tr.code_list_retry),
              );
            }
            final rows = snapshot.data!;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (rows.isEmpty) Text(tr.code_list_empty_title),
                for (final row in rows.take(_pageSize))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: SelectableText(row['code'] as String),
                    subtitle: Text(
                      row['redeemed'] == true
                          ? tr.delegated_invite_redeemed
                          : tr.delegated_invite_unused,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: tr.delegated_invite_share,
                          onPressed: () => _share(row['code'] as String),
                          icon: const Icon(Icons.copy),
                        ),
                        IconButton(
                          tooltip: tr.delegated_invite_revoke,
                          onPressed: _saving
                              ? null
                              : () => _revoke(row['code'] as String),
                          icon: const Icon(Icons.link_off),
                        ),
                      ],
                    ),
                  ),
                if (_offset > 0 || rows.length > _pageSize)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        onPressed: _offset == 0
                            ? null
                            : () => _page(_offset - _pageSize),
                        icon: const Icon(Icons.chevron_left),
                        tooltip: MaterialLocalizations.of(context)
                            .previousPageTooltip,
                      ),
                      IconButton(
                        onPressed: rows.length <= _pageSize
                            ? null
                            : () => _page(_offset + _pageSize),
                        icon: const Icon(Icons.chevron_right),
                        tooltip: MaterialLocalizations.of(context)
                            .nextPageTooltip,
                      ),
                    ],
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
