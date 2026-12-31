import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/widgets/questionnaire/audio_recording_question_widget.dart';
import 'package:studyu_app/widgets/questionnaire/questions/date_question_widget.dart';
import 'package:studyu_app/widgets/questionnaire/questions/fitbit_question_widget.dart';
import 'package:studyu_core/core.dart';

void main() {
  for (final inputType in [DateInputType.date, DateInputType.time]) {
    for (final action in ['OK', 'Cancel']) {
      testWidgets('$inputType picker $action after disposal is ignored', (
        tester,
      ) async {
        final answers = <Answer>[];
        final h = _Harness(
          DateQuestionWidget(
            question: DateQuestion.withId(inputType: inputType)
              ..prompt = 'Pick a value',
            onDone: answers.add,
          ),
        );
        await h.pump(tester);
        await tester.tap(
          find
              .descendant(
                of: find.byType(DateQuestionWidget),
                matching: find.byWidgetPredicate(
                  (widget) => widget is InkWell && widget.onTap != null,
                ),
              )
              .first,
        );
        await tester.pumpAndSettle();
        await h.disposeQuestion(tester);

        await tester.tap(find.text(action));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(answers, isEmpty);
      });
    }
  }

  testWidgets('failed Fitbit sync after disposal is ignored', (tester) async {
    final storage = Completer<bool>();
    var syncStarted = false;
    _mockChannel(tester, 'plugins.it_nomads.com/flutter_secure_storage', (_) {
      syncStarted = true;
      return storage.future;
    });
    final answers = <Answer>[];
    final h = _Harness(
      FitbitQuestionWidget(
        question: FitbitQuestion.withId(
          questionType: FitbitQuestion.questionType,
          types: [FitbitQuestionType.steps],
        ),
        taskId: 'task',
        onDone: answers.add,
      ),
    );
    await h.pump(tester);
    await tester.tap(find.byType(ElevatedButton));
    await _pumpUntil(tester, () => syncStarted);
    await h.disposeQuestion(tester);

    storage.complete(false);
    await _settleAsyncWork(tester);

    expect(tester.takeException(), isNull);
    expect(answers, isEmpty);
  });

  for (final disposal in ['during sync', 'before tapping Details']) {
    testWidgets('successful Fitbit sync with disposal $disposal', (
      tester,
    ) async {
      final disposeDuringSync = disposal == 'during sync';
      _mockChannel(
        tester,
        'plugins.it_nomads.com/flutter_secure_storage',
        (call) async => call.method == 'containsKey'
            ? true
            : jsonEncode({
                'userID': 'user',
                'fitbitAccessToken': '',
                'fitbitRefreshToken': '',
              }),
      );
      final gate = Completer<void>();
      final requests = <String>[];
      final server = (await tester.runAsync(
        () => HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      ))!;
      await tester.runAsync(() async {
        server.listen((request) async {
          requests.add(request.method);
          if (request.method == 'GET') await gate.future;
          request.response.persistentConnection = false;
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode(
              request.method == 'POST'
                  ? {'active': true}
                  : {
                      'activities-steps': [
                        {
                          'dateTime': DateTime.now()
                              .toIso8601String()
                              .substring(0, 10),
                        },
                      ],
                      'activities-steps-intraday': {
                        'dataset': [
                          {'time': '23:59:00', 'value': 5},
                        ],
                      },
                    },
            ),
          );
          await request.response.close();
        });
      });
      final previousOverrides = HttpOverrides.current;
      HttpOverrides.global = _LocalHttpOverrides(server.port);
      addTearDown(() async {
        HttpOverrides.global = previousOverrides;
        await tester.runAsync(() => server.close(force: true));
      });

      final answers = <Answer>[];
      final h = _Harness(
        FitbitQuestionWidget(
          question: FitbitQuestion.withId(
            questionType: FitbitQuestion.questionType,
            types: [FitbitQuestionType.steps],
          ),
          taskId: 'task',
          onDone: answers.add,
        ),
      );
      await h.pump(tester);
      await tester.tap(find.byType(ElevatedButton));
      await _pumpUntil(tester, () => requests.contains('GET'));
      if (disposeDuringSync) await h.disposeQuestion(tester);

      gate.complete();
      await _settleAsyncWork(tester);

      expect(tester.takeException(), isNull);
      expect(answers, hasLength(disposeDuringSync ? 0 : 1));
      if (disposeDuringSync) return;

      await tester.pumpAndSettle();
      await h.disposeQuestion(tester);
      await tester.tap(find.byType(SnackBarAction));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(AlertDialog), findsNothing);
    });
  }

  for (final pendingMethod in ['hasPermission', 'start', 'stop']) {
    testWidgets('audio recording stops when disposed during $pendingMethod', (
      tester,
    ) async {
      final recorder = _MockRecorder(tester, pendingMethod: pendingMethod);
      final answers = <Answer>[];
      final h = _Harness(
        AudioRecordingQuestionWidget(
          question: AudioRecordingQuestion.withId(60),
          onDone: answers.add,
        ),
      );
      await h.pump(tester);
      await tester.tap(find.byType(OutlinedButton));
      if (pendingMethod == 'stop') {
        await _pumpUntil(tester, () => recorder.calls.contains('start'));
        await _settleAsyncWork(tester);
        await tester.tap(find.byType(OutlinedButton));
      }
      await _pumpUntil(tester, () => recorder.calls.contains(pendingMethod));
      await h.disposeQuestion(tester);

      recorder.gate.complete();
      await _pumpUntil(tester, () => recorder.isDisposed);
      await _settleAsyncWork(tester);
      await tester.pump(const Duration(seconds: 2));

      expect(tester.takeException(), isNull);
      expect(answers, isEmpty);
      expect(
        recorder.calls.contains('start'),
        pendingMethod != 'hasPermission',
      );
      if (pendingMethod != 'hasPermission') {
        expect(File(recorder.path!).existsSync(), isFalse);
      }
    });
  }

  testWidgets('audio recording is deleted when disposed while recording', (
    tester,
  ) async {
    final recorder = _MockRecorder(tester);
    final answers = <Answer>[];
    final h = _Harness(
      AudioRecordingQuestionWidget(
        question: AudioRecordingQuestion.withId(60),
        onDone: answers.add,
      ),
    );
    await h.pump(tester);
    await tester.tap(find.byType(OutlinedButton));
    await _pumpUntil(tester, () => recorder.calls.contains('start'));
    await _settleAsyncWork(tester);
    expect(File(recorder.path!).existsSync(), isTrue);
    await h.disposeQuestion(tester);

    await _pumpUntil(tester, () => recorder.isDisposed);
    await _settleAsyncWork(tester);

    expect(tester.takeException(), isNull);
    expect(answers, isEmpty);
    expect(File(recorder.path!).existsSync(), isFalse);
  });

  for (final (pendingMethod, failingMethod) in [
    (null, 'dispose'),
    ('start', 'dispose'),
    ('start', 'start'),
    ('stop', 'stop'),
  ]) {
    testWidgets('audio recording is deleted when $failingMethod fails after '
        'disposal during ${pendingMethod ?? 'recording'}', (tester) async {
      final recorder = _MockRecorder(
        tester,
        pendingMethod: pendingMethod,
        failingMethod: failingMethod,
      );
      final answers = <Answer>[];
      final h = _Harness(
        AudioRecordingQuestionWidget(
          question: AudioRecordingQuestion.withId(60),
          onDone: answers.add,
        ),
      );
      await h.pump(tester);
      await tester.tap(find.byType(OutlinedButton));
      await _pumpUntil(tester, () => recorder.calls.contains('start'));
      if (pendingMethod != 'start') await _settleAsyncWork(tester);
      if (pendingMethod == 'stop') {
        await tester.tap(find.byType(OutlinedButton));
        await _pumpUntil(tester, () => recorder.calls.contains('stop'));
      }
      await h.disposeQuestion(tester);

      recorder.gate.complete();
      await _pumpUntil(tester, () => recorder.isDisposed);
      await _settleAsyncWork(tester);

      expect(tester.takeException(), isNull);
      expect(answers, isEmpty);
      expect(File(recorder.path!).existsSync(), isFalse);
    });
  }

  for (final failingMethod in ['start', 'stop']) {
    testWidgets('audio recording can be repeated after $failingMethod fails', (
      tester,
    ) async {
      final recorder = _MockRecorder(tester, failingMethod: failingMethod);
      final answers = <Answer>[];
      final h = _Harness(
        AudioRecordingQuestionWidget(
          question: AudioRecordingQuestion.withId(60),
          onDone: answers.add,
        ),
      );
      await h.pump(tester);
      await tester.tap(find.byType(OutlinedButton));
      await _settleAsyncWork(tester);
      if (failingMethod == 'stop') {
        await tester.tap(find.byType(OutlinedButton));
        await _settleAsyncWork(tester);
      }

      expect(find.text('Start recording'), findsOneWidget);
      expect(answers, isEmpty);
      final failedPath = recorder.path!;
      expect(File(failedPath).existsSync(), isFalse);
      expect(recorder.calls, contains('cancel'));

      recorder.failingMethod = null;
      await tester.tap(find.byType(OutlinedButton));
      await _settleAsyncWork(tester);
      await tester.tap(find.byType(OutlinedButton));
      await _settleAsyncWork(tester);

      expect(tester.takeException(), isNull);
      expect(answers, hasLength(1));
      expect(recorder.path, isNot(failedPath));
      expect(File(recorder.path!).existsSync(), isTrue);
    });
  }

  testWidgets('audio recording is deleted when stop returns no path', (
    tester,
  ) async {
    final recorder = _MockRecorder(
      tester,
      pendingMethod: 'stop',
      stopReturnsPath: false,
    );
    final answers = <Answer>[];
    final h = _Harness(
      AudioRecordingQuestionWidget(
        question: AudioRecordingQuestion.withId(60),
        onDone: answers.add,
      ),
    );
    await h.pump(tester);
    await tester.tap(find.byType(OutlinedButton));
    await _pumpUntil(tester, () => recorder.calls.contains('start'));
    await _settleAsyncWork(tester);
    await tester.tap(find.byType(OutlinedButton));
    await _pumpUntil(tester, () => recorder.calls.contains('stop'));
    await h.disposeQuestion(tester);

    recorder.gate.complete();
    await _pumpUntil(tester, () => recorder.isDisposed);
    await _settleAsyncWork(tester);

    expect(tester.takeException(), isNull);
    expect(answers, isEmpty);
    expect(File(recorder.path!).existsSync(), isFalse);
  });

  testWidgets('audio recording returns an answer without disposal', (
    tester,
  ) async {
    final recorder = _MockRecorder(tester);
    final answers = <Answer>[];
    final h = _Harness(
      AudioRecordingQuestionWidget(
        question: AudioRecordingQuestion.withId(60),
        onDone: answers.add,
      ),
    );
    await h.pump(tester);
    await tester.tap(find.byType(OutlinedButton));
    await _pumpUntil(tester, () => recorder.calls.contains('start'));
    await _settleAsyncWork(tester);
    await tester.tap(find.byType(OutlinedButton));
    await _settleAsyncWork(tester);

    expect(tester.takeException(), isNull);
    expect(answers, hasLength(1));
    expect(File(recorder.path!).existsSync(), isTrue);
  });
}

