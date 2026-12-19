import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:studyu_core/core.dart';

const _scope = 'https://www.googleapis.com/auth/googlehealth.';
const _wearables = 'users/me/dataSourceFamilies/google-wearables';

List<String> googleHealthScopes(Iterable<FitbitQuestionType> types) => [
  for (final type in types.toSet())
    switch (type) {
      FitbitQuestionType.steps => '${_scope}activity_and_fitness.readonly',
      FitbitQuestionType.heartrate =>
        '${_scope}health_metrics_and_measurements.readonly',
      FitbitQuestionType.sleep => '${_scope}sleep.readonly',
    },
];

enum FitbitFailure() implements Exception {
  configuration,
  authorization,
  request,
}

DateTime fitbitTimestamp(FitbitData data) =>
    data is FitbitSleepData ? data.entryDateTime : data.dateTime;

/// Google Health v4. Keep the one-minute resolution of StudyU questionnaires.
class GoogleHealth(final http.Client client, final String accessToken) {
  Future<String> identity() async {
    final data = await _response(
      client.get(
        Uri.https('health.googleapis.com', '/v4/users/me/identity'),
        headers: {'Authorization': 'Bearer $accessToken'},
      ),
    );
    final id = data['healthUserId'] as String?;
    if (id == null || id.isEmpty) throw FitbitFailure.authorization;
    return id;
  }

  Future<List<FitbitData>> read(
    FitbitQuestionType type,
    DateTime from,
    DateTime until,
  ) async {
    final result = <FitbitData>[];
    var start = from.toUtc();
    while (start.isBefore(until)) {
      // Heart-rate rollups allow at most 14 days per request.
      final limit = start.add(const Duration(days: 14));
      final end = limit.isBefore(until) ? limit : until.toUtc();
      final tokens = <String>{};
      String? token;
      do {
        final page = await _request(type, start, end, token);
        final key = type == FitbitQuestionType.sleep
            ? 'dataPoints'
            : 'rollupDataPoints';
        for (final point
            in (page[key] as List? ?? const []).cast<Map<String, dynamic>>()) {
          result.addAll(_decode(type, point));
        }
        token = page['nextPageToken'] as String?;
        if (token != null && !tokens.add(token)) throw FitbitFailure.request;
      } while (token != null && token.isNotEmpty);
      start = end;
    }
    return result;
  }

  Future<Map<String, dynamic>> _request(
    FitbitQuestionType type,
    DateTime start,
    DateTime end,
    String? token,
  ) {
    final name = type == FitbitQuestionType.heartrate
        ? 'heart-rate'
        : type.name;
    final path = '/v4/users/me/dataTypes/$name/dataPoints';
    final headers = {'Authorization': 'Bearer $accessToken'};
    final from = start.toIso8601String();
    final until = end.toIso8601String();
    final options = {'dataSourceFamily': _wearables, 'pageToken': ?token};
    final request = type == FitbitQuestionType.sleep
        ? client.get(
            Uri.https('health.googleapis.com', '$path:reconcile', {
              ...options,
              'filter':
                  'sleep.interval.end_time >= "$from" AND sleep.interval.end_time < "$until"',
            }),
            headers: headers,
          )
        : client.post(
            Uri.https('health.googleapis.com', '$path:rollUp'),
            headers: {...headers, 'Content-Type': 'application/json'},
            body: jsonEncode({
              ...options,
              'windowSize': '60s',
              'range': {'startTime': from, 'endTime': until},
            }),
          );
    return _response(request);
  }

