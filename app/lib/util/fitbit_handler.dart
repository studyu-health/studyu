import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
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

  // Remove credentials from installations that used the retired Fitbit API.
  static Future<void> deleteFitbitCredentials(String studyKey) async {
    final key = 'fitbit_credentials_$studyKey';
    if (await SecureStorage.containsKey(key)) await SecureStorage.delete(key);
  }

  static Future<List<FitbitData>> syncFitbitData(
    FitbitQuestion question,
    String taskId,
    StudySubject subject,
  ) async {
    final scopes = googleHealthScopes(question.types);
    if (scopes.isEmpty || _webId.isEmpty) throw FitbitFailure.configuration;
    final signIn = GoogleSignIn.instance;
    try {
      await _initialized;
      // Do not silently link the last participant's account on a shared device.
      final auth = kIsWeb
          ? signIn.authorizationClient
          : (await signIn.authenticate(scopeHint: scopes)).authorizationClient;
      final grant =
          await auth.authorizationForScopes(scopes) ??
          await auth.authorizeScopes(scopes);
      final client = http.Client();
      try {
        return await readQuestion(
          GoogleHealth(client, grant.accessToken),
          question,
          taskId,
          subject,
          DateTime.now(),
        );
      } on FitbitFailure catch (failure) {
        if (!kIsWeb && failure == FitbitFailure.authorization) {
          await auth.clearAuthorizationToken(accessToken: grant.accessToken);
        }
        rethrow;
      } finally {
        client.close();
        if (kIsWeb) {
          await auth.clearAuthorizationToken(accessToken: grant.accessToken);
        }
      }
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.clientConfigurationError) {
        throw FitbitFailure.configuration;
      }
      throw FitbitFailure.authorization;
    }
  }

  @visibleForTesting
  static Future<List<FitbitData>> readQuestion(
    GoogleHealth api,
    FitbitQuestion question,
    String taskId,
    StudySubject subject,
    DateTime now,
  ) async {
    final end = now.toUtc().copyWith(second: 0, millisecond: 0, microsecond: 0);
    final today = DateTime(now.year, now.month, now.day).toUtc();
    final known = <String, Set<DateTime>>{};
    for (final entry in subject.progress) {
      if (entry.subjectId != subject.id ||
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
        if (time.isBefore(end)) (known[data.type] ??= {}).add(time);
      }
    }

    final result = <FitbitData>[];
    for (final type in question.types.toSet()) {
      final seen = known[type.name] ?? <DateTime>{};
      // Read the last sync day again to include late device uploads.
      final latest = seen.isEmpty
          ? now
          : seen.reduce((a, b) => a.isAfter(b) ? a : b).toLocal();
      var start = seen.isEmpty
          ? today
          : DateTime(latest.year, latest.month, latest.day).toUtc();
      final enrolled = subject.startedAt?.toUtc();
      if (enrolled != null && enrolled.isAfter(start)) start = enrolled;
      final data = await api.read(type, start, end);
      for (final item in data) {
        final time = fitbitTimestamp(item).toUtc();
        if (!time.isBefore(start) && time.isBefore(end) && seen.add(time)) {
          result.add(item);
        }
      }
    }
    return result
      ..sort((a, b) => fitbitTimestamp(a).compareTo(fitbitTimestamp(b)));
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