class _MockRecorder(
  WidgetTester tester, {
  final String? pendingMethod,
  var String? failingMethod,
  final bool stopReturnsPath = true,
}) {
  this {
    final directory = Directory.systemTemp.createTempSync('studyu-audio-');
    addTearDown(() => directory.deleteSync(recursive: true));
    _mockChannel(
      tester,
      'plugins.flutter.io/path_provider',
      (_) async => directory.path,
    );
    _mockChannel(tester, 'com.llfbandit.record/messages', (call) async {
      calls.add(call.method);
      final arguments = call.arguments as Map;
      if (call.method == 'create') {
        _mockChannel(
          tester,
          'com.llfbandit.record/events/${arguments['recorderId']}',
          (_) async => null,
        );
      }
      if (call.method == 'start') path = arguments['path'] as String;
      if (call.method == pendingMethod) await gate.future;
      if (path != null && ['start', 'stop'].contains(call.method)) {
        _isOpen = call.method == 'start';
        File(path!).writeAsBytesSync([1, 2, 3]);
      }
      if (call.method == 'dispose' && _isOpen) {
        // The native recorder finalizes an open recording when it is disposed.
        await Future<void>.delayed(const Duration(milliseconds: 20));
        File(path!).writeAsBytesSync([1, 2, 3]);
      }
      if (call.method == 'dispose') isDisposed = true;
      if (call.method == failingMethod) throw PlatformException(code: 'failed');
      return switch (call.method) {
        'hasPermission' => true,
        'stop' => stopReturnsPath ? path : null,
        _ => null,
      };
    });
  }

  final gate = Completer<void>();
  final calls = <String>[];
  String? path;
  bool isDisposed = false;
  bool _isOpen = false;
}

