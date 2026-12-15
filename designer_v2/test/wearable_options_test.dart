import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/design/measurements/wearable_options.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

void main() {
  testWidgets(
    'Google greys incompatible chips and switching back restores them',
    (tester) async {
      AppTranslation.setForTesting(lookupAppLocalizations(const Locale('en')));
      final control = FormControl<WearableConfig>(
        value: const WearableConfig(
          devices: {WearableDevice.fitbit, WearableDevice.appleWatch},
        ),
      );
      addTearDown(control.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: WearableOptions(control: control, readOnly: false),
            ),
          ),
        ),
      );
      await tester.tap(find.text(tr.fitbit_question_title));
      await tester.pumpAndSettle();
      Future<void> select(String name) async {
        await tester.tap(find.byType(DropdownButton<WearableIntegration>));
        await tester.pumpAndSettle();
        await tester.tap(find.text(name).last);
        await tester.pumpAndSettle();
      }

      FilterChip chip(WearableDevice d) =>
          tester.widget(find.byKey(ValueKey(d)));
      await select('Google Health API');
      expect(control.value!.devices, {WearableDevice.fitbit});
      expect(chip(WearableDevice.appleWatch).onSelected, isNull);
      expect(chip(WearableDevice.phone).onSelected, isNull);
      expect(chip(WearableDevice.garmin).onSelected, isNull);
      expect(chip(WearableDevice.pixelWatch).onSelected, isNotNull);
      await select('Health Connect / Apple Health');
      expect(chip(WearableDevice.appleWatch).onSelected, isNotNull);
      expect(chip(WearableDevice.appleWatch).selected, isFalse);
    },
  );
}
