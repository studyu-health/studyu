import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_designer_v2/common_views/form_table_layout.dart';
import 'package:studyu_designer_v2/features/design/interventions/study_schedule_form_controller_mixin.dart';
import 'package:studyu_designer_v2/features/design/interventions/study_schedule_form_data.dart';
import 'package:studyu_designer_v2/features/design/interventions/study_schedule_form_view.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  testWidgets('Blind interventions persists when the schedule reopens', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 1600);
    addTearDown(tester.view.reset);
    final controls = _StudyScheduleTestControls();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StudyScheduleFormView(formViewModel: controls)),
      ),
    );
    expect(find.text('Blind interventions'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    final label = find.text(tr.blind_interventions_label);
    await tester.tap(label, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(controls.blindInterventionsControl.value, isTrue);
    expect(controls.blindInterventionsControl.dirty, isTrue);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    await tester.tap(label, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    final saved = controls.buildStudyScheduleFormData().toStudySchedule();
    final reopened = _StudyScheduleTestControls()
      ..setStudyScheduleControlsFrom(
        StudyScheduleFormData.fromDomainModel(saved),
      );
    expect(reopened.studyScheduleControls['blindInterventions']!.value, isTrue);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(controls.buildStudyScheduleFormData().blindInterventions, isFalse);
    controls.blindInterventionsControl.markAsDisabled();
    await tester.pumpAndSettle();
    await tester.tap(label, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(controls.blindInterventionsControl.value, isFalse);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
  });

  testWidgets('blinding updates the latest form after adding an intervention', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 1600);
    addTearDown(tester.view.reset);

    Future<void> showSchedule(_StudyScheduleTestControls controls) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StudyScheduleFormView(formViewModel: controls),
            ),
          ),
        );

    final first = _StudyScheduleTestControls();
    final second = _StudyScheduleTestControls();
    await showSchedule(first);
    await showSchedule(second);
    await tester.tap(find.text(tr.blind_interventions_label));
    await tester.pumpAndSettle();

    expect(second.blindInterventionsControl.value, isTrue);
    expect(first.blindInterventionsControl.value, isFalse);
  });

  testWidgets('number of cycles uses a dropdown from 1 to 9', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 1600);
    addTearDown(tester.view.reset);

    final controls = _StudyScheduleTestControls();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StudyScheduleFormView(formViewModel: controls),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);

    final cyclesDropdown = find.byType(DropdownButtonFormField<int>);
    expect(cyclesDropdown, findsOneWidget);
    expect(tester.getSize(cyclesDropdown).width, 70);
    expect(tester.getSize(cyclesDropdown).height, greaterThanOrEqualTo(48));

    await tester.tap(cyclesDropdown);
    await tester.pumpAndSettle();

    expect(
      tester
          .widgetList<DropdownMenuItem<int>>(find.byType(DropdownMenuItem<int>))
          .map((item) => item.value)
          .toSet(),
      {1, 2, 3, 4, 5, 6, 7, 8, 9},
    );

    await tester.tap(find.text('9').last);
    await tester.pumpAndSettle();

    expect(controls.numCyclesControl.value, 9);
  });

  testWidgets('schedule controls are labelled, tappable and not table cells', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 1600);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StudyScheduleFormView(
              formViewModel: _StudyScheduleTestControls(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final root = tester.getSemantics(find.byType(FormTableLayout));
    for (final label in [
      tr.form_field_crossover_schedule_sequence,
      tr.form_field_crossover_schedule_phase_length,
      tr.form_field_crossover_schedule_num_cycles,
      tr.form_field_crossover_schedule_include_baseline,
    ]) {
      final labelled = _nodesContainingLabel(root, label);
      expect(labelled, isNotEmpty, reason: 'no semantics node "$label"');
      expect(
        labelled.any(
          (node) => node.role != SemanticsRole.cell && _subtreeHasTap(node),
        ),
        isTrue,
        reason: '"$label" has no tappable node that is not a table cell',
      );
    }

    semantics.dispose();
  });
}

List<SemanticsNode> _nodesContainingLabel(SemanticsNode node, String label) {
  final matches = <SemanticsNode>[];
  if (node.getSemanticsData().label.contains(label)) matches.add(node);
  node.visitChildren((child) {
    matches.addAll(_nodesContainingLabel(child, label));
    return true;
  });
  return matches;
}

bool _subtreeHasTap(SemanticsNode node) {
  if (node.getSemanticsData().hasAction(SemanticsAction.tap)) return true;
  var found = false;
  node.visitChildren((child) {
    found = _subtreeHasTap(child);
    return !found;
  });
  return found;
}

class _StudyScheduleTestControls() with StudyScheduleControls;
