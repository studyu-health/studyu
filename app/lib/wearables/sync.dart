import 'dart:convert';

import 'package:studyu_app/util/fitbit_handler.dart';
import 'package:studyu_app/util/google_health.dart';
import 'package:studyu_app/wearables/google_provider.dart';
import 'package:studyu_app/wearables/provider.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';

extension WearableStudy on Study {
  WearableConfig get wearablePolicy =>
      wearableConfig ??
      const WearableConfig(integration: WearableIntegration.googleHealth);

  Iterable<({String task, FitbitQuestion question})> get sensors sync* {
    for (final task in observations.whereType<QuestionnaireTask>()) {
      for (final q in task.questions.questions.whereType<FitbitQuestion>()) {
        if (q.conditional == null && q.types.isNotEmpty) {
          yield (task: task.id, question: q);
        }
      }
    }
  }

  Set<FitbitQuestionType> get metrics =>
      sensors.expand((s) => s.question.types).toSet();
}

class WearableLink(
  final WearableIntegration method, {
  final String? account,
  final String? source,
  final DateTime? since,
  final DateTime? last,
  final DateTime? latest,
  final DateTime? lastHistory,
  final bool excluded = false,
}) {
  static String key(String id) => 'wearable_link_$id';
  static Future<WearableLink?> load(String id) async {
    final raw = await SecureStorage.read(key(id));
    if (raw == null) return null;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    return WearableLink(
      WearableIntegration.values.byName(data['method'] as String),
      account: data['account'] as String?,
      source: data['source'] as String?,
      since: DateTime.tryParse(data['since'] as String? ?? ''),
      last: DateTime.tryParse(data['last'] as String? ?? ''),
      latest: DateTime.tryParse(data['latest'] as String? ?? ''),
      lastHistory: DateTime.tryParse(data['lastHistory'] as String? ?? ''),
      excluded: data['excluded'] == true,
    );
  }

  Future<void> save(String id) => SecureStorage.write(
    key(id),
    jsonEncode({
      'method': method.name,
      'source': source,
      'account': account,
      'since': since?.toIso8601String(),
      'last': last?.toIso8601String(),
      'latest': latest?.toIso8601String(),
      'lastHistory': lastHistory?.toIso8601String(),
      'excluded': excluded,
    }),
  );
}

DateTime importStart(
  DateTime start,
  DateTime? last,
  DateTime? history,
  DateTime now, {
  required bool full,
}) {
  if (full ||
      last == null ||
      history == null ||
      now.difference(history).inDays >= 7) {
    return start;
  }
  final overlap = last.subtract(const Duration(days: 3));
  return overlap.isBefore(start) ? start : overlap;
}

List<FitbitData> mergeReadings(
  Iterable<FitbitData> old,
  Iterable<FitbitData> incoming,
) {
  final readings = <String, FitbitData>{};
  for (final d in [...old, ...incoming]) {
    final t = fitbitTimestamp(d).toUtc();
    readings['${d.type}/$t'] = d;
  }
  return readings.values.toList()
    ..sort((a, b) => fitbitTimestamp(a).compareTo(fitbitTimestamp(b)));
}

class WearableSync(final StudySubject subject) {
  bool received = false;
  static final _running = <String>{};

  Future<void> _ensureActive() async {
    if (subject.isDeleted ||
        subject.startedAt == null ||
        await getActiveSubjectId() != subject.id ||
        client.auth.currentUser?.id != subject.userId) {
      throw FitbitFailure.authorization;
    }
  }

  Future<WearableLink?> run({
    WearableIntegration? connect,
    ChooseSource? choose,
    bool change = false,
    bool full = false,
    FitbitQuestion? question,
    String? taskId,
  }) async {
    if (!_running.add(subject.id)) throw FitbitFailure.request;
    try {
      await _ensureActive();
      final config = subject.study.wearablePolicy;
      final old = await WearableLink.load(subject.id);
      final method = connect ?? old?.method;
      if (method == null) return null;
      if (!config.canLink(old?.method, method, change: change)) {
        throw FitbitFailure.authorization;
      }
      final previous = change ? null : old;
      final interactive = connect != null;
      final WearableProvider provider = method == WearableIntegration.local
          ? LocalWearableProvider(
              config,
              previous?.source,
              choose,
              interactive: interactive,
            )
          : GoogleWearableProvider(
              config,
              previous?.account,
              previous?.source,
              choose,
              interactive: interactive,
            );
      final sensors = question == null
          ? subject.study.sensors.toList()
          : [(question: question, task: taskId!)];
      final types = sensors.expand((s) => s.question.types).toSet();
      if (types.isEmpty) return null;
      final start = subject.startedAt!.toUtc();
      final now = DateTime.now().toUtc().copyWith(
        second: 0,
        millisecond: 0,
        microsecond: 0,
      );
      final end = subject.endDate(start);
      final until = end.isBefore(now) ? end : now;
      // A replacement source owns only the interval after the last sync.
      // Avoid merging overlapping step intervals from different providers.
      final boundary = change && old?.latest != null
          ? old?.last
          : previous?.since;
      final since = boundary != null && boundary.isAfter(start)
          ? boundary
          : start;
      final from = importStart(
        since,
        previous?.last,
        previous?.lastHistory,
        now,
        full: full || interactive,
      );
      var latest = previous?.latest;
      var source = previous?.source;
      var excluded = false;
      var savedSource = previous?.source;
      var cursor = from;
      do {
        final limit = cursor.add(const Duration(days: 7));
        final stop = limit.isBefore(until) ? limit : until;
        final batch = await provider.read(types, cursor, stop);
        source = batch.source;
        provider.source = source;
        provider.interactive = false;
        excluded = excluded || batch.excluded;
        final rows = batch.readings.where((d) {
          final t = fitbitTimestamp(d);
          return !t.isBefore(since) &&
              t.isBefore(until) &&
              d.endTime?.isAfter(until) != true;
        }).toList();
        await _ensureActive();
        if (rows.isNotEmpty) {
          // Bind the source before the first write, even if a later page fails.
          if (savedSource != source || change && cursor == from) {
            await WearableLink(
              method,
              source: source,
              account: provider is GoogleWearableProvider
                  ? provider.linkedAccount
                  : null,
              since: since,
              last: previous?.last,
              latest: previous?.latest,
              lastHistory: previous?.lastHistory,
            ).save(subject.id);
            savedSource = source;
          }
          await _persist(sensors, rows);
          received = true;
          for (final d in rows) {
            final time = fitbitTimestamp(d).toUtc();
            if (latest == null || latest.isBefore(time)) latest = time;
          }
        }
        cursor = stop;
      } while (cursor.isBefore(until));
      final link = WearableLink(
        method,
        source: source,
        account: provider is GoogleWearableProvider
            ? provider.linkedAccount
            : null,
        since: since,
        last: until.isAfter(start) ? now : null,
        latest: latest,
        excluded: excluded,
        lastHistory: from == since ? now : previous?.lastHistory,
      );
      await _ensureActive();
      await link.save(subject.id);
      return link;
    } finally {
      _running.remove(subject.id);
    }
  }

