import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/supabase_client.dart';

class const DelegatedMonitorView({required final String studyId, super.key})
    extends ConsumerStatefulWidget {
  @override
  ConsumerState<DelegatedMonitorView> createState() =>
      _DelegatedMonitorViewState();
}

class _DelegatedMonitorViewState() extends ConsumerState<DelegatedMonitorView> {
  static const _pageSize = 25;
  var _offset = 0;
  late Future<List<Map<String, dynamic>>> _rows;

  @override
  void initState() {
    super.initState();
    _rows = _load();
  }

  Future<List<Map<String, dynamic>>> _load() => ref
      .read(supabaseClientProvider)
      .rpc<List<Map<String, dynamic>>>(
        'list_delegated_study_progress',
        params: {
          'study_uuid': widget.studyId,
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

  String _date(BuildContext context, Object? value) {
    if (value is! String) return '—';
    return MaterialLocalizations.of(context)
        .formatCompactDate(DateTime.parse(value));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr.monitoring_participants_title,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 16),
        FutureBuilder(
          future: _rows,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) {
              return IconButton(
                onPressed: () => _page(_offset),
                icon: const Icon(Icons.refresh),
                tooltip: tr.sync_failed,
              );
            }
            final rows = snapshot.data!;
            if (rows.isEmpty && _offset == 0) {
              return Text(tr.monitoring_no_participants_title);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: [
                      DataColumn(label: Text(tr.delegated_progress_label)),
                      DataColumn(
                        label: Text(tr.monitoring_table_column_enrolled),
                      ),
                      DataColumn(
                        label: Text(tr.monitoring_table_column_last_activity),
                      ),
                      DataColumn(
                        label: Text(tr.delegated_progress_completed),
                        numeric: true,
                      ),
                    ],
                    rows: [
                      for (final item in rows.take(_pageSize))
                        DataRow(
                          cells: [
                            DataCell(
                              SelectableText(
                                item['participant_label'] as String,
                              ),
                            ),
                            DataCell(
                              Text(_date(context, item['enrollment_date'])),
                            ),
                            DataCell(
                              Text(
                                _date(context, item['latest_activity_date']),
                              ),
                            ),
                            DataCell(Text(item['completed_tasks'].toString())),
                          ],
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
