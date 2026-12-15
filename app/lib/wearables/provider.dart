import 'package:flutter/foundation.dart';
import 'package:health/health.dart';
import 'package:studyu_app/util/google_health.dart';
import 'package:studyu_core/core.dart';

typedef ChooseSource = Future<String?> Function(List<String> sources);

class WearableBatch() {
  final List<FitbitData> readings = [];
  bool excluded = false;
  String? source;
}

abstract interface class WearableProvider() {
  String? get source;
  bool get interactive;
  set source(String? value);
  set interactive(bool value);
  Future<WearableBatch> read(
    Set<FitbitQuestionType> metrics,
    DateTime from,
    DateTime until,
  );
}

WearableDevice? classifyDevice(String model) {
  final name = model.toLowerCase();
  if (name.contains('pixel watch')) return WearableDevice.pixelWatch;
  if (RegExp(r'\bfitbit\b').hasMatch(name) ||
      RegExp(r'^(charge|inspire|versa|sense|luxe|ace)( |$)').hasMatch(name)) {
    return WearableDevice.fitbit;
  }
  if (name.contains('apple watch') || RegExp('^watch[0-9]+,').hasMatch(name)) {
    return WearableDevice.appleWatch;
  }
  if (name.contains('garmin')) return WearableDevice.garmin;
  if (name.contains('galaxy watch') ||
      name.startsWith('sm-r8') ||
      name.startsWith('sm-r9')) {
    return WearableDevice.samsung;
  }
  if (name.contains('iphone') || name == 'phone') return WearableDevice.phone;
  if (RegExp(r'\b(watch|tracker|band|ring)\b').hasMatch(name)) {
    return WearableDevice.otherWearable;
  }
  return null;
}

const sleepLabels = {
  HealthDataType.SLEEP_AWAKE: 'wake',
  HealthDataType.SLEEP_AWAKE_IN_BED: 'wake',
  HealthDataType.SLEEP_ASLEEP: 'asleep',
  HealthDataType.SLEEP_DEEP: 'deep',
  HealthDataType.SLEEP_LIGHT: 'light',
  HealthDataType.SLEEP_REM: 'rem',
  HealthDataType.SLEEP_OUT_OF_BED: 'out_of_bed',
  HealthDataType.SLEEP_UNKNOWN: 'unknown',
};

