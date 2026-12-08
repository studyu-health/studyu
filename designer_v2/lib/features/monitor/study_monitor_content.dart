import 'package:flutter/material.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/common_views/empty_body.dart';
import 'package:studyu_designer_v2/common_views/form_buttons.dart';
import 'package:studyu_designer_v2/common_views/sidesheet/sidesheet.dart';
import 'package:studyu_designer_v2/common_views/utils.dart';
import 'package:studyu_designer_v2/domain/study_monitoring.dart';
import 'package:studyu_designer_v2/features/monitor/participant/participant_details_view.dart';
import 'package:studyu_designer_v2/features/monitor/study_monitor_table.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

class const StudyMonitorContent({
  required final Study study,
  required final List<StudyMonitorItem> items,
  required final StudyMonitorCounts counts,
  final bool showInviteCodes = true,
  final Widget? pagination,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    if (counts.total == 0) {
      return EmptyBody(
        icon: Icons.person_off_rounded,
        title: tr.monitoring_no_participants_title,
        description: tr.monitoring_no_participants_description,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _monitorSectionHeader(context, counts),
        const SizedBox(height: 32),
        SelectableText(
          tr.monitoring_participants_title,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        StudyMonitorTable(
          studyMonitorItems: items,
          showInviteCodes: showInviteCodes,
          sortable: pagination == null,
          onSelectItem: (item) => _onSelectParticipant(context, item, study),
        ),
        ?pagination,
      ],
    );
  }

  Widget _monitorSectionHeader(
    BuildContext context,
    StudyMonitorCounts counts,
  ) {
    final theme = Theme.of(context);
    final total = counts.total;
    final activePercentage = counts.active / total;
    final inactivePercentage = counts.inactive / total;
    final dropoutPercentage = counts.dropout / total;
    final completedPercentage = counts.completed / total;

    final Color activeColor = theme.primaryColor;
    const Color inactiveColor = Color(0xFFD55E00);
    const Color dropoutColor = Color(0xFF0072B2);
    const Color completedColor = Color(0xFF009E73);

    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: SizedBox(
        width: 450,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('${tr.monitoring_total}: $total', textAlign: TextAlign.end),
            const SizedBox(height: 10),
            Row(
              children: [
                _buildStat(
                  percentage: activePercentage,
                  color: activeColor,
                  tooltip: '${tr.monitoring_active}: ${counts.active}',
                ),
                _buildStat(
                  percentage: inactivePercentage,
                  color: inactiveColor,
                  tooltip: '${tr.monitoring_inactive}: ${counts.inactive}',
                ),
                _buildStat(
                  percentage: dropoutPercentage,
                  color: dropoutColor,
                  tooltip: '${tr.monitoring_dropout}: ${counts.dropout}',
                ),
                _buildStat(
                  percentage: completedPercentage,
                  color: completedColor,
                  tooltip: '${tr.monitoring_completed}: ${counts.completed}',
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              children: [
                _buildLegend(
                  color: activeColor,
                  text: '${tr.monitoring_active}: ${counts.active}',
                  tooltip: tr.monitoring_active_tooltip,
                ),
                _buildLegend(
                  color: inactiveColor,
                  text: '${tr.monitoring_inactive}: ${counts.inactive}',
                  tooltip: tr.monitoring_inactive_tooltip,
                ),
                _buildLegend(
                  color: dropoutColor,
                  text: '${tr.monitoring_dropout}: ${counts.dropout}',
                  tooltip: tr.monitoring_dropout_tooltip,
                ),
                _buildLegend(
                  color: completedColor,
                  text: '${tr.monitoring_completed}: ${counts.completed}',
                  tooltip: tr.monitoring_completed_tooltip,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStat({
    required double percentage,
    required Color color,
    required String tooltip,
  }) {
    if (percentage == 0) return const SizedBox.shrink();
    return Expanded(
      flex: (percentage * 1000).ceil(),
      child: Tooltip(
        message: tooltip,
        child: Container(height: 20, color: color),
      ),
    );
  }

  Widget _buildLegend({
    required Color color,
    required String text,
    required String tooltip,
  }) {
    return Tooltip(
      message: tooltip,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 15, height: 15, color: color),
          const SizedBox(width: 5),
          Flexible(child: Text(text)),
        ],
      ),
    );
  }

  void _onSelectParticipant(
    BuildContext context,
    StudyMonitorItem item,
    Study study,
  ) {
    showModalSideSheet(
      context: context,
      title: tr.participant_details_title,
      width: 550,
      body: ParticipantDetailsView(
        monitorItem: item,
        study: study,
        showInviteCodes: showInviteCodes,
      ),
      actionButtons: [
        retainSizeInAppBar(
          DismissButton(
            text: tr.dialog_close,
            onPressed: () => Navigator.maybePop(context),
          ),
        ),
      ],
    );
  }
}
