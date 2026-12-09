@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/design/measurements/measurements_form_controller.dart';
import 'package:studyu_designer_v2/features/design/measurements/measurements_form_data.dart';
import 'package:studyu_designer_v2/features/study/realtime_study_design.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

import '../../../repositories/study_repository_test.mocks.dart';

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  test(
    'another survey operation keeps an unresolved conflict visible',
    () async {
      final study = Study.withId('owner')
        ..observations = [
          for (final (id, title) in [
            ('a', 'First'),
            ('b', 'Second'),
            ('c', 'Third'),
          ])
            (QuestionnaireTask()
              ..id = id
              ..title = title),
        ];
      final failedSources = <Object>{};
      final sources = <Object>[];
      final measurements = MeasurementsFormViewModel(
        study: study,
        formData: MeasurementsFormData.fromStudy(study),
        router: MockGoRouter(),
        saveDraftDesign: ({required base, required edited, source}) async {
          final operation = source!;
          sources.add(operation);
          if (sources.length == 1) {
            failedSources.add(operation);
            throw const StudyDesignConflict();
          }
          failedSources.remove(operation);
          return edited;
        },
      );
      addTearDown(measurements.dispose);

      measurements.reorderSurvey(0, 2);
      await Future<void>.delayed(Duration.zero);
      measurements.reorderSurvey(1, 3);
      await Future<void>.delayed(Duration.zero);

      expect(sources, hasLength(2));
      expect(sources.first, isNot(same(sources.last)));
      expect(failedSources, {sources.first});
      expect(measurements.hasFailedDraftEdits, isTrue);
      await measurements.retryFailedDraftEdits(sources.first);
      expect(sources.last, same(sources.first));
      expect(failedSources, isEmpty);
      expect(measurements.hasPendingDraftEdits, isFalse);
    },
  );
}
