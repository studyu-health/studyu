import 'dart:async';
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

  testWidgets('Fitbit sync result after disposal is ignored', (tester) async {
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

  for (final pendingMethod in ['hasPermission', 'start']) {
    testWidgets('audio recording stops when disposed during $pendingMethod', (
      tester,
    ) async {
      final directory = Directory.systemTemp.createTempSync('studyu-audio-');
      addTearDown(() => directory.deleteSync(recursive: true));
      _mockChannel(
        tester,
        'plugins.flutter.io/path_provider',
        (_) async => directory.path,
      );
      final gate = Completer<void>();
      final calls = <String>[];
      _mockChannel(tester, 'com.llfbandit.record/messages', (call) async {
        calls.add(call.method);
        if (call.method == 'create') {
          final recorderId = (call.arguments as Map)['recorderId'];
          _mockChannel(
            tester,
            'com.llfbandit.record/events/$recorderId',
            (_) async => null,
          );
        }
        if (call.method == pendingMethod) await gate.future;
        return call.method == 'hasPermission' ? true : null;
      });
      final h = _Harness(
        AudioRecordingQuestionWidget(
          question: AudioRecordingQuestion.withId(60),
          onDone: (_) {},
        ),
      );
      await h.pump(tester);
      await tester.tap(find.byType(OutlinedButton));
      await _pumpUntil(tester, () => calls.contains(pendingMethod));
      await h.disposeQuestion(tester);

      gate.complete();
      await _pumpUntil(tester, () => calls.contains('dispose'));
      await _settleAsyncWork(tester);
      await tester.pump(const Duration(seconds: 2));

      expect(tester.takeException(), isNull);
      expect(calls.contains('start'), pendingMethod == 'start');
    });
  }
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
  await tester.pump();
}

class _Harness(final Widget question) {
  final _visible = ValueNotifier(true);

  Future<void> pump(WidgetTester tester) async {
    final study = Study('study', 'owner')
      ..fitbitCredentials = StudyFitbitCredentials(
        'study',
        FitbitAuthCredentials(clientId: 'id', clientSecret: 'secret'),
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
