import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/widgets/questionnaire/custom_slider.dart';
import 'package:studyu_app/widgets/questionnaire/questions/annotated_scale_question_widget.dart';
import 'package:studyu_app/widgets/questionnaire/questions/scale_question_widget.dart';
import 'package:studyu_core/core.dart';

void main() {
  Widget host(Widget child) => MaterialApp(
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    locale: const Locale('en'),
    home: Scaffold(body: child),
  );
  final hint = find.text('Tap the scale to answer');

  ScaleQuestion scale() => ScaleQuestion.withId()
    ..minimum = 1
    ..maximum = 10
    ..step = 1
    ..initial = 6;

  for (final colored in [false, true]) {
    testWidgets(
      'unanswered scale accepts either endpoint (colored: $colored)',
      (tester) async {
        final question = scale();
        if (colored) {
          question.minColor = 0xff0000ff;
          question.maxColor = 0xffff0000;
        }
        final answers = <num>[];
        await tester.pumpWidget(
          host(
            ScaleQuestionWidget(
              question: question,
              onDone: (answer) => answers.add(answer.response as num),
            ),
          ),
        );
        final slider = find.byType(Slider);
        SliderThemeData theme() => SliderTheme.of(tester.element(slider));
        expect(answers, isEmpty);
        expect(
          tester.widget<CustomSlider>(find.byType(CustomSlider)).value,
          isNull,
        );
        expect(theme().thumbShape, SliderComponentShape.noThumb);
        expect(
          tester.widget<Slider>(slider).semanticFormatterCallback!(1),
          isEmpty,
        );
        final start = tester.getRect(slider).centerLeft + const Offset(1, 0);
        await tester.tapAt(start);
        await tester.pumpAndSettle();
        expect(answers, [1]);
        expect(theme().thumbShape, isA<HandleThumbShape>());
        expect(
          tester.widget<Slider>(slider).semanticFormatterCallback!(1),
          '1',
        );
        await tester.dragFrom(
          start,
          Offset(tester.getSize(slider).width - 2, 0),
        );
        await tester.pumpAndSettle();
        expect(answers, [1, 10]);
      },
    );
  }

  for (final direction in TextDirection.values) {
    for (final colored in [false, true]) {
      testWidgets(
        'unanswered track encloses both end ticks in $direction (colored: $colored)',
        (tester) async {
          final question = scale();
          if (colored) {
            question.minColor = Colors.blue.toARGB32();
            question.maxColor = Colors.red.toARGB32();
          }
          await tester.pumpWidget(
            host(
              Directionality(
                textDirection: direction,
                child: ScaleQuestionWidget(
                  question: question,
                  onDone: (_) => fail('Unexpected answer'),
                ),
              ),
            ),
          );
          final slider = find.byType(Slider);
          RRect? track;
          final ticks = <Offset>[];
          expect(
            slider,
            paints
              ..something((method, args) {
                if (method != #drawRRect) return false;
                track = args.first as RRect;
                return ((args.last as Paint).shader != null) == colored;
              })
              ..something((method, args) {
                if (method == #drawCircle) ticks.add(args.first as Offset);
                return ticks.length == 10;
              }),
          );
          final radius = track!.height / 2;
          expect(
            track,
            RRect.fromRectAndRadius(track!.outerRect, Radius.circular(radius)),
          );
          expect(ticks.first.dx, closeTo(track!.left + radius, 0.01));
          expect(ticks.last.dx, closeTo(track!.right - radius, 0.01));
        },
      );
    }
  }

  testWidgets('unanswered scale paints only inactive track colors', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(ScaleQuestionWidget(question: scale(), onDone: (_) {})),
    );
    final slider = find.byType(Slider);
    final colors = Theme.of(tester.element(slider)).colorScheme;
    expect(slider, paints..rrect(color: colors.surfaceContainerHighest));
    expect(slider, paintsExactlyCountTimes(#drawRRect, 1));
    final inactiveTickColor = colors.onSurfaceVariant.withValues(alpha: 0.38);
    final tickMarks = paints;
    for (var index = 0; index < 10; index++) {
      tickMarks.circle(color: inactiveTickColor);
    }
    expect(slider, tickMarks);
  });

  testWidgets('restores a saved scale answer without submitting it', (
    tester,
  ) async {
    final question = scale();
    await tester.pumpWidget(
      host(
        ScaleQuestionWidget(
          question: question,
          initialAnswer: question.constructAnswer(8),
          onDone: (_) => fail('Unexpected submission'),
        ),
      ),
    );
    expect(tester.widget<Slider>(find.byType(Slider)).value, 8);
    expect(hint, findsNothing);
    expect(
      SliderTheme.of(tester.element(find.byType(Slider))).thumbShape,
      isA<HandleThumbShape>(),
    );
  });

  testWidgets('keyboard selects an answer on an untouched scale', (
    tester,
  ) async {
    num? response;
    await tester.pumpWidget(
      host(
        ScaleQuestionWidget(
          question: scale(),
          onDone: (answer) => response = answer.response as num,
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(response, isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(response, 2);
  });

  testWidgets('annotation becomes selected only after a tap', (tester) async {
    final question = AnnotatedScaleQuestion.withId()
      ..minimum = 1
      ..maximum = 3
      ..initial = 2
      ..annotations = [
        Annotation()
          ..value = 2
          ..annotation = 'Medium',
      ];
    num? response;
    await tester.pumpWidget(
      host(
        AnnotatedScaleQuestionWidget(
          question: question,
          onDone: (answer) => response = answer.response as num,
        ),
      ),
    );
    final label = find.text('Medium');
    expect(tester.widget<Text>(label).style!.fontWeight, FontWeight.normal);
    expect(hint, findsOneWidget);
    await tester.tap(label);
    await tester.pumpAndSettle();
    expect(response, 2);
    expect(hint, findsNothing);
    expect(tester.widget<Text>(label).style!.fontWeight, FontWeight.bold);
  });

  testWidgets('unanswered scale shows a hint until the first answer', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(ScaleQuestionWidget(question: scale(), onDone: (_) {})),
    );
    expect(hint, findsOneWidget);
    await tester.tap(find.byType(Slider));
    await tester.pumpAndSettle();
    expect(hint, findsNothing);
  });

  for (final platform in [TargetPlatform.macOS, TargetPlatform.windows]) {
    testWidgets('desktop hint asks for a click ($platform)', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: platform),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          locale: const Locale('en'),
          home: Scaffold(
            body: ScaleQuestionWidget(question: scale(), onDone: (_) {}),
          ),
        ),
      );
      expect(find.text('Click the scale to answer'), findsOneWidget);
      expect(hint, findsNothing);
    });
  }

  testWidgets('keyboard focus shows a ring on an unanswered scale', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(ScaleQuestionWidget(question: scale(), onDone: (_) {})),
    );
    final slider = find.byType(Slider);
    final focusColor = Theme.of(tester.element(slider)).colorScheme.primary
        .withValues(alpha: 0.12);
    expect(slider, isNot(paints..circle(color: focusColor)));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(slider, paints..circle(color: focusColor));
    expect(
      tester.widget<CustomSlider>(find.byType(CustomSlider)).value,
      isNull,
    );
    expect(
      SliderTheme.of(tester.element(slider)).thumbShape,
      SliderComponentShape.noThumb,
    );
  });
}
