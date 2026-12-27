import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_core/core.dart';

class const CustomSlider({
  super.key,
  final double? value,
  final double? minValue,
  final double? maxValue,
  final int? minorTick,
  final Function(double)? onChanged,
  final Function(double)? onChangeEnd,
  final Color? activeColor,
  final Color? inactiveColor,
  final Color? minColor,
  final Color? maxColor,
  final Color? thumbColor,
  final bool isColored = false,
  final int labelValuePrecision = 2,
  final int tickValuePrecision = 1,
  final bool linearStep = true,
  final AnnotatedScaleQuestion? steps,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final numberFormat = NumberFormat(
      '0.##########',
      Localizations.localeOf(context).toLanguageTag(),
    );
    final annotations =
        steps!.annotations
            .where(
              (annotation) =>
                  annotation.annotation.trim().isNotEmpty &&
                  annotation.value >= minValue! &&
                  annotation.value <= maxValue!,
            )
            .toList()
          ..sort((a, b) => a.value.compareTo(b.value));
    final hasIntermediateLabels = annotations.any(
      (annotation) =>
          annotation.value > minValue! && annotation.value < maxValue!,
    );

    String annotationFor(double number) =>
        annotations
            .where(
              (annotation) =>
                  ((annotation.value - number) / steps!.step).abs() < 1e-9,
            )
            .map((annotation) => annotation.annotation)
            .firstOrNull ??
        '';

    String semanticValue(double number) {
      final annotation = annotationFor(number);
      final formattedNumber = numberFormat.format(number);
      return annotation.isEmpty || annotation.trim() == formattedNumber
          ? formattedNumber
          : '$formattedNumber, $annotation';
    }

    Widget endpoint(double number, TextAlign alignment) {
      final annotation = annotationFor(number);
      return Expanded(
        child: Text(
          annotation,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: alignment,
        ),
      );
    }

    final selectedAnnotation = value == null ? '' : annotationFor(value!);
    final selectedFill = thumbColor ?? theme.colorScheme.primary;
    final fillLuminance = selectedFill.computeLuminance() + 0.05;
    final selectedText =
        [
          theme.colorScheme.onPrimary,
          theme.colorScheme.onSurface,
          theme.colorScheme.surface,
        ].firstWhere((color) {
          final ratio = (color.computeLuminance() + 0.05) / fillLuminance;
          return ratio >= 4.5 || 1 / ratio >= 4.5;
        }, orElse: () => theme.colorScheme.shadow);
    final inactiveTick = theme.colorScheme.onSurfaceVariant.withValues(
      alpha: 0.38,
    );
    final divisions = ((steps!.maximum - steps!.minimum) / steps!.step).round();
    VoidCallback? selectLabel(double number) {
      final index = (number - minValue!) / (maxValue! - minValue!) * divisions;
      if (onChanged == null ||
          divisions <= 0 ||
          (index - index.round()).abs() > 1e-9) {
        return null;
      }
      return () {
        onChanged!(number);
        onChangeEnd?.call(number);
      };
    }

    final direction = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final labelStyle = theme.textTheme.bodyMedium!;
    final boldLabelStyle = labelStyle.copyWith(fontWeight: FontWeight.bold);
    final trackHeight = SliderTheme.of(context).trackHeight ?? 16;

    Size measure(
      String text,
      TextStyle style, {
      double maxWidth = double.infinity,
    }) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: MediaQuery.boldTextOf(context)
              ? style.copyWith(fontWeight: FontWeight.bold)
              : style,
        ),
        textDirection: direction,
        textScaler: textScaler,
        locale: Localizations.localeOf(context),
      )..layout(maxWidth: maxWidth);
      final size = painter.size;
      painter.dispose();
      return size;
    }

    final minNumber = numberFormat.format(minValue);
    final maxNumber = numberFormat.format(maxValue);
    final numberStyle = theme.textTheme.labelLarge!;
    final minNumberSize = measure(minNumber, numberStyle);
    final maxNumberSize = measure(maxNumber, numberStyle);
    final widestNumber = minNumberSize.width > maxNumberSize.width
        ? minNumberSize.width
        : maxNumberSize.width;
    final trackPadding = widestNumber / 2 > 24 ? widestNumber / 2 : 24.0;
    // Rounded discrete tracks inset the stop centers by half the track height.
    final stopInset = trackPadding + trackHeight / 2;

    return LayoutBuilder(
      builder: (context, constraints) {
        double position(double number) {
          final fraction = (number - minValue!) / (maxValue! - minValue!);
          final visual = direction == TextDirection.ltr
              ? fraction
              : 1 - fraction;
          return stopInset + visual * (constraints.maxWidth - 2 * stopInset);
        }

        final labels = [
          for (final annotation in annotations)
            (
              number: annotation.value.toDouble(),
              text: annotation.annotation,
              center: position(annotation.value.toDouble()),
              size: measure(annotation.annotation, boldLabelStyle),
            ),
          if (annotationFor(minValue!).isEmpty)
            (
              number: minValue!,
              text: minNumber,
              center: position(minValue!),
              size: measure(minNumber, boldLabelStyle),
            ),
          if (annotationFor(maxValue!).isEmpty)
            (
              number: maxValue!,
              text: maxNumber,
              center: position(maxValue!),
              size: measure(maxNumber, boldLabelStyle),
            ),
        ]..sort((a, b) => a.center.compareTo(b.center));
        final showInlineLabels =
            labels.isNotEmpty &&
            labels.every(
              (label) =>
                  !label.text.contains('\n') &&
                  label.center - label.size.width / 2 >= 0 &&
                  label.center + label.size.width / 2 <= constraints.maxWidth,
            ) &&
            [
              for (var i = 1; i < labels.length; i++)
                labels[i].center - labels[i].size.width / 2 >=
                    labels[i - 1].center + labels[i - 1].size.width / 2 + 8,
            ].every((fits) => fits);
        final visibleLabels = showInlineLabels
            ? labels
            : [
                (
                  number: minValue!,
                  text: minNumber,
                  center: position(minValue!),
                  size: minNumberSize,
                ),
                (
                  number: maxValue!,
                  text: maxNumber,
                  center: position(maxValue!),
                  size: maxNumberSize,
                ),
              ];
        final labelHeight = visibleLabels
            .map((label) => label.size.height)
            .reduce((a, b) => a > b ? a : b);
        final showHelp = hasIntermediateLabels && !showInlineLabels;
        final selectedLabelIsVisible =
            (showInlineLabels && selectedAnnotation.isNotEmpty) ||
            value == minValue ||
            value == maxValue;
        final reserveReadout =
            !showInlineLabels || labels.length < divisions + 1;
        final readoutStyle = theme.textTheme.bodyLarge!.copyWith(
          color: theme.colorScheme.onSurface,
        );

        String readout(double number) {
          final formatted = numberFormat.format(number);
          final score = !showInlineLabels && minValue == 0
              ? '$formatted/$maxNumber'
              : formatted;
          final annotation = annotationFor(number);
          return !showInlineLabels &&
                  number != minValue &&
                  number != maxValue &&
                  annotation.isNotEmpty &&
                  annotation.trim() != formatted
              ? '$score · $annotation'
              : score;
        }

        final readoutHeight =
            [
                  ?value,
                  minValue!,
                  maxValue!,
                  ...annotations.map(
                    (annotation) => annotation.value.toDouble(),
                  ),
                ]
                .map(
                  (number) => measure(
                    readout(number),
                    readoutStyle,
                    maxWidth: constraints.maxWidth,
                  ).height,
                )
                .reduce((a, b) => a > b ? a : b);

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (reserveReadout) ...[
              SizedBox(
                height: readoutHeight,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child:
                      value != null &&
                          (!showInlineLabels || !selectedLabelIsVisible)
                      ? Text(
                          readout(value!),
                          key: const ValueKey('slider_selected_value'),
                          style: readoutStyle,
                          textAlign: TextAlign.center,
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 8),
            ],
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                year2023: false,
                trackHeight: trackHeight,
                activeTrackColor: value == null
                    ? Colors.transparent
                    : activeColor,
                activeTickMarkColor: value == null ? inactiveTick : null,
                inactiveTickMarkColor: value == null ? inactiveTick : null,
                thumbShape: value == null
                    ? SliderComponentShape.noThumb
                    : const RoundSliderThumbShape(enabledThumbRadius: 15),
                overlayColor: value == null
                    ? WidgetStateColor.resolveWith(
                        (states) => states.contains(WidgetState.focused)
                            ? theme.colorScheme.primary.withValues(alpha: 0.12)
                            : Colors.transparent,
                      )
                    : null,
                inactiveTrackColor:
                    inactiveColor ??
                    (value == null
                        ? theme.colorScheme.surfaceContainerHighest
                        : null),
                overlayShape: RoundSliderOverlayShape(
                  overlayRadius: trackPadding,
                ),
                thumbColor: thumbColor,
                trackShape: isColored
                    ? _GradientSliderTrackShape(minColor!, maxColor!)
                    : null,
              ),
              child: Stack(
                children: [
                  Slider(
                    value: value ?? minValue!,
                    min: minValue!,
                    max: maxValue!,
                    divisions: divisions > 0 ? divisions : null,
                    onChanged: onChanged,
                    onChangeEnd: onChangeEnd,
                    label: value == null ? null : numberFormat.format(value),
                    semanticFormatterCallback: value == null
                        ? (_) => ''
                        : semanticValue,
                  ),
                  if (divisions > 0)
                    for (var i = 0; i <= divisions; i++)
                      Builder(
                        builder: (context) {
                          final number =
                              minValue! +
                              (maxValue! - minValue!) * i / divisions;
                          final diameter =
                              ((constraints.maxWidth - 2 * stopInset) /
                                      divisions)
                                  .clamp(0.0, 24.0);
                          final selected =
                              value != null &&
                              ((value! - number) / (maxValue! - minValue!))
                                      .abs() <
                                  1e-9;
                          return Positioned(
                            left: position(number) - diameter / 2,
                            top: 0,
                            bottom: 0,
                            child: IgnorePointer(
                              child: ExcludeSemantics(
                                child: Center(
                                  child: Container(
                                    key: ValueKey('slider_division_$i'),
                                    width: diameter,
                                    height: diameter,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: selected
                                          ? selectedFill
                                          : theme
                                                .colorScheme
                                                .surfaceContainerHighest,
                                    ),
                                    child: Center(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          numberFormat.format(number),
                                          style: numberStyle.copyWith(
                                            color: selected
                                                ? selectedText
                                                : theme.colorScheme.onSurface,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                ],
              ),
            ),
            SizedBox(
              key: const ValueKey('slider_labels'),
              height: labelHeight,
              child: Stack(
                children: [
                  for (final label in visibleLabels)
                    Positioned(
                      left: label.center - label.size.width / 2,
                      width: label.size.width,
                      child: GestureDetector(
                        onTap: selectLabel(label.number),
                        child: Text(
                          label.text,
                          style: showInlineLabels
                              ? labelStyle.copyWith(
                                  fontWeight: value == label.number
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                )
                              : numberStyle,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (!showInlineLabels &&
                (annotationFor(minValue!).isNotEmpty ||
                    annotationFor(maxValue!).isNotEmpty))
              Padding(
                padding: EdgeInsets.fromLTRB(trackPadding, 8, trackPadding, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    endpoint(minValue!, TextAlign.start),
                    const SizedBox(width: 24),
                    endpoint(maxValue!, TextAlign.end),
                  ],
                ),
              ),
            if (showHelp)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Tooltip(
                  message: l10n.scale_labels,
                  excludeFromSemantics: true,
                  child: TextButton(
                    key: const ValueKey('slider_scale_labels'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text(l10n.scale_labels),
                        scrollable: true,
                        content: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final annotation in annotations)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 16),
                                child: Text(
                                  '${numberFormat.format(annotation.value)}: '
                                  '${annotation.annotation}',
                                ),
                              ),
                          ],
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: Text(l10n.close),
                          ),
                        ],
                      ),
                    ),
                    child: Text(l10n.scale_labels),
                  ),
                ),
              ),
            if (value == null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  switch (theme.platform) {
                    TargetPlatform.android ||
                    TargetPlatform.iOS ||
                    TargetPlatform.fuchsia => l10n.slider_tap_to_answer,
                    _ => l10n.slider_click_to_answer,
                  },
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        );
      },
    );
  }
}

class const _GradientSliderTrackShape(
  final Color minColor,
  final Color maxColor,
) extends GappedSliderTrackShape {
  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    final trackRect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    // Use the native track as a mask to preserve its gap and rounded corners.
    context.canvas.saveLayer(trackRect, Paint());
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme.copyWith(
        activeTrackColor: Colors.white,
        inactiveTrackColor: Colors.white,
      ),
      enableAnimation: enableAnimation,
      textDirection: textDirection,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isDiscrete: isDiscrete,
      isEnabled: isEnabled,
    );
    context.canvas.drawRect(
      trackRect,
      Paint()
        ..shader = LinearGradient(
          colors: [minColor, maxColor],
          begin: AlignmentDirectional.centerStart,
          end: AlignmentDirectional.centerEnd,
        ).createShader(trackRect, textDirection: textDirection)
        ..blendMode = BlendMode.srcIn,
    );
    context.canvas.restore();
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      textDirection: textDirection,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isDiscrete: isDiscrete,
      isEnabled: isEnabled,
    );
  }
}