  // One record per task and UTC day. A separate period keeps these rows
  // independent from participant answers to scheduled questionnaires.
  Future<void> _persist(
    List<({String task, FitbitQuestion question})> sensors,
    List<FitbitData> rows,
  ) async {
    final days = <DateTime, List<FitbitData>>{};
    for (final d in rows) {
      final t = fitbitTimestamp(d).toUtc();
      (days[DateTime.utc(t.year, t.month, t.day)] ??= []).add(d);
    }
    final legacy = {
      for (final s in sensors)
        s: FitbitHandler.previousTimestamps(s.question, s.task, subject),
    };
    for (final day in days.entries) {
      for (final task in sensors.map((s) => s.task).toSet()) {
        final subset = sensors.where((s) => s.task == task);
        final byQuestion = <String, List<FitbitData>>{};
        for (final s in subset) {
          final values = day.value
              .where(
                (v) =>
                    s.question.types.any((t) => t.name == v.type) &&
                    legacy[s]?[v.type]?.contains(fitbitTimestamp(v).toUtc()) !=
                        true,
              )
              .toList();
          if (values.isNotEmpty) byQuestion[s.question.id] = values;
        }
        if (byQuestion.isEmpty) continue;
        await _saveDay(day.key, task, byQuestion);
      }
    }
  }

  Future<void> _saveDay(
    DateTime day,
    String task,
    Map<String, List<FitbitData>> incoming,
  ) async {
    final index = subject.study.observations.indexWhere((o) => o.id == task);
    if (index < 0) throw FitbitFailure.configuration;
    final base = day.isBefore(subject.startedAt!)
        ? subject.startedAt!.toUtc()
        : day;
    final stamp = base.add(Duration(microseconds: 17 + index));
    final table = client.from(SubjectProgress.tableName);
    final existing = await table
        .select()
        .eq('subject_id', subject.id)
        .eq('completed_at', stamp.toIso8601String())
        .maybeSingle();
    final old = existing == null ? null : SubjectProgress.fromJson(existing);
    if (old != null && (old.taskId != task || !old.isWearableImport)) {
      throw FitbitFailure.request;
    }
    final state = old == null
        ? QuestionnaireState()
        : old.result.result as QuestionnaireState;
    var changed = false;
    for (final entry in incoming.entries) {
      final previous = state.answers[entry.key]?.response as List? ?? const [];
      final data = mergeReadings(
        previous.map((v) => FitbitData.fromJson(v as Map<String, dynamic>)),
        entry.value,
      );
      if (jsonEncode(previous) == jsonEncode(data)) continue;
      changed = true;
      state.answers[entry.key] = Answer<List<FitbitData>>(
        entry.key,
        DateTime.now().toUtc(),
      )..response = data;
    }
    if (!changed) return;
    final progress = SubjectProgress(
      subjectId: subject.id,
      interventionId:
          subject.getInterventionForDate(base.toLocal())?.id ??
          Study.baselineID,
      taskId: task,
      resultType: 'QuestionnaireState',
      result: Result<QuestionnaireState>.app(
        type: 'QuestionnaireState',
        periodId: 'wearable:${DateTime.now().microsecondsSinceEpoch}',
        result: state,
      ),
    )..completedAt = stamp;
    await _ensureActive();
    // Optimistic concurrency across the UI and background isolates. A conflict
    // leaves the cursor unchanged so the next run reads the newer row again.
    if (old == null) {
      await table.insert(progress.toJson());
    } else {
      await table
          .update({'result': progress.result.toJson()})
          .eq('subject_id', subject.id)
          .eq('completed_at', stamp.toIso8601String())
          .eq('result->>periodId', old.result.periodId!)
          .select('completed_at')
          .single();
    }
  }
}
