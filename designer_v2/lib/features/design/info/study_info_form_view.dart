import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/common_views/async_value_widget.dart';
import 'package:studyu_designer_v2/common_views/field_hint.dart';
import 'package:studyu_designer_v2/common_views/form_table_layout.dart';
import 'package:studyu_designer_v2/common_views/text_paragraph.dart';
import 'package:studyu_designer_v2/features/design/info/study_title_input_group.dart';
import 'package:studyu_designer_v2/features/design/study_design_page_view.dart';
import 'package:studyu_designer_v2/features/design/study_form_providers.dart';
import 'package:studyu_designer_v2/features/forms/form_validation.dart';
import 'package:studyu_designer_v2/features/study/study_controller.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

class const StudyDesignInfoFormView(super.studyId, {super.key})
    extends StudyDesignPageWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(studyControllerProvider(studyId));

    return AsyncValueWidget<Study>(
      value: state.study,
      data: (study) {
        final formViewModel = ref.watch(
          studyInfoFormViewModelProvider(studyId),
        );
        // A hint is not announced once the field has a value.
        Widget labelled(String label, Widget field, {String? hint}) =>
            Semantics(label: label, hint: hint, child: field);
        return ReactiveForm(
          formGroup: formViewModel.form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              TextParagraph(text: tr.form_study_design_info_description),
              const SizedBox(height: 24.0),
              FormTableLayout(
                rows: [
                  FormTableRow(
                    control: formViewModel.titleControl,
                    label: tr.form_field_study_title,
                    labelHelpText: tr.form_field_study_title_tooltip,
                    input: StudyTitleInputGroup(
                      titleControl: formViewModel.titleControl,
                      iconControl: formViewModel.iconControl,
                      titleValidationMessages:
                          formViewModel.titleControl.validationMessages,
                      iconValidationMessages:
                          formViewModel.iconControl.validationMessages,
                    ),
                  ),
                  FormTableRow(
                    control: formViewModel.descriptionControl,
                    label: tr.form_field_study_description,
                    labelHelpText: tr.form_field_study_description_tooltip,
                    input: labelled(
                      tr.form_field_study_description,
                      hint: tr.form_field_study_description_hint,
                      ReactiveTextField(
                        formControl: formViewModel.descriptionControl,
                        decoration: InputDecoration(
                          hint: FieldHint(tr.form_field_study_description_hint),
                        ),
                        validationMessages:
                            formViewModel.descriptionControl.validationMessages,
                        keyboardType: TextInputType.multiline,
                        minLines: 5,
                        maxLines: 5,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(500),
                        ],
                      ),
                    ),
                  ),
                ],
                columnWidths: const {
                  0: FixedColumnWidth(185.0),
                  1: FlexColumnWidth(),
                },
              ),
              const SizedBox(height: 32.0),
              FormSectionHeader(title: tr.form_section_publisher),
              const SizedBox(height: 12.0),
              TextParagraph(text: tr.form_section_publisher_description),
              const SizedBox(height: 24.0),
              FormTableLayout(
                rows: [
                  FormTableRow(
                    control: formViewModel.organizationControl,
                    label: tr.form_field_organization,
                    input: labelled(
                      tr.form_field_organization,
                      ReactiveTextField(
                        formControl: formViewModel.organizationControl,
                        decoration: InputDecoration(
                          hint: FieldHint(tr.form_field_organization),
                        ),
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(100),
                        ],
                        validationMessages: formViewModel
                            .organizationControl
                            .validationMessages,
                      ),
                    ),
                  ),
                  FormTableRow(
                    control: formViewModel.reviewBoardControl,
                    label: tr.form_field_review_board,
                    input: labelled(
                      tr.form_field_review_board,
                      ReactiveTextField(
                        formControl: formViewModel.reviewBoardControl,
                        decoration: InputDecoration(
                          hint: FieldHint(tr.form_field_review_board),
                        ),
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(100),
                        ],
                        validationMessages:
                            formViewModel.reviewBoardControl.validationMessages,
                      ),
                    ),
                  ),
                  FormTableRow(
                    control: formViewModel.reviewBoardNumberControl,
                    label: tr.form_field_review_board_number,
                    input: labelled(
                      tr.form_field_review_board_number,
                      ReactiveTextField(
                        formControl: formViewModel.reviewBoardNumberControl,
                        decoration: InputDecoration(
                          hint: FieldHint(tr.form_field_review_board_number),
                        ),
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(100),
                        ],
                        validationMessages: formViewModel
                            .reviewBoardNumberControl
                            .validationMessages,
                      ),
                    ),
                  ),
                  FormTableRow(
                    control: formViewModel.researchersControl,
                    label: tr.form_field_researchers,
                    input: labelled(
                      tr.form_field_researchers,
                      ReactiveTextField(
                        formControl: formViewModel.researchersControl,
                        decoration: InputDecoration(
                          hint: FieldHint(tr.form_field_researchers),
                        ),
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(100),
                        ],
                        validationMessages:
                            formViewModel.researchersControl.validationMessages,
                      ),
                    ),
                  ),
                  FormTableRow(
                    control: formViewModel.websiteControl,
                    label: tr.form_field_website,
                    input: labelled(
                      tr.form_field_website,
                      ReactiveTextField(
                        formControl: formViewModel.websiteControl,
                        decoration: InputDecoration(
                          hint: FieldHint(tr.form_field_website),
                        ),
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(300),
                        ],
                        validationMessages:
                            formViewModel.websiteControl.validationMessages,
                      ),
                    ),
                  ),
                  FormTableRow(
                    control: formViewModel.emailControl,
                    label: tr.form_field_contact_email,
                    input: labelled(
                      tr.form_field_contact_email,
                      ReactiveTextField(
                        formControl: formViewModel.emailControl,
                        decoration: InputDecoration(
                          hint: FieldHint(tr.form_field_contact_email),
                        ),
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(100),
                        ],
                        validationMessages:
                            formViewModel.emailControl.validationMessages,
                      ),
                    ),
                  ),
                  FormTableRow(
                    control: formViewModel.phoneControl,
                    label: tr.form_field_contact_phone,
                    input: labelled(
                      tr.form_field_contact_phone,
                      ReactiveTextField(
                        formControl: formViewModel.phoneControl,
                        decoration: InputDecoration(
                          hint: FieldHint(tr.form_field_contact_phone),
                        ),
                        inputFormatters: [LengthLimitingTextInputFormatter(50)],
                        validationMessages:
                            formViewModel.phoneControl.validationMessages,
                      ),
                    ),
                  ),
                  FormTableRow(
                    control: formViewModel.additionalInfoControl,
                    label: tr.form_field_contact_additional_info,
                    input: labelled(
                      tr.form_field_contact_additional_info,
                      ReactiveTextField(
                        formControl: formViewModel.additionalInfoControl,
                        decoration: InputDecoration(
                          hint: FieldHint(
                            tr.form_field_contact_additional_info,
                          ),
                        ),
                        keyboardType: TextInputType.multiline,
                        minLines: 5,
                        maxLines: 5,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(500),
                        ],
                      ),
                    ),
                  ),
                ],
                columnWidths: const {
                  0: FixedColumnWidth(180.0),
                  1: FlexColumnWidth(),
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
