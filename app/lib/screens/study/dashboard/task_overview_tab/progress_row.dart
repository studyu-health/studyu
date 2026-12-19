import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_material_design_icons/flutter_material_design_icons.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/util/intervention.dart';
import 'package:studyu_app/widgets/intervention_card.dart';
import 'package:studyu_core/core.dart';

class const ProgressRow({
  super.key,
  final StudySubject? subject,
  final DateTime Function() now = DateTime.now,
}) extends StatefulWidget {
  @override
  State<ProgressRow> createState() => _ProgressRowState();
}

class _ProgressRowState() extends State<ProgressRow> {
  Timer? _phaseTimer;

  @override
  void initState() {
    super.initState();
    _schedulePhaseRefresh();
  }

  @override
  void didUpdateWidget(ProgressRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _schedulePhaseRefresh();
  }

  void _schedulePhaseRefresh() {
    _phaseTimer?.cancel();
    final subject = widget.subject!;
    final schedule = subject.study.schedule;
    if (!schedule.blindInterventions) return;
    final now = widget.now();
    final next = subject.getInterventionIndexForDate(now) + 1;
    if (next >= schedule.numberOfPhases) return;
    final delay = subject.startOfPhase(next).difference(now);
    // Browser timers cannot represent delays longer than about 24.8 days.
    const maxDelay = Duration(days: 24);
    _phaseTimer = Timer(delay > maxDelay ? maxDelay : delay, () {
      setState(() {});
      _schedulePhaseRefresh();
    });
  }

  @override
  void dispose() {
    _phaseTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final now = widget.now();
    final currentPhase = widget.subject!.getInterventionIndexForDate(now);
    final schedule = widget.subject!.study.schedule;

    return Padding(
      padding: const EdgeInsets.all(8),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(MdiIcons.run, size: 30),
              const SizedBox(width: 8),
              ...intersperseIndexed(
                (index) => Expanded(
                  child: Divider(
                    indent: 5,
                    endIndent: 5,
                    thickness: 3,
                    color: currentPhase > index
                        ? theme.primaryColor
                        : theme.disabledColor,
                  ),
                ),
                widget.subject!.getInterventionsInOrder().asMap().entries.map((
                  entry,
                ) {
                  final isFuture = currentPhase < entry.key;
                  final hidden = schedule.blindInterventions && isFuture;
                  return InterventionSegment(
                    intervention: entry.value,
                    hiddenLabel: hidden
                        ? AppLocalizations.of(context)!
                              .journey_phase_number(entry.key + 1)
                        : null,
                    isCurrent: currentPhase == entry.key,
                    isFuture: isFuture,
                    phaseDuration: schedule.phaseDuration,
                    percentCompleted: hidden
                        ? 0
                        : widget.subject!.percentCompletedForPhase(entry.key),
                    percentMissed: hidden
                        ? 0
                        : widget.subject!.percentMissedForPhase(entry.key, now),
                  );
                }),
              ),
              const SizedBox(width: 8),
              const Icon(MdiIcons.flagCheckered, size: 30),
            ],
          ),
        ],
      ),
    );
  }
}

class const InterventionSegment({
  required final Intervention intervention,
  required final String? hiddenLabel,
  required final double percentCompleted,
  required final double percentMissed,
  required final bool isCurrent,
  required final bool isFuture,
  required final int phaseDuration,
  super.key,
}) extends StatelessWidget {
  List<Widget> buildSeparators(int nbSeparators) {
    final sep = <Widget>[];
    for (var i = 0; i < nbSeparators; i++) {
      sep.add(
        Transform.rotate(
          angle: i * 1 / nbSeparators * 2 * pi,
          child: SizedBox(
            width: 2,
            height: 40,
            child: Column(
              children: <Widget>[
                Container(width: 8, height: 10, color: Colors.white),
              ],
            ),
          ),
        ),
      );
    }
    return sep;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isFuture
        ? Colors.grey
        : (isCurrent ? theme.colorScheme.secondary : theme.primaryColor);

    final emptyColor = Color.alphaBlend(theme.dividerColor, Colors.white);
    final activeColor = Color.alphaBlend(
      theme.colorScheme.secondary,
      Colors.white,
    );
    final completedColor = Color.alphaBlend(theme.primaryColor, Colors.white);

    return Expanded(
      child: Stack(
        alignment: Alignment.center,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: CircularProgressIndicator(
              value: 1,
              valueColor: AlwaysStoppedAnimation<Color>(emptyColor),
            ),
          ),
          if (isCurrent)
            AspectRatio(
              aspectRatio: 1,
              child: CircularProgressIndicator(
                value: percentMissed + percentCompleted + (1 / phaseDuration),
                valueColor: AlwaysStoppedAnimation<Color>(activeColor),
              ),
            ),
          AspectRatio(
            aspectRatio: 1,
            child: CircularProgressIndicator(
              value: percentMissed + percentCompleted,
              valueColor: AlwaysStoppedAnimation<Color>(emptyColor),
            ),
          ),
          AspectRatio(
            aspectRatio: 1,
            child: CircularProgressIndicator(
              value: percentCompleted,
              valueColor: AlwaysStoppedAnimation<Color>(completedColor),
            ),
          ),
          Stack(children: buildSeparators(phaseDuration)),
          RawMaterialButton(
            onPressed: hiddenLabel != null
                ? null
                : () {
                    showDialog(
                      context: context,
                      builder: (context) => AlertDialog(
                        contentPadding: EdgeInsets.zero,
                        content: InterventionCard(intervention),
                      ),
                    );
                  },
            elevation: 0,
            fillColor: color,
            shape: const CircleBorder(
              side: BorderSide(color: Colors.white, width: 2),
            ),
            child: hiddenLabel == null
                ? interventionIcon(intervention)
                : Icon(
                    MdiIcons.help,
                    color: Colors.white,
                    semanticLabel: hiddenLabel,
                  ),
          ),
        ],
      ),
    );
  }
}

Iterable<T> intersperseIndexed<T>(
  T Function(int) generator,
  Iterable<T> iterable,
) sync* {
  final iterator = iterable.iterator;
  var index = 0;
  if (iterator.moveNext()) {
    yield iterator.current;
    while (iterator.moveNext()) {
      yield generator(index++);
      yield iterator.current;
    }
  }
}
