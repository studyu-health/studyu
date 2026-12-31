import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studyu_core/core.dart';
import 'package:supabase/supabase.dart';
import 'package:test/test.dart';

void main() {
  test('setStartDateBackBy shifts local dates without a backend', () async {
    final subject = StudySubject('subject', 'study', 'user', ['a', 'b'])
      ..startedAt = DateTime.utc(2026, 5, 2);
    final progress =
        SubjectProgress(
            subjectId: subject.id,
            interventionId: 'a',
            taskId: 'task',
            resultType: 'bool',
            result: Result<bool>.app(
              type: 'bool',
              periodId: 'period',
              result: true,
            ),
          )
          ..startedAt = DateTime.utc(2026, 5, 3, 10)
          ..completedAt = DateTime.utc(2026, 5, 3, 11);
    subject.progress.add(progress);

    await subject.setStartDateBackBy(days: 2, persist: false);

    expect(subject.startedAt, DateTime.utc(2026, 4, 30));
    expect(subject.progress.single.startedAt, DateTime.utc(2026, 5, 1, 10));
    expect(subject.progress.single.completedAt, DateTime.utc(2026, 5, 1, 11));
  });

  test('setStartDateBackBy reports a failed start date update', () async {
    const url = 'https://example.supabase.co';
    final methods = <String>[];
    setEnv(
      url,
      'test',
      supabaseClient: SupabaseClient(
        url,
        'test',
        httpClient: MockClient((request) async {
          methods.add(request.method);
          return request.method == 'PATCH'
              ? http.Response('{"message":"failed"}', 400, request: request)
              : http.Response('[]', 200, request: request);
        }),
      ),
    );
    final subject = StudySubject.fromStudy(
      Study.withId('owner'),
      'user',
      [],
      null,
    )..startedAt = DateTime.utc(2026, 5, 2);

    await expectLater(
      subject.setStartDateBackBy(days: 1),
      throwsA(isA<PostgrestException>()),
    );

    expect(methods, contains('PATCH'));
  });
}
