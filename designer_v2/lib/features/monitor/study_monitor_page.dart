import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/common_views/async_value_widget.dart';
import 'package:studyu_designer_v2/domain/study_monitoring.dart';
import 'package:studyu_designer_v2/features/monitor/delegated_monitor_view.dart';
import 'package:studyu_designer_v2/features/monitor/study_monitor_content.dart';
import 'package:studyu_designer_v2/features/study/study_controller.dart';
import 'package:studyu_designer_v2/features/study/study_page_view.dart';

class const StudyMonitorScreen(super.studyId, {super.key})
    extends StudyPageWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(studyControllerProvider(studyId));
    return AsyncValueWidget<Study>(
      value: state.study,
      data: (study) {
        if (!state.isMonitorTabEnabled) return const SizedBox.shrink();
        final isOwner = study.isOwner(state.currentUser);
        if (!isOwner && study.membership?.monitorProgress == true) {
          return DelegatedMonitorView(key: ValueKey(study.id), study: study);
        }
        final items = study.monitorData;
        return StudyMonitorContent(
          study: study,
          items: items,
          counts: StudyMonitorCounts.fromItems(items),
          showInviteCodes: isOwner,
        );
      },
    );
  }
}
