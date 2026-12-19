import 'package:studyu_app/wearables/background.dart';
import 'package:studyu_app/wearables/provider.dart';
import 'package:studyu_core/core.dart';
import 'package:workmanager/workmanager.dart';

const _task = 'health.studyu.app.wearables';

Future<void> scheduleWearableSync() async {
  if (!LocalWearableProvider.available) return;
  try {
    await Workmanager().initialize(wearableDispatcher);
    await Workmanager().registerPeriodicTask(
      _task,
      _task,
      frequency: const Duration(days: 1),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      constraints: Constraints(networkType: NetworkType.connected),
    );
  } catch (_) {
    StudyULogger.error('Background sync unavailable. Will retry on resume.');
  }
}
