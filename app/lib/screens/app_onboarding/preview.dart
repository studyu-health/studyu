import 'package:studyu_app/app_router.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_core/core.dart';

class Preview(final Map<String, String> parameters) {
  String? get selectedRoute => parameters['route'];
  String? get extra => parameters['extra'];

  StudySubject createSubject(Study study, {required bool started}) {
    final interventions = study.interventions.map((item) => item.id).toList();
    final selectedIntervention = selectedRoute == 'intervention' ? extra : null;
    if (selectedIntervention != null &&
        interventions.remove(selectedIntervention)) {
      interventions.insert(0, selectedIntervention);
      study.schedule.includeBaseline = false;
    }

    return StudySubject.fromStudy(
      study,
      AppState.previewAccountId,
      interventions.take(2).toList(),
      null,
    )..startedAt = started ? DateTime.now().toUtc() : null;
  }

  static const allowedPaths = {
    '/${RouteNames.preview}',
    '/${RouteNames.studyOverview}',
    '/${RouteNames.terms}',
    '/${RouteNames.eligibilityCheck}',
    '/${RouteNames.interventionSelection}',
    '/${RouteNames.journey}',
    '/${RouteNames.consent}',
    '/${RouteNames.dashboard}',
    '/${RouteNames.task}',
    '/${RouteNames.studyInformation}',
    '/${RouteNames.reportDetails}',
  };
}
