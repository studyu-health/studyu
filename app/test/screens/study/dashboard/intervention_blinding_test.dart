import 'package:flutter/material.dart';
import 'package:flutter_material_design_icons/flutter_material_design_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/screens/study/dashboard/task_overview_tab/progress_row.dart';
import 'package:studyu_app/screens/study/onboarding/journey_overview.dart';
import 'package:studyu_core/core.dart';

void main() {
  late StudySubject subject;
  setUp(() {
    final study = Study('study', 'owner')
      ..interventions = [
        Intervention('a', 'Coffee')..icon = 'coffee',
        Intervention('b', 'Tea')..icon = 'leaf',
      ]
      ..schedule.blindInterventions = true
      ..schedule.includeBaseline = false;
    subject = StudySubject('subject', study.id, 'user', ['a', 'b'])
      ..study = study
      ..startedAt = DateTime.now();
  });

  Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );

  testWidgets('onboarding masks every phase including baseline', (
    tester,
  ) async {
    for (final sequence in PhaseSequence.values) {
      subject.study.schedule
        ..includeBaseline = true
        ..sequence = sequence
        ..sequenceCustom = 'AAB';
      await show(tester, Timeline(subject: subject));
      final count = sequence == PhaseSequence.customized ? 7 : 5;
      expect(find.byIcon(MdiIcons.help), findsNWidgets(count));
      expect(find.text('Phase 1'), findsOneWidget);
      expect(find.text('Phase $count'), findsOneWidget);
      expect(find.byIcon(MdiIcons.flagCheckered), findsOneWidget);
      expect(find.text('Baseline'), findsNothing);
      expect(find.text('Coffee'), findsNothing);
      expect(find.text('Tea'), findsNothing);
    }
    subject.study.schedule.blindInterventions = false;
    await show(tester, Timeline(subject: subject));
    expect(find.text('Baseline'), findsOneWidget);
    expect(find.text('Coffee'), findsNWidgets(4));
    expect(find.text('Tea'), findsNWidgets(2));
  });

  testWidgets('reveals a long phase on time without replacing the row', (
    tester,
  ) async {
    final start = tester.binding.clock.now();
    subject.startedAt = start;
    subject.study.schedule.phaseDuration = 28;
    await show(
      tester,
      ProgressRow(subject: subject, now: tester.binding.clock.now),
    );
    await tester.pump(const Duration(days: 24));
    await tester.pump(const Duration(days: 4) - const Duration(seconds: 1));
    expect(find.byIcon(MdiIcons.help), findsNWidgets(3));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byIcon(MdiIcons.help), findsNWidgets(2));
    await tester.tap(find.byIcon(MdiIcons.leaf));
    await tester.pumpAndSettle();
    expect(find.text('Tea'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 28));
    expect(tester.takeException(), isNull);
  });

  testWidgets('only past and current assignments open as phases advance', (
    tester,
  ) async {
    await show(tester, ProgressRow(subject: subject));
    expect(find.byIcon(MdiIcons.help), findsNWidgets(3));
    expect(find.byIcon(MdiIcons.leaf), findsNothing);
    expect(find.bySemanticsLabel('Phase 2'), findsOneWidget);
    final future = tester.widget<InterventionSegment>(
      find.byType(InterventionSegment).at(1),
    );
    expect(future.percentCompleted, 0);
    expect(future.percentMissed, 0);
    final buttons = find.byType(RawMaterialButton);
    expect(tester.widget<RawMaterialButton>(buttons.at(1)).onPressed, isNull);
    await tester.tap(buttons.at(1));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);

    subject.startedAt = DateTime.now().subtract(const Duration(days: 7));
    await show(tester, ProgressRow(subject: subject));
    expect(find.byIcon(MdiIcons.help), findsNWidgets(2));
    expect(find.byIcon(MdiIcons.leaf), findsOneWidget);
    expect(find.byIcon(MdiIcons.coffee), findsOneWidget);
    for (final entry in ['Coffee', 'Tea'].asMap().entries) {
      await tester.tap(buttons.at(entry.key));
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget);
      Navigator.pop(tester.element(find.byType(AlertDialog)));
      await tester.pumpAndSettle();
    }

    subject.study.schedule.blindInterventions = false;
    await show(tester, ProgressRow(subject: subject));
    expect(find.byIcon(MdiIcons.help), findsNothing);
    await tester.tap(buttons.last);
    await tester.pumpAndSettle();
    expect(find.text('Tea'), findsOneWidget);
  });
}
