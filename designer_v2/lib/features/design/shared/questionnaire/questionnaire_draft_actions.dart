import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_designer_v2/common_views/confirmation_dialog.dart';
import 'package:studyu_designer_v2/common_views/sync_indicator.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/features/design/study_form_controller.dart';
import 'package:studyu_designer_v2/features/study/realtime_study_design.dart';
import 'package:studyu_designer_v2/features/study/study_controller.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

class const QuestionnaireDraftActions({
  required final StudyID studyId,
  required final Object source,
  final bool closeAfterDiscard = false,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = studyControllerProvider(studyId);
    final state = ref.watch(provider);
    final failure = ref.read(provider.notifier).draftDesignFailureFor(source);
    if (failure != null && !state.syncState.isLoading) {
      final form = ref.read(studyFormViewModelProvider(studyId));
      final conflict = failure is StudyDesignConflict;
      return Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(conflict ? tr.study_design_conflict : tr.sync_failed),
          ),
          if (!conflict)
            TextButton(
              onPressed: () => form.retryFailedDesignEdits(source: source),
              child: Text(tr.action_button_retry),
            ),
          TextButton(
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (context) => StandardConfirmationDialog(
                  title: tr.dialog_unsaved_changes_title,
                  message: tr.study_design_discard_failed_edits,
                  actions: [
                    ConfirmationDialogAction(
                      label: tr.dialog_cancel,
                      onPressed: () => Navigator.pop(context, false),
                    ),
                    ConfirmationDialogAction(
                      label: tr.dialog_action_unsaved_changes_discard,
                      isDestructive: true,
                      onPressed: () => Navigator.pop(context, true),
                    ),
                  ],
                ),
              );
              if (confirmed == true && context.mounted) {
                form.discardFailedDesignEdits(source: source);
                if (closeAfterDiscard &&
                    (ModalRoute.of(context)?.isCurrent ?? false)) {
                  Navigator.maybePop(context);
                }
              }
            },
            child: Text(tr.dialog_action_unsaved_changes_discard),
          ),
        ],
      );
    }

    return SizedBox(
      height: 36,
      child: Center(
        widthFactor: 1,
        child: SyncIndicator(
          state: state.syncState,
          isDirty: state.isDirty,
          lastSynced: state.lastSynced,
        ),
      ),
    );
  }
}
