import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/screens/study/tasks/observation/questionnaire_task_widget.dart';
import 'package:studyu_app/screens/study/tasks/task_screen.dart';
import 'package:studyu_core/core.dart';

void main() {
  testWidgets('rebuild keeps the questionnaire state', (tester) async {
    final task = QuestionnaireTask.withId()..title = 'Survey';
    final study = Study('study', 'user')
      ..status = StudyStatus.running
      ..interventions = [
        Intervention('a', 'A'),
        Intervention('b', 'B'),
      ]
      ..observations = [task];
    final subject = StudySubject.fromStudy(study, 'user', ['a', 'b'], null);
    final appState = AppState()..activeSubject = subject;
    final taskInstance = TaskInstance(
      task,
      task.schedule.completionPeriods.first.id,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: appState,
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          locale: const Locale('en'),
          home: TaskScreen(taskInstance: taskInstance),
        ),
      ),
    );
    final stateBefore = tester.state(find.byType(QuestionnaireTaskWidget));

    appState.notifyListeners();
    await tester.pump();

    expect(
      tester.state(find.byType(QuestionnaireTaskWidget)),
      same(stateBefore),
    );
  });
}