class _LocalHttpOverrides(final int port) extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (_, _, _) =>
            Socket.startConnect(InternetAddress.loopbackIPv4, port);
}

void _mockChannel(
  WidgetTester tester,
  String name,
  Future<Object?> Function(MethodCall call) handler,
) {
  final channel = MethodChannel(name);
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, handler);
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 100 && !condition(); i++) {
    await _flushAsyncWork(tester);
  }
  expect(condition(), isTrue);
}

Future<void> _settleAsyncWork(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await _flushAsyncWork(tester);
  }
}

Future<void> _flushAsyncWork(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 5)),
  );
  await tester.pump(const Duration(milliseconds: 1));
}

class _Harness(final Widget question) {
  final _visible = ValueNotifier(true);

  Future<void> pump(WidgetTester tester) async {
    final study = Study('study', 'owner')
      ..fitbitCredentials = StudyFitbitCredentials(
        'study',
        FitbitAuthCredentials(clientId: 'id', clientSecret: ''),
      );
    final appState = AppState()
      ..activeSubject = StudySubject.fromStudy(study, 'user', [], null);
    addTearDown(appState.dispose);
    addTearDown(_visible.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: appState,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: _visible,
              builder: (_, visible, _) =>
                  visible ? question : const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> disposeQuestion(WidgetTester tester) async {
    _visible.value = false;
    await tester.pump();
    expect(find.byWidget(question), findsNothing);
  }
}
