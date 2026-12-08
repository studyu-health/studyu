import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/constants.dart';
import 'package:studyu_designer_v2/domain/study_monitoring.dart';
import 'package:studyu_designer_v2/features/monitor/study_monitor_content.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/supabase_client.dart';

class const DelegatedMonitorView({required final Study study, super.key})
    extends ConsumerStatefulWidget {
  @override
  ConsumerState<DelegatedMonitorView> createState() =>
      _DelegatedMonitorViewState();
}

typedef _MonitorPage = ({
  StudyMonitorCounts counts,
  List<StudyMonitorEnrollment> enrollments,
});

class _DelegatedMonitorViewState() extends ConsumerState<DelegatedMonitorView> {
  static const _pageSize = 25;
  var _offset = 0;
  late Future<_MonitorPage> _page;

  @override
  void initState() {
    super.initState();
    _page = _load();
  }

  @override
  void didUpdateWidget(DelegatedMonitorView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.study.id != widget.study.id ||
        oldWidget.study.schedule.length != widget.study.schedule.length) {
      _offset = 0;
      _page = _load();
    }
  }

  Future<_MonitorPage> _load() async {
    final client = ref.read(supabaseClientProvider);
    final study = widget.study;
    final (counts, rows) = await (
      client.rpc<Map<String, dynamic>>(
        'count_delegated_study_monitor_status',
        params: {
          'study_uuid': study.id,
          'study_duration_days': study.schedule.length,
          'inactive_days': Config.participantInactiveDuration,
          'dropout_days': Config.participantDropoutDuration,
        },
      ),
      client.rpc<List<dynamic>>(
        'list_delegated_study_progress',
        params: {
          'study_uuid': study.id,
          'page_offset': _offset,
          'page_size': _pageSize + 1,
        },
      ),
    ).wait;
    return (
      counts: StudyMonitorCounts.fromJson(counts),
      enrollments: rows
          .cast<Map<String, dynamic>>()
          .map(StudyMonitorEnrollment.fromDelegatedJson)
          .toList(),
    );
  }

  void _goToPage(int offset) {
    setState(() {
      _offset = offset;
      _page = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _page,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        if (snapshot.hasError) {
          return IconButton(
            onPressed: () => _goToPage(_offset),
            icon: const Icon(Icons.refresh),
            tooltip: tr.sync_failed,
          );
        }
        final page = snapshot.data!;
        final hasNextPage = page.enrollments.length > _pageSize;
        return StudyMonitorContent(
          study: widget.study,
          items: widget.study.monitorDataFor(
            page.enrollments.take(_pageSize).toList(),
          ),
          counts: page.counts,
          showInviteCodes: false,
          pagination: _offset == 0 && !hasNextPage
              ? null
              : Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      onPressed: _offset == 0
                          ? null
                          : () => _goToPage(_offset - _pageSize),
                      icon: const Icon(Icons.chevron_left),
                      tooltip: MaterialLocalizations.of(context)
                          .previousPageTooltip,
                    ),
                    IconButton(
                      onPressed: hasNextPage
                          ? () => _goToPage(_offset + _pageSize)
                          : null,
                      icon: const Icon(Icons.chevron_right),
                      tooltip: MaterialLocalizations.of(context)
                          .nextPageTooltip,
                    ),
                  ],
                ),
        );
      },
    );
  }
}