  // Rollups omit device provenance. Use individual records for restricted studies.
  Future<List<FitbitData>> readDeviceRecords(
    FitbitQuestionType type,
    DateTime from,
    DateTime until,
  ) async {
    final name = type == FitbitQuestionType.heartrate
        ? 'heart-rate'
        : type.name;
    final field = switch (type) {
      FitbitQuestionType.steps => 'steps.interval.start_time',
      FitbitQuestionType.heartrate => 'heart_rate.sample_time.physical_time',
      FitbitQuestionType.sleep => 'sleep.interval.end_time',
    };
    final records = <FitbitData>[];
    for (var a = from.toUtc(); a.isBefore(until);) {
      final next = a.add(const Duration(days: 1));
      final b = next.isBefore(until) ? next : until.toUtc();
      String? token;
      final seen = <String>{};
      do {
        final uri = Uri.https(
          'health.googleapis.com',
          '/v4/users/me/dataTypes/$name/dataPoints',
          {
            'filter':
                '$field >= "${a.toIso8601String()}" AND $field < "${b.toIso8601String()}"',
            'dataSourceFamily': _wearables,
            'pageSize': type == FitbitQuestionType.sleep ? '25' : '10000',
            'pageToken': ?token,
          },
        );
        final page = await _response(
          client.get(uri, headers: {'Authorization': 'Bearer $accessToken'}),
        );
        for (final row
            in (page['dataPoints'] as List? ?? const [])
                .cast<Map<String, dynamic>>()) {
          final dataSource = row['dataSource'] as Map<String, dynamic>?;
          if (dataSource?['recordingMethod'] == 'MANUAL') continue;
          final device = dataSource?['device'] as Map<String, dynamic>?;
          final model = [
            device?['manufacturer'],
            device?['displayName'],
          ].whereType<String>().join(' ').trim();
          final origin = {'provider': 'googleHealth', 'source': model};
          if (type == FitbitQuestionType.sleep) {
            for (final item in _decode(type, row)) {
              records.add(item..origin = origin);
            }
          } else if (type == FitbitQuestionType.steps) {
            final point = row['steps'] as Map<String, dynamic>;
            final span = point['interval'] as Map<String, dynamic>;
            records.add(
              FitbitStepData(
                  double.parse(point['count'].toString()),
                  DateTime.parse(span['startTime'] as String),
                )
                ..origin = origin
                ..endTime = DateTime.parse(span['endTime'] as String),
            );
          } else {
            final point = row['heartRate'] as Map<String, dynamic>;
            final sample = point['sampleTime'] as Map<String, dynamic>;
            records.add(
              FitbitHeartData(
                double.parse(point['beatsPerMinute'].toString()),
                DateTime.parse(sample['physicalTime'] as String),
              )..origin = origin,
            );
          }
        }
        token = page['nextPageToken'] as String?;
        if (token != null && !seen.add(token)) throw FitbitFailure.request;
      } while (token != null && token.isNotEmpty);
      a = b;
    }
    return records;
  }

  Future<Map<String, dynamic>> _response(Future<http.Response> request) async {
    final response = await request.timeout(const Duration(seconds: 30));
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw FitbitFailure.authorization;
    }
    if (response.statusCode != 200) throw FitbitFailure.request;
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  Iterable<FitbitData> _decode(
    FitbitQuestionType type,
    Map<String, dynamic> point,
  ) sync* {
    switch (type) {
      case FitbitQuestionType.steps:
        final steps = point['steps'] as Map<String, dynamic>?;
        if (steps == null) return;
        yield FitbitStepData(
          double.parse(steps['countSum'].toString()),
          DateTime.parse(point['startTime'] as String),
        );
      case FitbitQuestionType.heartrate:
        final heart = point['heartRate'] as Map<String, dynamic>?;
        if (heart == null) return;
        yield FitbitHeartData(
          (heart['beatsPerMinuteAvg'] as num).toDouble(),
          DateTime.parse(point['startTime'] as String),
        );
      case FitbitQuestionType.sleep:
        final sleep = point['sleep'] as Map<String, dynamic>;
        final interval = sleep['interval'] as Map<String, dynamic>;
        final wake = DateTime.parse(interval['endTime'] as String).toLocal();
        final date = DateTime(wake.year, wake.month, wake.day);
        for (final stage
            in (sleep['stages'] as List? ?? const [])
                .cast<Map<String, dynamic>>()) {
          final level = (stage['type'] as String).toLowerCase();
          yield FitbitSleepData(
            level == 'awake' ? 'wake' : level,
            DateTime.parse(stage['startTime'] as String),
            date,
          )..endTime = DateTime.tryParse(stage['endTime'] as String? ?? '');
        }
    }
  }
}
