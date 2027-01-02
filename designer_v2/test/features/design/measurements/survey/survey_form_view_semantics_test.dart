@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/design/measurements/survey/survey_form_controller.dart';
import 'package:studyu_designer_v2/features/design/measurements/survey/survey_form_view.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

import '../../../../utils/designer_test_theme.dart';

void main() {
  setUpAll(() {
    AppTranslation.setForTesting(AppLocalizationsEn());
  });

  testWidgets('survey title field keeps its label filled and empty', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final viewModel = MeasurementSurveyFormViewModel(
      study: Study.withId('test-user'),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: designerTestTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReactiveForm(
                formGroup: viewModel.form,
                child: MeasurementSurveyFormView(formViewModel: viewModel),
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      tester.getSemantics(
        find.descendant(
          of: find.byWidgetPredicate(
            (widget) =>
                widget is ReactiveTextField &&
                widget.formControl == viewModel.surveyTitleControl,
          ),
          matching: find.byType(EditableText),
        ),
      ),
      isSemantics(
        label: tr.form_field_measurement_survey_title,
        value: viewModel.surveyTitleControl.value,
        isTextField: true,
      ),
    );

    viewModel.surveyTitleControl.value = '';
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(
        find.descendant(
          of: find.byWidgetPredicate(
            (widget) =>
                widget is ReactiveTextField &&
                widget.formControl == viewModel.surveyTitleControl,
          ),
          matching: find.byType(EditableText),
        ),
      ),
      isSemantics(
        label: tr.form_field_measurement_survey_title,
        isTextField: true,
      ),
    );
    semantics.dispose();
  });
}
