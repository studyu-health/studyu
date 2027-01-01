import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_designer_v2/common_views/dialog.dart';
import 'package:studyu_designer_v2/common_views/form_buttons.dart';
import 'package:studyu_designer_v2/common_views/form_control_label.dart';
import 'package:studyu_designer_v2/common_views/primary_button.dart';
import 'package:studyu_designer_v2/domain/participation.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/features/design/study_form_providers.dart';
import 'package:studyu_designer_v2/features/forms/form_validation.dart';
import 'package:studyu_designer_v2/features/study/study_controller.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/theme.dart';

class const PublishConfirmationDialog(final String studyId, {super.key})
    extends ConsumerStatefulWidget {
  @override
  ConsumerState<PublishConfirmationDialog> createState() =>
      _PublishConfirmationDialogState();
}

class _PublishConfirmationDialogState()
    extends ConsumerState<PublishConfirmationDialog> {
  // Keep the choice in the dialog, so that saves in the background cannot
  // replace it while the dialog is open.
  late final FormControl<bool> _toRegistryControl = FormControl(
    value: ref
        .read(studyControllerProvider(widget.studyId))
        .studyValueRequired
        .publishedToRegistry,
  );
  late final FormGroup _form = FormGroup({'toRegistry': _toRegistryControl});

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final studyId = widget.studyId;
    final controller = ref.watch(studyControllerProvider(studyId).notifier);
    final state = ref.watch(studyControllerProvider(studyId));
    // An autosave can store invalid values while the dialog is open
    final validator = ref.watch(studyPublishValidatorProvider(studyId));

    final theme = Theme.of(context);

    return ReactiveForm(
      formGroup: _form,
      child: StandardDialog(
        titleText: tr.study_launch_title,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RichText(
                        text: TextSpan(
                          text: tr.study_launch_participation_intro,
                          children: [
                            const TextSpan(text: ' '),
                            TextSpan(
                              text: state.studyParticipation!.asAdjective,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const TextSpan(text: '.'),
                            TextSpan(text: tr.study_launch_participation_outro),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4.0),
                      SelectableText(
                        state.studyParticipation!.launchDescription,
                        style: ThemeConfig.bodyTextMuted(theme)
                            .copyWith(fontStyle: FontStyle.italic),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4.0),
                Opacity(
                  opacity: ThemeConfig.kMuteFadeFactor,
                  child: TextButton(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 8.0,
                        horizontal: 8.0,
                      ),
                      child: Text(
                        tr.action_button_study_participation_change,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    onPressed: () {
                      Navigator.maybePop(context)
                          .then((_) => controller.onChangeStudyParticipation());
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24.0),
            SelectableText(tr.study_launch_post_launch_intro),
            const SizedBox(height: 4.0),
            SelectableText(
              tr.study_launch_post_launch_summary,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 32.0),
            ReactiveFormConsumer(
              builder: (context, form, child) {
                return ColoredBox(
                  color: ThemeConfig.containerColor(theme),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12.0,
                      horizontal: 8.0,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ReactiveCheckbox(formControl: _toRegistryControl),
                        const SizedBox(width: 8.0),
                        Flexible(
                          child: FormControlLabel(
                            formControl: _toRegistryControl,
                            text: tr
                                .study_settings_publish_study_launch_description,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            if (!validator.isValid) ...[
              const SizedBox(height: 16.0),
              Text(
                "${tr.form_invalid_prompt}\n\n"
                "${validator.form.validationErrorSummary}",
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
        actionButtons: [
          const DismissButton(),
          ReactiveFormConsumer(
            builder: (context, form, child) {
              return PrimaryButton(
                text: tr.action_button_study_launch,
                icon: null,
                enabled: validator.isValid,
                onPressedFuture: () async {
                  // Overlapping saves do not always update the validator
                  final currentValidator = ref.refresh(
                    studyPublishValidatorProvider(studyId),
                  );
                  if (!currentValidator.isValid) return;
                  await controller.publishStudy(
                    toRegistry: _toRegistryControl.value!,
                  );
                },
                //.whenComplete(() => Navigator.maybePop(context)),
              );
            },
          ),
        ],
        maxWidth: 650,
        minWidth: 610,
      ),
    );
  }
}
