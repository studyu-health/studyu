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

  testWidgets('timeline dates start at the real study start', (tester) async {
    // No common time zone changes its UTC offset in this range, so the dates
    // do not depend on the time zone of the test machine.
    final today = DateTime(2026, 1, 9, 15, 30);
    List<DateTime> dates() => tester
        .widgetList<InterventionTile>(find.byType(InterventionTile))
        .map((tile) => tile.date)
        .toList();

    await show(tester, Timeline(subject: subject, now: () => today));
    expect(dates().first, DateTime(2026, 1, 10));
    expect(dates()[1], DateTime(2026, 1, 17));
    expect(dates().last, DateTime(2026, 1, 10 + subject.study.schedule.length));

    await show(
      tester,
      Timeline(subject: subject, isPreview: true, now: () => today),
    );
    expect(dates().first, today);
  });

  testWidgets('phase and result dates cross the autumn clock change', (
    tester,
  ) async {
    // Run with TZ=Europe/Berlin to cross the UTC offset change on 25 October.
    final today = DateTime(2026, 10, 23);
    await show(tester, Timeline(subject: subject, now: () => today));
    final tiles = tester.widgetList<InterventionTile>(
      find.byType(InterventionTile),
    );
    expect(tiles.elementAt(1).date, DateTime(2026, 10, 31));
    expect(
      tiles.last.date,
      DateTime(2026, 10, 24 + subject.study.schedule.length),
    );
  });

  testWidgets('dashboard row reveals a custom sequence by phase index', (
    tester,
  ) async {
    subject.study.schedule
      ..includeBaseline = true
      ..sequence = PhaseSequence.customized
      ..sequenceCustom = 'AAB';
    final duration = subject.study.schedule.phaseDuration;
    final phases = subject.getInterventionsInOrder().length;
    expect(phases, 7);
    final buttons = find.byType(RawMaterialButton);

    Future<void> showPhase(int phase) {
      subject.startedAt = DateTime.now().subtract(
        Duration(days: phase * duration),
      );
      return show(tester, ProgressRow(subject: subject));
    }

    // Day one: only the baseline is visible.
    await showPhase(0);
    expect(find.byIcon(MdiIcons.help), findsNWidgets(phases - 1));
    expect(find.byIcon(MdiIcons.coffee), findsNothing);
    expect(tester.widget<RawMaterialButton>(buttons.at(1)).onPressed, isNull);

    // Phase 4 is the first B. The repeated A phases before it are visible.
    await showPhase(3);
    expect(find.byIcon(MdiIcons.help), findsNWidgets(phases - 4));
    expect(find.byIcon(MdiIcons.coffee), findsNWidgets(2));
    expect(find.byIcon(MdiIcons.leaf), findsOneWidget);
    expect(tester.widget<RawMaterialButton>(buttons.at(4)).onPressed, isNull);
    await tester.tap(buttons.at(3));
    await tester.pumpAndSettle();
    expect(find.text('Tea'), findsOneWidget);
    Navigator.pop(tester.element(find.byType(AlertDialog)));
    await tester.pumpAndSettle();

    // Last phase: no phase is hidden.
    await showPhase(phases - 1);
    expect(find.byIcon(MdiIcons.help), findsNothing);
    expect(find.byIcon(MdiIcons.coffee), findsNWidgets(4));
    expect(find.byIcon(MdiIcons.leaf), findsNWidgets(2));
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
