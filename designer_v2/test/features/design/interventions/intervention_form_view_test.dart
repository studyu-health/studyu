@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/design/interventions/intervention_form_controller.dart';
import 'package:studyu_designer_v2/features/design/interventions/intervention_form_view.dart';
import 'package:studyu_designer_v2/features/design/interventions/intervention_task_form_controller.dart';
import 'package:studyu_designer_v2/features/design/interventions/intervention_task_form_view.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

import '../../../utils/designer_test_theme.dart';

void main() {
  setUpAll(() {
    AppTranslation.setForTesting(AppLocalizationsEn());
  });

  testWidgets('intervention title field keeps its label filled and empty', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final viewModel = InterventionFormViewModel(
      study: Study.withId('test-user'),
    );

    await tester.pumpWidget(
      _buildHarness(
        viewModel.form,
        InterventionFormView(formViewModel: viewModel),
      ),
    );

    expect(
      _fieldSemantics(tester, viewModel.interventionTitleControl),
      isSemantics(
        label: tr.form_field_intervention_title,
        value: viewModel.interventionTitleControl.value,
        isTextField: true,
      ),
    );

    viewModel.interventionTitleControl.value = '';
    await tester.pumpAndSettle();

    expect(
      _fieldSemantics(tester, viewModel.interventionTitleControl),
      isSemantics(label: tr.form_field_intervention_title, isTextField: true),
    );
    semantics.dispose();
  });

  testWidgets('task title field keeps its label filled and empty', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final viewModel = InterventionTaskFormViewModel();

    await tester.pumpWidget(
      _buildHarness(
        viewModel.form,
        InterventionTaskFormView(formViewModel: viewModel),
      ),
    );
    await tester.pump(Duration.zero); // flush the view model's runAsync timer

    expect(
      _fieldSemantics(tester, viewModel.taskTitleControl),
      isSemantics(
        label: tr.form_field_intervention_task_title,
        value: viewModel.taskTitleControl.value,
        isTextField: true,
      ),
    );

    viewModel.taskTitleControl.value = '';
    await tester.pumpAndSettle();

    expect(
      _fieldSemantics(tester, viewModel.taskTitleControl),
      isSemantics(
        label: tr.form_field_intervention_task_title,
        isTextField: true,
      ),
    );
    semantics.dispose();
  });
}

Widget _buildHarness(FormGroup form, Widget view) {
  return ProviderScope(
    child: MaterialApp(
      theme: designerTestTheme(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: ReactiveForm(formGroup: form, child: view),
        ),
      ),
    ),
  );
}

SemanticsNode _fieldSemantics(
  WidgetTester tester,
  FormControl<String> control,
) {
  return tester.getSemantics(
    find.descendant(
      of: find.byWidgetPredicate(
        (widget) =>
            widget is ReactiveTextField && widget.formControl == control,
      ),
      matching: find.byType(EditableText),
    ),
  );
}
