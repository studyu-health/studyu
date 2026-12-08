import 'package:studyu_core/core.dart';

enum InviteCodesSortColumn() {
  code,
  enrolled,
}

class DelegatedStudyInvite(
  super.code,
  super.studyId, {
  required final bool redeemed,
}) extends StudyInvite;

extension StudyInviteX on StudyInvite {
  bool get hasPreconfiguredSchedule =>
      preselectedInterventionIds != null &&
      preselectedInterventionIds!.isNotEmpty;
}
