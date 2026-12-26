import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_designer_v2/features/design/shared/schedule/schedule_controls_view.dart';
import 'package:studyu_designer_v2/features/design/shared/schedule/schedule_form_controller_mixin.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

class _ScheduleTestControls() with WithScheduleControls;

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  testWidgets('time restriction switch exposes its label and state', (
    tester,
  ) async {
    final controls = _ScheduleTestControls();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ReactiveForm(
              formGroup: FormGroup(controls.scheduleFormControls),
              child: ScheduleControls(formViewModel: controls),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    void expectSwitch(bool toggled) => expect(
      tester.getSemantics(find.byType(Switch)),
      isSemantics(
        label: tr.form_field_time_restriction,
        hasTapAction: true,
        hasToggledState: true,
        isToggled: toggled,
      ),
    );

    expectSwitch(false);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expectSwitch(true);
  });
}
