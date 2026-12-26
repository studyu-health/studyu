// The study controller imports browser-only dependencies.
@TestOn('browser')
library;

import 'dart:ui' show SemanticsRole;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/study/settings/study_settings_dialog.dart';
import 'package:studyu_designer_v2/features/study/settings/study_settings_form_controller.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

import '../../../utils/designer_test_theme.dart';
import '../../dashboard/dashboard_controller_pagination_test.mocks.dart';

const _studyId = 'study-1';

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  for (final publishStudy in [true, false]) {
    final field = publishStudy ? 'study' : 'results';
    testWidgets('the publish $field switch exposes its label and state', (
      tester,
    ) async {
      final study = Study.withId(_studyId)..registryPublished = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            studySettingsFormViewModelProvider(_studyId).overrideWithValue(
              StudySettingsFormViewModel(
                studyRepository: MockStudyRepository(),
                initialStudy: study,
              ),
            ),
          ],
          child: MaterialApp(
            theme: designerTestTheme(),
            home: const Scaffold(body: StudySettingsDialog(_studyId)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final control = find.byType(Switch).at(publishStudy ? 0 : 1);
      final label = publishStudy
          ? tr.study_settings_publish_study
          : tr.study_settings_publish_results;
      void expectSwitch(bool toggled) {
        final node = tester.getSemantics(control);
        expect(node.role, isNot(SemanticsRole.cell));
        expect(
          node,
          isSemantics(
            label: label,
            hasTapAction: true,
            hasToggledState: true,
            isToggled: toggled,
          ),
        );
      }

      expectSwitch(publishStudy);
      await tester.tap(control);
      await tester.pumpAndSettle();
      expectSwitch(!publishStudy);
    });
  }
}
