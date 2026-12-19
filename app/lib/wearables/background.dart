import 'package:studyu_app/util/google_health.dart';
import 'package:studyu_app/wearables/sync.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:workmanager/workmanager.dart';

@pragma('vm:entry-point')
void wearableDispatcher() {
  Workmanager().executeTask((name, input) async {
    try {
      await loadEnv();
      final id = await getActiveSubjectId();
      if (id == null || await WearableLink.load(id) == null) return true;
      final subject = await SupabaseQuery.getById<StudySubject>(
        id,
        selectedColumns: [
          '*',
          'study!study_subject_studyId_fkey(*)',
          'subject_progress(*)',
        ],
      );
      if (subject.isDeleted ||
          subject.startedAt == null ||
          subject.endDate(subject.startedAt!).isBefore(DateTime.now())) {
        return true;
      }
      await WearableSync(subject).run();
      return true;
    } on FitbitFailure catch (e) {
      return e != FitbitFailure.request;
    } catch (_) {
      return false;
    }
  });
}