class LocalWearableProvider(
  final WearableConfig config,
  @override var String? source,
  final ChooseSource? choose, {
  @override required var bool interactive,
}) implements WearableProvider {
  static bool get available =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  final health = Health();
  bool get android => defaultTargetPlatform == TargetPlatform.android;

  Future<void> authorize(Set<FitbitQuestionType> metrics, DateTime from) async {
    if (!available) throw FitbitFailure.configuration;
    await health.configure();
    if (android &&
        await health.getHealthConnectSdkStatus() !=
            HealthConnectSdkStatus.sdkAvailable) {
      if (interactive) await health.installHealthConnect();
      throw FitbitFailure.configuration;
    }
    final types = [
      if (metrics.contains(FitbitQuestionType.steps)) HealthDataType.STEPS,
      if (metrics.contains(FitbitQuestionType.heartrate))
        HealthDataType.HEART_RATE,
      if (metrics.contains(FitbitQuestionType.sleep))
        if (android)
          HealthDataType.SLEEP_SESSION
        else
          HealthDataType.SLEEP_ASLEEP,
    ];
    if (interactive &&
        (!android || await health.hasPermissions(types) != true)) {
      if (!await health.requestAuthorization(types)) {
        throw FitbitFailure.authorization;
      }
    }
    if (android && await health.hasPermissions(types) != true) {
      throw FitbitFailure.authorization;
    }
    if (interactive && android) {
      if (DateTime.now().difference(from).inDays >= 30 &&
          await health.isHealthDataHistoryAvailable() &&
          !await health.isHealthDataHistoryAuthorized()) {
        await health.requestHealthDataHistoryAuthorization();
      }
      if (await health.isHealthDataInBackgroundAvailable() &&
          !await health.isHealthDataInBackgroundAuthorized()) {
        await health.requestHealthDataInBackgroundAuthorization();
      }
    }
  }

  @override
  Future<WearableBatch> read(
    Set<FitbitQuestionType> metrics,
    DateTime from,
    DateTime until,
  ) async {
    await authorize(metrics, from);
    final batch = WearableBatch()..source = source;
    if (!from.isBefore(until)) return batch;
    final writers = <String, List<HealthDataPoint>>{};
    final types = [
      if (metrics.contains(FitbitQuestionType.steps)) HealthDataType.STEPS,
      if (metrics.contains(FitbitQuestionType.heartrate))
        HealthDataType.HEART_RATE,
      if (metrics.contains(FitbitQuestionType.sleep))
        ...sleepLabels.keys.where(
          (v) =>
              android ||
              v != HealthDataType.SLEEP_OUT_OF_BED &&
                  v != HealthDataType.SLEEP_AWAKE_IN_BED,
        ),
    ];
    for (var start = from; start.isBefore(until);) {
      final next = start.add(const Duration(days: 2));
      final end = next.isBefore(until) ? next : until;
      final points = await health.getHealthDataFromTypes(
        types: types,
        startTime: start,
        endTime: end,
      );
      for (final p in points) {
        final t = p.dateFrom.toUtc();
        if (t.isBefore(start) ||
            !t.isBefore(end) ||
            p.dateTo.toUtc().isAfter(until)) {
          continue;
        }
        if (!config.allowManual &&
            p.recordingMethod == RecordingMethod.manual) {
          continue;
        }
        final writer = android ? p.sourceName : p.sourceId;
        final model = p.deviceModel ?? '';
        final device = writer.startsWith('com.android.healthconnect.phone.')
            ? WearableDevice.phone
            : !android && model == 'Watch' && writer.startsWith('com.apple.')
            ? WearableDevice.appleWatch
            : classifyDevice(model);
        if (writer.isEmpty ||
            !config.accepts(WearableIntegration.local, device)) {
          batch.excluded = true;
          continue;
        }
        final key = model.isEmpty ? writer : '$writer · $model';
        (writers[key] ??= []).add(p);
      }
      start = end;
    }
    if (writers.isEmpty) return batch;
    if (batch.source == null) {
      batch.source = writers.length == 1
          ? writers.keys.single
          : await choose?.call(writers.keys.toList()..sort());
      if (batch.source == null) throw FitbitFailure.authorization;
    }
    final points = writers[batch.source];
    if (points == null) return batch..excluded = true;
    final pulse = <DateTime, List<double>>{};
    final seen = <String>{};
    for (final p in points) {
      final t = p.dateFrom.toUtc();
      final end = p.dateTo.toUtc();
      final key = '${p.type}/$t/$end';
      if (!seen.add(key)) {
        batch.excluded = true;
        continue;
      }
      final provenance = {
        'provider': android ? 'healthConnect' : 'healthKit',
        'source': batch.source!,
        'recordingMethod': p.recordingMethod.name,
      };
      if (p.type == HealthDataType.HEART_RATE) {
        final minute = t.copyWith(second: 0, millisecond: 0, microsecond: 0);
        if (!minute.isBefore(from)) {
          (pulse[minute] ??= []).add(
            (p.value as NumericHealthValue).numericValue.toDouble(),
          );
        }
        continue;
      }
      final localEnd = end.toLocal();
      final FitbitData data = p.type == HealthDataType.STEPS
          ? FitbitStepData(
              (p.value as NumericHealthValue).numericValue.toDouble(),
              t,
            )
          : FitbitSleepData(
              sleepLabels[p.type]!,
              t,
              DateTime(localEnd.year, localEnd.month, localEnd.day),
            );
      batch.readings.add(
        data
          ..origin = provenance
          ..endTime = end,
      );
    }
    for (final e in pulse.entries) {
      batch.readings.add(
        FitbitHeartData(e.value.reduce((a, b) => a + b) / e.value.length, e.key)
          ..origin = {
            'provider': android ? 'healthConnect' : 'healthKit',
            'source': batch.source!,
          }
          ..endTime = e.key.add(const Duration(minutes: 1)),
      );
    }
    return batch;
  }
}
