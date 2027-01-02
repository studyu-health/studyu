// The study controller imports browser-only dependencies.
@TestOn('browser')
library;

import 'dart:ui' show SemanticsRole;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/design/reports/section/report_item_form_controller.dart';
import 'package:studyu_designer_v2/features/design/reports/section/report_item_form_view.dart';
import 'package:studyu_designer_v2/features/design/reports/section/types/data_reference_identifier.dart';
import 'package:studyu_designer_v2/features/design/reports/section/types/section_type.dart';
import 'package:studyu_designer_v2/features/study/study_controller.dart';
import 'package:studyu_designer_v2/features/study/study_controller_state.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/model_repository.dart';

import '../../../repositories/study_repository_test.mocks.dart'
    show MockGoRouter;
import '../../../utils/designer_test_theme.dart';
import '../../dashboard/dashboard_controller_pagination_test.mocks.dart'
    show MockStudyRepository;

Future<ReportItemFormViewModel> _pumpReport(
  WidgetTester tester, {
  ReportSectionType type = ReportSectionType.average,
  String title = '',
  String description = '',
}) async {
  await tester.binding.setSurfaceSize(const Size(1100, 1200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final question = ScaleQuestion.withId()..prompt = 'Energy';
  final task = QuestionnaireTask.withId()
    ..title = 'Daily survey'
    ..questions.questions.add(question);
  final study = Study.withId('user')..observations.add(task);
  final model = ReportItemFormViewModel()
    ..sectionTypeControl.value = type
    ..titleControl.value = title
    ..descriptionControl.value = description
    ..temporalAggregationControl.value = const TemporalAggregationFormatted(
      TemporalAggregation.phase,
    )
    ..improvementDirectionControl.value = const ImprovementDirectionFormatted(
      ImprovementDirection.negative,
    )
    ..dataReferenceControl.value = DataReferenceIdentifier<num>(
      task.id,
      question.id,
    );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        studyControllerProvider(study.id).overrideWithValue(
          StudyControllerState(
            studyId: study.id,
            studyRepository: MockStudyRepository(),
            router: MockGoRouter(),
            currentUser: null,
            studyWithMetadata: WrappedModel(study),
          ),
        ),
      ],
      child: MaterialApp(
        theme: designerTestTheme(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ReactiveForm(
              formGroup: model.form,
              child: ReportItemFormView(
                formViewModel: model,
                studyId: study.id,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return model;
}

void _expectTextField(
  WidgetTester tester,
  FormControl<String> control,
  String label,
  String value,
) {
  expect(
    tester.getSemantics(
      find.descendant(
        of: find.byWidgetPredicate(
          (widget) =>
              widget is ReactiveTextField && widget.formControl == control,
        ),
        matching: find.byType(EditableText),
      ),
    ),
    isSemantics(label: label, value: value, isTextField: true),
  );
}

void _expectDropdown<T>(WidgetTester tester, String label, String selection) {
  final node = tester.getSemantics(find.byType(DropdownButton<T>));
  expect(node.role, isNot(SemanticsRole.cell));
  expect(node, isSemantics(label: '$label\n$selection', hasTapAction: true));
}

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  testWidgets('section type exposes its label and selection', (tester) async {
    await _pumpReport(tester);
    _expectDropdown<ReportSectionType>(
      tester,
      tr.form_field_report_section_type,
      tr.reportSection_type_average,
    );
  });

  testWidgets('aggregation exposes its label and selection', (tester) async {
    await _pumpReport(tester);
    _expectDropdown<TemporalAggregationFormatted>(
      tester,
      tr.form_field_report_average_temporalAggregation_title,
      tr.reportSection_type_temporalAggregation_phase,
    );
  });

  testWidgets('improvement direction exposes its label and selection', (
    tester,
  ) async {
    await _pumpReport(tester, type: ReportSectionType.linearRegression);
    _expectDropdown<ImprovementDirectionFormatted>(
      tester,
      tr.form_field_report_improvementDirection_title,
      tr.reportSection_type_improvementDirection_negative,
    );
  });

  testWidgets('data source exposes its label and selection', (tester) async {
    await _pumpReport(tester);
    _expectDropdown<DataReferenceIdentifier>(
      tester,
      tr.form_field_report_data_source_title,
      'Daily survey > Energy',
    );
  });

  testWidgets('filled report title keeps its label', (tester) async {
    final model = await _pumpReport(tester, title: 'Weekly energy');
    _expectTextField(
      tester,
      model.titleControl,
      tr.form_field_report_title,
      'Weekly energy',
    );
  });

  testWidgets('filled report text keeps its label', (tester) async {
    final model = await _pumpReport(tester, description: 'Energy summary');
    _expectTextField(
      tester,
      model.descriptionControl,
      tr.form_field_report_text,
      'Energy summary',
    );
  });
}
