import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:studyu_app/util/google_health.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';

abstract final class FitbitHandler() {
  static const _clientIdKey = 'GOOGLE_HEALTH_WEB_CLIENT_ID';
  static const _buildId = String.fromEnvironment(_clientIdKey);
  static final _webId = _buildId.isNotEmpty
      ? _buildId
      : getEnv(_clientIdKey, optional: true) ?? '';
  static final _initialized = GoogleSignIn.instance.initialize(
    clientId: kIsWeb ? _webId : null,
    serverClientId: kIsWeb ? null : _webId,
  );

  static bool get configured {
    try {
      return _webId.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<void> initialize() => _initialized;
  static Future<void> purgeLegacy() async {
    final entries = await SecureStorage.storage.readAll();
    for (final key in entries.keys.where(
      (k) => k.startsWith('fitbit_credentials_'),
    )) {
      await SecureStorage.delete(key);
    }
  }

  // Legacy questionnaire responses are immutable. Skip their samples when
  // creating the first daily records after an upgrade.
  static Map<String, Set<DateTime>> previousTimestamps(
    FitbitQuestion question,
    String taskId,
    StudySubject subject,
  ) {
    final known = <String, Set<DateTime>>{};
    for (final entry in subject.progress) {
      if (entry.isWearableImport ||
          entry.subjectId != subject.id ||
          entry.taskId != taskId ||
          entry.resultType != 'QuestionnaireState') {
        continue;
      }
      final state = entry.result.result;
      if (state is! QuestionnaireState) continue;
      final response = state.answers[question.id]?.response;
      if (response is! List) continue;
      for (final raw in response) {
        final data = _previousReading(raw);
        if (data == null) continue;
        final time = data.time.toUtc();
        (known[data.type] ??= {}).add(time);
      }
    }

    return known;
  }

  // Answer.fromJson converts older lists of JSON objects to Dart map strings.
  static ({String type, DateTime time})? _previousReading(Object? input) {
    if (input is FitbitData) {
      return (type: input.type, time: fitbitTimestamp(input));
    }
    var raw = input;
    if (input is String) {
      if (input.startsWith('{"')) {
        try {
          raw = jsonDecode(input);
        } on FormatException {
          return null;
        }
      } else if (input.startsWith('{') && input.endsWith('}')) {
        final map = <String, String>{};
        for (final field in input.substring(1, input.length - 1).split(',')) {
          final colon = field.indexOf(':');
          if (colon > 0) {
            map[field.substring(0, colon).trim()] = field
                .substring(colon + 1)
                .trim();
          }
        }
        raw = map;
      }
    }
    if (raw is! Map) return null;
    final type = raw['type'];
    final timestamp = raw[type == 'sleep' ? 'entryDateTime' : 'dateTime'];
    if (type is! String || timestamp is! String) return null;
    final time = DateTime.tryParse(timestamp);
    return time == null ? null : (type: type, time: time);
  }
}
