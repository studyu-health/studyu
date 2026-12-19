import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studyu_app/util/fitbit_handler.dart';
import 'package:studyu_app/util/google_health.dart';
import 'package:studyu_core/core.dart';

void main() {
  const steps = FitbitQuestionType.steps;
  const heart = FitbitQuestionType.heartrate;
  const sleep = FitbitQuestionType.sleep;
  final today = DateTime(2026, 12, 15);
  final now = DateTime(2026, 12, 15, 11, 40, 35);
  String stamp(DateTime date) => date.toUtc().toIso8601String();
  final question = FitbitQuestion(types: [steps])..id = 'question';
  late StudySubject subject;
  setUp(() => subject = StudySubject('subject', 'study', 'user', []));

  GoogleHealth api(http.Response Function(http.Request) respond) {
    final client = MockClient((request) async {
      expect(request.url.host, 'health.googleapis.com');
      expect(request.headers['Authorization'], 'Bearer test');
      expect(request.url.toString(), isNot(contains('Bearer')));
      return respond(request);
    });
    addTearDown(client.close);
    return GoogleHealth(client, 'test');
  }

  Map<String, dynamic> body(http.Request request) =>
      jsonDecode(request.body) as Map<String, dynamic>;

  http.Response ok(Map<String, dynamic> data) =>
      http.Response(jsonEncode(data), 200);

  Map<String, dynamic> step(DateTime time) => {
    'startTime': stamp(time),
    'steps': {'countSum': '13'},
  };

  Future<List<FitbitData>> readWindow(
    GoogleHealth api,
    FitbitQuestion question,
    String task,
    StudySubject subject,
    DateTime now,
  ) async {
    final end = now.toUtc().copyWith(second: 0, millisecond: 0, microsecond: 0);
    final start = subject.startedAt?.toUtc() ?? today.toUtc();
    final known = FitbitHandler.previousTimestamps(question, task, subject);
    final result = <FitbitData>[];
    for (final metric in question.types) {
      final seen = known[metric.name] ?? <DateTime>{};
      for (final item in await api.read(metric, start, end)) {
        final time = fitbitTimestamp(item).toUtc();
        if (!time.isBefore(start) && time.isBefore(end) && seen.add(time)) {
          result.add(item);
        }
      }
    }
    return result
      ..sort((a, b) => fitbitTimestamp(a).compareTo(fitbitTimestamp(b)));
  }

  void record(Answer answer, {String task = 'task'}) {
    final state = QuestionnaireState()..answers[answer.question] = answer;
    subject.progress.add(
      SubjectProgress(
        subjectId: subject.id,
        interventionId: 'intervention',
        taskId: task,
        resultType: 'QuestionnaireState',
        result: Result<QuestionnaireState>.app(
          type: 'QuestionnaireState',
          periodId: null,
          result: state,
        ),
      ),
    );
  }

  test('empty questions request no Google scopes', () {
    expect(googleHealthScopes(const []), isEmpty);
  });

  test('keeps new metrics independent and respects enrollment', () async {
    final enrollment = today.add(const Duration(hours: 8));
    subject.startedAt = enrollment.toUtc();
    final mixed = FitbitQuestion(types: [steps, heart])..id = question.id;
    record(
      Answer<List<dynamic>>(question.id, now)
        ..response = [
          FitbitStepData(5, enrollment).toJson(),
          jsonEncode(FitbitStepData(1, today)),
        ],
    );
    final source = api((request) {
      expect((body(request)['range'] as Map)['startTime'], stamp(enrollment));
      if (request.url.path.contains('heart-rate')) {
        return ok({
          'rollupDataPoints': [
            {
              'startTime': stamp(enrollment),
              'heartRate': {'beatsPerMinuteAvg': 70},
            },
          ],
        });
      }
      return ok({
        'rollupDataPoints': [step(today), step(enrollment)],
      });
    });
    final result = await readWindow(source, mixed, 'task', subject, now);
    expect(result.single, isA<FitbitHeartData>());
  });

  test('requests only the selected read scopes once', () {
    const prefix = 'https://www.googleapis.com/auth/googlehealth.';
    expect(googleHealthScopes([steps, steps]), [
      '${prefix}activity_and_fitness.readonly',
    ]);
    expect(googleHealthScopes([heart, sleep]), [
      '${prefix}health_metrics_and_measurements.readonly',
      '${prefix}sleep.readonly',
    ]);
  });

  test(
    'includes midnight and skips incomplete minutes and unworn windows',
    () async {
      final source = api((request) {
        expect(request.method, 'POST');
        expect(
          request.url.path,
          '/v4/users/me/dataTypes/steps/dataPoints:rollUp',
        );
        expect(body(request), {
          'dataSourceFamily': 'users/me/dataSourceFamilies/google-wearables',
          'range': {
            'startTime': stamp(today),
            'endTime': stamp(now.copyWith(second: 0)),
          },
          'windowSize': '60s',
        });
        return ok({
          'rollupDataPoints': [step(today), {}, step(now)],
        });
      });
      final result = await readWindow(source, question, 'task', subject, now);
      expect((result.single as FitbitStepData).value, 13);
      expect(result.single.dateTime, today.toUtc());
    },
  );

  test(
    'reads typed and restored answers and fills gaps without duplicate minutes',
    () async {
      final first = DateTime(2026, 12, 12);
      subject.startedAt = first;
      final second = first.add(const Duration(minutes: 1));
      final missed = first.add(const Duration(minutes: 2));
      record(question.constructAnswer([FitbitStepData(2, first)]));
      final saved = question.constructAnswer([FitbitStepData(4, second)]);
      record(
        Answer.fromJson(jsonDecode(jsonEncode(saved)) as Map<String, dynamic>),
      );
      record(
        question.constructAnswer([FitbitStepData(5, today)]),
        task: 'other',
      );
      record(Answer<List<String>>(question.id, now)..response = ['bad entry']);
      final source = api((request) {
        expect((body(request)['range'] as Map)['startTime'], stamp(first));
        if (body(request)['pageToken'] == null) {
          return ok({
            'nextPageToken': 'next',
            'rollupDataPoints': [step(today), step(second)],
          });
        }
        expect(body(request)['pageToken'], 'next');
        return ok({
          'rollupDataPoints': [step(first), step(missed), step(today)],
        });
      });
      final data = await readWindow(source, question, 'task', subject, now);
      expect(data.map(fitbitTimestamp), [missed.toUtc(), today.toUtc()]);
      record(question.constructAnswer(data));
      final repeated = api(
        (request) => ok({
          'rollupDataPoints': [step(today)],
        }),
      );
      expect(
        await readWindow(repeated, question, 'task', subject, now),
        isEmpty,
      );
    },
  );

  test(
    'splits heart-rate requests at 14 days and reads minute averages',
    () async {
      final start = DateTime.utc(2026, 11);
      var calls = 0;
      final source = api((request) {
        expect(request.url.path, endsWith('/heart-rate/dataPoints:rollUp'));
        final range = body(request)['range'] as Map;
        expect(
          range['startTime'],
          stamp(start.add(Duration(days: calls * 14))),
        );
        calls++;
        return ok({
          'rollupDataPoints': [
            {
              'startTime': range['startTime'],
              'heartRate': {'beatsPerMinuteAvg': 72.5},
            },
          ],
        });
      });
      final data = await source.read(
        heart,
        start,
        start.add(const Duration(days: 15)),
      );
      expect(calls, 2);
      expect(data.cast<FitbitHeartData>().map((item) => item.value), [
        72.5,
        72.5,
      ]);
    },
  );

  test(
    'filters sleep by wake time and stores stages by their own timestamps',
    () async {
      final stage = today.add(const Duration(hours: 2));
      final source = api((request) {
        expect(request.method, 'GET');
        expect(request.url.path, endsWith('/sleep/dataPoints:reconcile'));
        final params = request.url.queryParameters;
        expect(params['dataSourceFamily'], endsWith('/google-wearables'));
        expect(
          params['filter'],
          startsWith('sleep.interval.end_time >= "${stamp(today)}"'),
        );
        return ok({
          'dataPoints': [
            {
              'sleep': {
                'interval': {
                  'endTime': stamp(today.add(const Duration(hours: 7))),
                },
                'stages': [
                  {
                    'startTime': stamp(
                      today.subtract(const Duration(hours: 1)),
                    ),
                    'type': 'LIGHT',
                  },
                  {'startTime': stamp(stage), 'type': 'AWAKE'},
                ],
              },
            },
          ],
        });
      });
      final q = FitbitQuestion(types: [sleep])..id = 'sleep';
      final data = await readWindow(source, q, 'task', subject, now);
      expect((data.single as FitbitSleepData).level, 'wake');
      expect(data.single.dateTime, today);
      expect(fitbitTimestamp(data.single), stage.toUtc());
      record(q.constructAnswer(data));
      expect(await readWindow(source, q, 'task', subject, now), isEmpty);
    },
  );

  test('rejects repeated tokens and never returns partial pages', () async {
    final source = api(
      (_) => ok({
        'nextPageToken': 'again',
        'rollupDataPoints': [step(today)],
      }),
    );
    await expectLater(
      source.read(steps, today, now),
      throwsA(FitbitFailure.request),
    );
  });

  for (final status in [401, 403, 429, 500]) {
    test('handles HTTP $status without exposing the response', () async {
      final source = api((_) => http.Response('private data', status));
      await expectLater(
        source.read(steps, today, now),
        throwsA(
          status == 401 || status == 403
              ? FitbitFailure.authorization
              : FitbitFailure.request,
        ),
      );
    });
  }
}
