import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studyu_app/util/google_health.dart';
import 'package:studyu_app/wearables/provider.dart';
import 'package:studyu_app/wearables/sync.dart';
import 'package:studyu_core/core.dart';

void main() {
  const google = WearableIntegration.googleHealth;
  const local = WearableIntegration.local;
  const fitbit = WearableDevice.fitbit;
  const pixel = WearableDevice.pixelWatch;
  const apple = WearableDevice.appleWatch;
  final start = DateTime.utc(2026);
  final now = DateTime.utc(2026, 2);
  test('Google eligibility and Fitbit-only are independent', () {
    const policy = WearableConfig(devices: {fitbit});
    expect(policy.accepts(google, fitbit), isTrue);
    expect(policy.accepts(local, fitbit), isTrue);
    expect(policy.accepts(google, pixel), isFalse);
    expect(policy.accepts(local, null), isFalse);
    expect(const WearableConfig().accepts(google, pixel), isTrue);
    expect(const WearableConfig().accepts(google, apple), isFalse);
    expect(const WearableConfig(devices: {apple}).offers(google), isFalse);
  });
  test('changing integration removes stale selections without widening eligibility', () {
    const config = WearableConfig(devices: {apple, fitbit});
    final next = config.change(method: google);
    expect(next.devices, {fitbit});
    expect(next.lockSource, isTrue);
    expect(next.allowManual, isFalse);
    expect(WearableConfig.fromJson(next.toJson()).toJson(), next.toJson());
    expect(
      () => config.change(method: google, selected: {apple}),
      throwsArgumentError,
    );
    expect(
      () => WearableConfig.fromJson({
        ...next.toJson(),
        'devices': ['appleWatch'],
      }),
      throwsFormatException,
    );
  });
  test('source lock rejects switching or resetting a linked provider', () {
    const config = WearableConfig();
    expect(config.canLink(google, local, change: false), isFalse);
    expect(config.canLink(google, google, change: true), isFalse);
    expect(config.canLink(google, google, change: false), isTrue);
    expect(
      config.change(lock: false).canLink(google, local, change: true),
      isTrue,
    );
  });
  test('device metadata takes precedence over shared ecosystem branding', () {
    expect(classifyDevice('Fitbit Pixel Watch 3'), pixel);
    expect(classifyDevice('Fitbit Charge 6'), fitbit);
    expect(classifyDevice('Apple Watch'), apple);
    expect(classifyDevice(''), isNull);
    expect(classifyDevice('Google'), isNull);
  });
  test('no automatic metrics until a wearable question is configured', () {
    final study = Study('study', 'user');
    expect(study.metrics, isEmpty);
    expect(study.wearablePolicy.integration, google);
    final task = QuestionnaireTask()..id = 'daily';
    task.questions.questions.add(
      FitbitQuestion(types: [FitbitQuestionType.steps])..id = 'steps',
    );
    study.observations.add(task);
    expect(study.metrics, {FitbitQuestionType.steps});
  });
  test('late linking and weekly history start at enrollment', () {
    expect(importStart(start, null, null, now, full: false), start);
    expect(importStart(start, now, start, now, full: false), start);
    expect(importStart(start, now, now, now, full: true), start);
  });
  test('missed runs retry the previous window with a three day overlap', () {
    final last = now.subtract(const Duration(days: 2));
    expect(
      importStart(start, last, last, now, full: false),
      last.subtract(const Duration(days: 3)),
    );
    expect(importStart(last, last, last, now, full: false), last);
  });
  test('corrections replace matching minutes and preserve other metrics', () {
    final first = FitbitStepData(2, start);
    final correction = FitbitStepData(5, start.toLocal());
    final heart = FitbitHeartData(70, start);
    final result = mergeReadings([first, heart], [correction, correction]);
    expect(result, unorderedEquals([correction, heart]));
  });
  test(
    'sleep uses the stage start and preserves origin through progress JSON',
    () {
      final sleep = FitbitSleepData('deep', start, now)
        ..origin = {'source': 'model'}
        ..endTime = start.add(const Duration(minutes: 15));
      final next = FitbitSleepData('wake', sleep.endTime!, now);
      final data = mergeReadings([sleep], [sleep, next]);
      expect(data, hasLength(2));
      final state = QuestionnaireState()
        ..answers['q'] = Answer<List<FitbitData>>('q', now)
        ..answers['q']!.response = data;
      final row = SubjectProgress(
        subjectId: 's',
        interventionId: 'i',
        taskId: 'daily',
        resultType: 'QuestionnaireState',
        result: Result<QuestionnaireState>.app(
          type: 'QuestionnaireState',
          periodId: 'wearable:1',
          result: state,
        ),
      )..completedAt = start;
      final copy = SubjectProgress.fromJson(
        jsonDecode(jsonEncode(row)) as Map<String, dynamic>,
      );
      final restored = copy.result.result as QuestionnaireState;
      final item = FitbitData.fromJson(
        (restored.answers['q']!.response as List).first as Map<String, dynamic>,
      );
      expect(item.origin, sleep.origin);
      expect(item.endTime, sleep.endTime);
      final subject = StudySubject('s', 'study', 'u', [])..progress = [copy];
      expect(subject.resultsFor('daily'), isEmpty);
    },
  );
  test('restricted Google reads include device provenance and reject manual entries', () async {
    final api = GoogleHealth(
      MockClient((request) async {
        expect(request.url.path, endsWith('/steps/dataPoints'));
        expect(
          request.url.queryParameters['dataSourceFamily'],
          endsWith('google-wearables'),
        );
        expect(
          request.url.queryParameters['filter'],
          contains('steps.interval.start_time'),
        );
        return http.Response(
          jsonEncode({
            'dataPoints': [
              for (final method in ['MANUAL', 'PASSIVELY_MEASURED'])
                {
                  'dataSource': {
                    'recordingMethod': method,
                    'device': {
                      'manufacturer': 'Fitbit',
                      'displayName': 'Charge 6',
                    },
                  },
                  'steps': {
                    'count': '12',
                    'interval': {
                      'startTime': '2026-01-01T00:00:00Z',
                      'endTime': '2026-01-01T00:01:00Z',
                    },
                  },
                },
            ],
          }),
          200,
        );
      }),
      'test',
    );
    final result = await api.readDeviceRecords(
      FitbitQuestionType.steps,
      start,
      start.add(const Duration(days: 1)),
    );
    expect(result.single.origin!['source'], 'Fitbit Charge 6');
    expect((result.single as FitbitStepData).value, 12);
  });
}
