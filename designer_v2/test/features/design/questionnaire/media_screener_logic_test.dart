@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_designer_v2/features/design/enrollment/screener_question_form_controller.dart';
import 'package:studyu_designer_v2/features/design/enrollment/screener_question_logic_form_view.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/types/question_type.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  for (final type in [SurveyQuestionType.image, SurveyQuestionType.audio]) {
    testWidgets('${type.name} shows no eligibility controls', (tester) async {
      final model = ScreenerQuestionFormViewModel();
      addTearDown(model.dispose);
      model.questionTextControl.value = 'Media question';
      model.questionTypeControl.value = type;
      await tester.pump();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReactiveForm(
              formGroup: model.form,
              child: ScreenerQuestionLogicFormView(formViewModel: model),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(tr.media_question_logic_not_supported), findsOneWidget);
      expect(find.byType(ReactiveDropdownField<bool>), findsNothing);
      expect(tester.takeException(), isNull);
      await model.save();
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(model.buildFormData().toEligibilityCriterion(), isNull);
      expect(model.isDirty, isFalse);
    });
  }
}
