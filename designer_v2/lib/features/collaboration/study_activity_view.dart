import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_designer_v2/features/collaboration/collaboration_labels.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/collaboration_repository.dart';

class const StudyActivityView({required final String studyId, super.key})
    extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(collaborationAccountProvider).value;
    if (account == null) return const SizedBox.shrink();
    return Material(
      type: MaterialType.transparency,
      child: _ActivityPage(key: ValueKey((account, studyId)), studyId: studyId),
    );
  }
}

class const _ActivityPage({required final String studyId, super.key})
    extends ConsumerStatefulWidget {
  @override
  ConsumerState<_ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState() extends ConsumerState<_ActivityPage> {
  static const _pageSize = 10;
  final _cursors = <int?>[null];
  late Future<List<CollaborationEvent>> _page;

  @override
  void initState() {
    super.initState();
    _page = _load();
  }

  Future<List<CollaborationEvent>> _load() => ref
      .read(collaborationRepositoryProvider)
      .listActivity(
        widget.studyId,
        beforeId: _cursors.last,
        pageSize: _pageSize + 1,
      );

  @override
  Widget build(BuildContext context) {
    final labels = MaterialLocalizations.of(context);
    return FutureBuilder(
      future: _page,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        if (snapshot.hasError) {
          return TextButton(
            onPressed: () => setState(() => _page = _load()),
            child: Text(tr.action_button_retry),
          );
        }
        final events = snapshot.data!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (events.isEmpty) Text(tr.collaboration_no_activity),
            for (final event in events.take(_pageSize)) _ActivityEvent(event),
            if (_cursors.length > 1 || events.length > _pageSize)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: labels.previousPageTooltip,
                    onPressed: _cursors.length == 1
                        ? null
                        : () => setState(() {
                            _cursors.removeLast();
                            _page = _load();
                          }),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton(
                    tooltip: labels.nextPageTooltip,
                    onPressed: events.length <= _pageSize
                        ? null
                        : () => setState(() {
                            _cursors.add(events[_pageSize - 1].id);
                            _page = _load();
                          }),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class const _ActivityEvent(final CollaborationEvent event)
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final before = event.before;
    final after = event.after;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      title: Text(event.kind.label),
      subtitle: Text(collaborationDate(context, event.occurredAt)),
      children: [
        if (event.actorId case final actor?) ...[
          Text(tr.collaboration_actor),
          SelectableText(actor),
        ],
        if (event.accountId case final account?) ...[
          Text(tr.account_uuid),
          SelectableText(account),
        ],
        if (before != null) _ActivityValues(tr.collaboration_before, before),
        if (after != null) _ActivityValues(tr.collaboration_after, after),
      ],
    );
  }
}

class const _ActivityValues(
  final String label,
  final Map<String, dynamic> values,
) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    final hasMembership = values.containsKey('role');
    final preselection = values['preselected_intervention_ids'] as List?;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: style),
          if (hasMembership) ...[
            Text(
              values['role'] == 'editor'
                  ? tr.study_access_editor
                  : tr.study_access_view_and_test,
            ),
            _permission(
              tr.study_access_manage_invites,
              values['manage_invites'],
            ),
            _permission(
              tr.study_access_monitor_progress,
              values['monitor_progress'],
            ),
          ] else ...[
            Text(
              values['revoked'] == true
                  ? tr.collaboration_invite_revoked
                  : tr.collaboration_invite_active,
            ),
            Text(tr.collaboration_preselected_interventions),
            if (preselection == null)
              Text(tr.collaboration_no_preselection)
            else
              for (final id in preselection) SelectableText(id as String),
          ],
        ],
      ),
    );
  }

  Widget _permission(String label, Object? enabled) => Row(
    children: [
      Icon(
        enabled == true ? Icons.check : Icons.close,
        size: 16,
        semanticLabel: enabled == true
            ? tr.form_array_response_options_bool_yes
            : tr.form_array_response_options_bool_no,
      ),
      const SizedBox(width: 8),
      Flexible(child: Text(label)),
    ],
  );
}
