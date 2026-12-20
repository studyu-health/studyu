import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/models/usda_models.dart';
import 'package:studyu_app/screens/study/nutrition/food_entry_screen.dart';
import 'package:studyu_app/screens/study/nutrition/food_quantity_sheet.dart';
import 'package:studyu_app/screens/study/nutrition/food_search_screen.dart';
import 'package:studyu_app/screens/study/nutrition/meal_entry_screen_helper.dart';
import 'package:studyu_app/screens/study/nutrition/nutrition_food_repository.dart';
import 'package:studyu_app/screens/study/nutrition/portion_options.dart';
import 'package:studyu_app/screens/study/nutrition/template_view_model.dart';
import 'package:studyu_app/util/nutrition_food_snapshots.dart';
import 'package:studyu_core/core.dart';

FoodEntry apple() => FoodEntry(
  id: 'apple-id',
  foodId: 'apple-definition',
  foodVersionId: 'apple-version',
  entryType: FoodEntryType.singleIngredient,
  name: 'Apple',
  amount: 1,
  unit: 'medium',
  servingSizeGrams: 182,
  portionReference: 'Medium apple, 182 g',
  portionEstimationMethod: PortionEstimationMethod.standardUnit,
  portionState: PortionState.asServed,
  nutrition: NutritionProfile(
    energyKcal: 95,
    protein: 0.5,
    carbs: 25,
    fat: 0.3,
    sugars: 19,
    fiber: 4.4,
    saturatedFat: 0.1,
    transFat: 0,
    cholesterol: 0,
    sodium: 2,
    waterContent: 156,
    micros: {'vitaminC': 8.4},
  ),
  source: FoodSource.usda,
  confidenceScore: 1,
  createdAt: DateTime.utc(2026, 7, 15),
  originalValues: const {'source': 'fixture'},
);

Future<void> pumpSheet(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  FoodEntry? food,
  FoodEntry? baselineFood,
  TemplateViewModel? model,
  FoodQuantityAction action = FoodQuantityAction.addToMeal,
  double? initialAmount,
  bool gramsKnown = true,
  bool? baselineGramsKnown,
  Future<UsdaFoodItem> Function(int)? getFoodDetails,
  ValueChanged<FoodEntry?>? onResult,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      locale: locale,
      home: Builder(
        builder: (context) => Scaffold(
          body: FilledButton(
            onPressed: () async {
              final result = await FoodQuantitySheet.show(
                context,
                food: food ?? apple(),
                templateViewModel: model,
                getFoodDetails:
                    getFoodDetails ?? (id) async => UsdaFoodItem(fdcId: id),
                baselineFood: baselineFood,
                mealLabel: 'Snack',
                action: action,
                initialAmount: initialAmount,
                gramsKnown: gramsKnown,
                baselineGramsKnown: baselineGramsKnown,
              );
              onResult?.call(result);
            },
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  FoodEntry oil(String dataType) => convertUsdaToFoodEntry(
    UsdaFoodItem(
      fdcId: 171413,
      dataType: dataType,
      description: 'Oil, olive',
      foodNutrients: [UsdaFoodNutrient(nutrientId: 1008, value: 884)],
    ),
  );

  testWidgets(
    'unweighed measures keep the food basis and omit nutrient totals',
    (tester) async {
      FoodEntry? result;
      await pumpSheet(
        tester,
        food: oil('Foundation'),
        onResult: (value) => result = value,
      );
      await tester.tap(find.byTooltip('Choose unit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('handful'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '1.5');
      await tester.tap(find.text('Add to Snack'));
      await tester.pumpAndSettle();
      final logged = FoodEntry.fromJson(result!.toJson());
      expect(logged.amount, 1.5);
      expect(logged.unit, 'measure:handful');
      expect(logged.portionConversion?.source, PortionConversionSource.none);
      expect(logged.servingSizeGrams, 0);
      expect(
        logged.nutrition.unavailableNutrients,
        containsAll(NutritionProfile.nutrientKeys),
      );
      final definition = normalizeNutritionFoodDefinition(logged);
      expect(definition.unit, 'g');
      expect(definition.nutrition.energyKcal, closeTo(8.84, 0.001));
      final store = FoodSelectionStore()
        ..addOrIncrement('oil', logged)
        ..increment('oil');
      expect(store.materialize().single.amount, 2);
      expect(store.unknownCaloriesCount, 1);
      await pumpSheet(
        tester,
        food: logged,
        action: FoodQuantityAction.updateSelection,
        onResult: (value) => result = value,
      );
      await tester.tap(find.text('g'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '50');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(result!.nutrition.energyKcal, closeTo(442, 0.001));
    },
  );

  for (final (fdcId, halfId, fullId) in [
    (323444, 119037, 119038),
    (746766, 187496, 187497),
  ]) {
    testWidgets('USDA $fdcId reopens the full cup with shared sequence 3', (
      tester,
    ) async {
      final food = convertUsdaToFoodEntry(
        UsdaFoodItem(
          fdcId: fdcId,
          dataType: 'Foundation',
          description: 'Ricotta, whole milk',
          foodPortions: [
            for (final (id, amount, grams) in [
              (halfId, 0.5, 129.0),
              (fullId, 1.0, 258.0),
            ])
              UsdaFoodPortion(
                id: id,
                sequenceNumber: 3,
                amount: amount,
                gramWeight: grams,
                measureUnit: 'cup',
              ),
          ],
        ),
      );
      final options = portionOptionsFor(food);
      final logged = FoodEntry.fromJson(food.toJson())
        ..amount = 1
        ..unit = options[2].unit
        ..servingSizeGrams = options[2].grams
        ..portionReference = options[2].reference;
      FoodEntry? result;
      await pumpSheet(
        tester,
        food: logged,
        action: FoodQuantityAction.updateSelection,
        onResult: (value) => result = value,
      );
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      final saved = result!;
      expect(saved.servingSizeGrams, 258);
      expect(saved.portionReference, '1 cup');
      expect(saved.unit, 'household:id:$fullId');
      expect(options[1].unit, 'household:id:$halfId');
      expect(loggedPortionOption(saved, options)?.household?.id, fullId);
      expect(canonicalFoodSelectionKey(saved), canonicalFoodSelectionKey(food));
      final half = FoodEntry.fromJson(saved.toJson())
        ..unit = options[1].unit
        ..servingSizeGrams = 129
        ..portionReference = '0.5 cup';
      expect(applyNutritionFoodSnapshot(saved, half).servingSizeGrams, 258);
    });
  }

  testWidgets(
    'USDA details persist across unit switches, snapshots and edits',
    (tester) async {
      FoodEntry? result;
      final requests = <int>[];
      final source = oil('SR Legacy');
      await pumpSheet(
        tester,
        food: source,
        getFoodDetails: (id) async {
          requests.add(id);
          return UsdaFoodItem(
            fdcId: id,
            foodPortions: [
              UsdaFoodPortion(
                sequenceNumber: 1,
                id: 100,
                amount: 1,
                gramWeight: 13.5,
                modifier: 'tablespoon',
                measureUnit: 'undetermined',
              ),
            ],
          );
        },
        onResult: (food) => result = food,
      );
      final field = find.byType(TextField);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      await tester.enterText(field, '20');
      for (final unit in ['tbsp (13.5 g)', 'g', 'tbsp (13.5 g)']) {
        await tester.tap(find.text(unit));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Add to Snack'));
      await tester.pumpAndSettle();
      final logged = result!;
      expect(logged.amount, closeTo(20 / 13.5, 1e-10));
      expect(logged.unit, 'household:id:100');
      expect(logged.portionReference, '1 tablespoon');
      expect(logged.servingSizeGrams, 13.5);
      expect(
        logged.portionEstimationMethod,
        PortionEstimationMethod.householdMeasure,
      );
      expect(logged.nutrition.energyKcal, closeTo(176.8, 1e-10));
      final store = FoodSelectionStore()
        ..addOrIncrement('oil', logged)
        ..increment('oil');
      expect(store.materialize().single.amount, logged.amount + 0.5);
      final snapshot = applyNutritionFoodSnapshot(logged, source);
      await pumpSheet(
        tester,
        food: snapshot,
        action: FoodQuantityAction.updateSelection,
        getFoodDetails: (id) async {
          requests.add(id);
          return UsdaFoodItem(fdcId: id);
        },
      );
      expect(find.text('tbsp (13.5 g)'), findsWidgets);
      expect(requests, [171413]);
    },
  );

  testWidgets('a personal spoon does not change an untouched logged measure', (
    tester,
  ) async {
    final food = oil('Foundation')
      ..unit = 'measure:tbsp'
      ..amount = 2
      ..servingSizeGrams = 0
      ..portionReference = '1 EL'
      ..portionConversion = const PortionConversion(
        source: PortionConversionSource.none,
      )
      ..nutrition = sumNutritionProfiles([])
      ..originalValues[savedPortionKey] = {
        'unit': 'custom:spoon',
        'name': 'EL',
        'basis': 'g',
        'size': 12,
      };
    FoodEntry? result;
    await pumpSheet(
      tester,
      food: food,
      action: FoodQuantityAction.updateSelection,
      getFoodDetails: (id) async => UsdaFoodItem(fdcId: id, foodPortions: []),
      onResult: (value) => result = value,
    );
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(result!.unit, 'measure:tbsp');
    expect(result!.portionReference, '1 EL');
    expect(result!.amount, 2);
    expect(result!.nutrition.isKnown('energyKcal'), isFalse);
  });

  testWidgets('late USDA details resolve a reopened generic spoon', (
    tester,
  ) async {
    final pending = Completer<UsdaFoodItem>();
    final food = oil('Foundation');
    food.originalValues[measureBasisKey] = normalizeNutritionFoodDefinition(
      food,
    ).nutrition.toJson();
    food
      ..unit = 'measure:tbsp'
      ..amount = 2
      ..servingSizeGrams = 0
      ..portionConversion = const PortionConversion(
        source: PortionConversionSource.none,
      )
      ..nutrition = sumNutritionProfiles([]);
    FoodEntry? result;
    await pumpSheet(
      tester,
      food: food,
      action: FoodQuantityAction.updateSelection,
      getFoodDetails: (_) => pending.future,
      onResult: (value) => result = value,
    );
    pending.complete(
      UsdaFoodItem(
        fdcId: 171413,
        foodPortions: [
          UsdaFoodPortion(id: 1, modifier: 'tablespoon', gramWeight: 13.5),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(result!.unit, 'household:id:1');
    expect(result!.amount, 2);
    expect(result!.nutrition.energyKcal, closeTo(27 * 8.84, 0.001));
    expect(food.unit, 'measure:tbsp');
  });

  testWidgets('generic measures serialize the localized one-unit reference', (
    tester,
  ) async {
    FoodEntry? result;
    await pumpSheet(
      tester,
      locale: const Locale('de'),
      food: oil('Foundation'),
      onResult: (value) => result = value,
    );
    await tester.tap(find.byTooltip('Einheit wählen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EL'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '2');
    await tester.tap(find.text('Zu Snack hinzufügen'));
    await tester.pumpAndSettle();
    final logged = FoodEntry.fromJson(result!.toJson());
    expect(logged.amount, 2);
    expect(logged.unit, 'measure:tbsp');
    expect(logged.portionReference, '1 EL');
  });

  testWidgets('two 0.33 cup portions save and reopen as 54 g', (tester) async {
    final oats = convertUsdaToFoodEntry(
      UsdaFoodItem(
        fdcId: 1,
        dataType: 'SR Legacy',
        foodNutrients: [UsdaFoodNutrient(nutrientId: 1008, value: 400)],
        foodPortions: [
          UsdaFoodPortion(id: 1, amount: 0.33, modifier: 'cup', gramWeight: 27),
        ],
      ),
    );
    FoodEntry? result;
    await pumpSheet(tester, food: oats, onResult: (food) => result = food);
    await tester.tap(find.textContaining('0.33 cup (US)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '2');
    await tester.tap(find.text('Add to Snack'));
    await tester.pumpAndSettle();
    final logged = result!;
    expect(logged.amount, 2);
    expect(logged.portionReference, '0.33 cup');
    expect(logged.servingSizeGrams, 27);
    expect(logged.nutrition.energyKcal, closeTo(216, 1e-10));

    await pumpSheet(
      tester,
      food: logged,
      action: FoodQuantityAction.updateSelection,
      onResult: (food) => result = food,
    );
    await tester.tap(find.text('g'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(result!.unit, 'g');
    expect(result!.amount, 54);
    expect(result!.nutrition.energyKcal, closeTo(216, 1e-10));
  });

  testWidgets('food editor retries and saves USDA rows after an early save', (
    tester,
  ) async {
    final pending = Completer<UsdaFoodItem>();
    final requests = <int>[];
    final details = UsdaFoodItem(
      fdcId: 171413,
      foodPortions: [
        UsdaFoodPortion(id: 1, modifier: 'tablespoon', gramWeight: 13.5),
      ],
    );
    Future<UsdaFoodItem> lookup(int id) {
      requests.add(id);
      return pending.future;
    }

    FoodEntry? result;
    await pumpSheet(
      tester,
      food: oil('Foundation'),
      getFoodDetails: lookup,
      onResult: (food) => result = food,
    );
    await tester.enterText(find.byType(TextField), '27');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to Snack'));
    await tester.pumpAndSettle();
    pending.complete(details);
    await tester.pumpAndSettle();
    expect(result!.unit, 'g');
    expect(result!.originalValues['foodPortions'], isNull);

    final saved = Navigator.of(tester.element(find.text('Open')))
        .push<FoodEntry>(
          MaterialPageRoute(
            builder: (_) => ChangeNotifierProvider(
              create: (_) => AppState(),
              child: FoodEntryScreen(
                existingFood: result,
                editLoggedAmount: true,
                getFoodDetails: lookup,
              ),
            ),
          ),
        );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose unit'));
    await tester.pumpAndSettle();
    expect(requests, [171413, 171413]);
    await tester.tap(find.text('tbsp (13.5 g)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final edited = (await saved)!;
    expect(
      edited.originalValues['foodPortions'],
      details.toJson()['foodPortions'],
    );
    expect(edited.unit, 'household:id:1');
    expect(edited.amount, 2);
    expect(edited.nutrition.energyKcal, closeTo(238.68, 1e-10));
  });

  testWidgets('late USDA details do not replace a gram entry after timeout', (
    tester,
  ) async {
    final pending = Completer<UsdaFoodItem>();
    FoodEntry? result;
    await pumpSheet(
      tester,
      food: oil('Foundation'),
      getFoodDetails: (_) => pending.future,
      onResult: (food) => result = food,
    );
    await tester.enterText(find.byType(TextField), '30');
    await tester.pump(const Duration(seconds: 6));
    pending.complete(
      UsdaFoodItem(
        fdcId: 171413,
        foodPortions: [
          UsdaFoodPortion(id: 1, modifier: 'tablespoon', gramWeight: 13.5),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('tbsp (13.5 g)'), findsNothing);
    await tester.tap(find.text('Add to Snack'));
    await tester.pumpAndSettle();
    expect(result!.amount, 30);
    expect(result!.unit, 'g');
  });

  testWidgets('failed Foundation details leave grams available', (
    tester,
  ) async {
    FoodEntry? result;
    var calls = 0;
    await pumpSheet(
      tester,
      food: oil('Foundation'),
      getFoodDetails: (_) {
        calls++;
        return Future.error(Exception('404'));
      },
      onResult: (food) => result = food,
    );
    expect(calls, 1);
    await tester.enterText(find.byType(TextField), '15');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to Snack'));
    await tester.pumpAndSettle();
    expect(result!.unit, 'g');
    expect(result!.amount, 15);
  });

  FoodEntry corny() => apple()
    ..source = FoodSource.openfoodfacts
    ..name = 'Nuts & Protein Chocolate'
    ..unit = 'g'
    ..amount = 100
    ..servingSizeGrams = 1
    ..portionReference = null
    ..nutrition.energyKcal = 460
    ..originalValues = {
      'serving_size': '35g',
      'serving_quantity': 35,
      'serving_quantity_unit': 'g',
      'product_quantity': 105,
      'product_quantity_unit': 'g',
    };

  for (final unit in ['g', 'measure:handful']) {
    testWidgets('manual serving survives a $unit log and library update', (
      tester,
    ) async {
      final model = TemplateViewModel(
        userId: 'subject',
        repository: PreviewNutritionFoodRepository(),
      );
      addTearDown(model.dispose);
      final manual = apple()
        ..source = FoodSource.manual
        ..unit = 'serving'
        ..servingSizeGrams = 40
        ..portionReference = '1 scoop'
        ..portionConversion = const PortionConversion(
          source: PortionConversionSource.userDefined,
          gramsPerUnit: 40,
        );
      final id = await model.saveFoodAsTemplate(
        name: manual.name,
        food: manual,
      );
      FoodEntry? result;
      await pumpSheet(tester, food: manual, onResult: (food) => result = food);
      if (unit == 'g') {
        await tester.tap(find.text('g'));
      } else {
        await tester.tap(find.byTooltip('Choose unit'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('handful'));
      }
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add to Snack'));
      await tester.pumpAndSettle();
      final logged = FoodEntry.fromJson(result!.toJson());
      expect(logged.unit, unit);
      expect(logged.portionConversion?.gramsPerUnit, unit == 'g' ? 1 : null);
      expect(logged.nutrition.isKnown('energyKcal'), unit == 'g');
      await pumpSheet(
        tester,
        food: logged,
        action: FoodQuantityAction.updateSelection,
        onResult: (food) => result = food,
      );
      await tester.tap(find.textContaining('1 scoop'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(result!.unit, 'serving');
      expect(result!.portionReference, '1 scoop');
      expect(result!.nutrition.energyKcal, closeTo(95, 1e-10));

      final edited = applyLibraryEdit(
        logged,
        model.foodTemplates.single.prototype,
      )..name = 'Renamed';
      final updated = await model.updateFoodTemplatePrototype(
        id,
        normalizeNutritionFoodDefinition(edited),
        expectedVersionId: edited.foodVersionId,
      );
      final fresh = model.applyFoodTemplate(updated!);
      expect(fresh.name, 'Renamed');
      final serving = defaultPortionOption(portionOptionsFor(fresh));
      expect(serving.unit, 'serving');
      expect(serving.reference, '1 scoop');
      expect(serving.size, 40);
      await pumpSheet(tester, food: fresh);
      expect(find.text('95 kcal'), findsOneWidget);
    });
  }

  testWidgets('a tablespoon scales a liquid by exactly 15 ml', (tester) async {
    final food = corny()
      ..unit = 'ml'
      ..servingSizeGrams = 0
      ..originalValues = {};
    FoodEntry? result;
    await pumpSheet(tester, food: food, onResult: (value) => result = value);
    await tester.tap(find.text('tbsp (15 ml)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '2');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to Snack'));
    await tester.pumpAndSettle();
    expect(result!.unit, 'measure:tbsp');
    expect(result!.servingSizeGrams, 0);
    expect(
      result!.portionConversion?.source,
      PortionConversionSource.volumeDefinition,
    );
    expect(result!.portionConversion?.mlPerUnit, 15);
    expect(result!.nutrition.energyKcal, 138);
  });

  Future<void> define(
    WidgetTester tester,
    String name,
    String size, {
    bool remember = true,
  }) async {
    await tester.tap(find.text('Custom portion'));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    final use = find.widgetWithText(FilledButton, 'Use portion');
    await tester.enterText(fields.first, '   ');
    await tester.enterText(fields.last, size);
    await tester.pump();
    expect(tester.widget<FilledButton>(use).onPressed, isNull);
    await tester.enterText(fields.first, name);
    await tester.enterText(fields.last, '0');
    await tester.pump();
    expect(tester.widget<FilledButton>(use).onPressed, isNull);
    await tester.enterText(fields.last, size);
    if (!remember) await tester.tap(find.text('Remember for this food'));
    await tester.pumpAndSettle();
    await tester.tap(use);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'a remembered portion replaces the library default but not logged quantities',
    (tester) async {
      final repository = PreviewNutritionFoodRepository();
      final model = TemplateViewModel(
        userId: 'subject',
        repository: repository,
      );
      addTearDown(model.dispose);
      FoodEntry? result;
      await pumpSheet(
        tester,
        food: corny(),
        model: model,
        onResult: (value) => result = value,
      );
      await define(tester, '  My bowl  ', '55,5');
      await tester.tap(find.text('Add to Snack'));
      await tester.pumpAndSettle();
      final logged = FoodEntry.fromJson(result!.toJson());
      expect(logged.originalValues, isNot(contains(savedPortionKey)));
      expect(logged.unit, startsWith('custom:'));
      expect(logged.amount, 1);
      expect(logged.servingSizeGrams, 55.5);
      expect(logged.portionReference, 'My bowl');
      expect(
        logged.portionEstimationMethod,
        PortionEstimationMethod.householdMeasure,
      );
      expect(logged.nutrition.energyKcal, closeTo(255.3, 1e-10));
      final store = FoodSelectionStore()..seed([logged]);
      final key = canonicalFoodSelectionKey(logged);
      store.increment(key);
      expect(store.materialize().single.amount, 1.5);
      final first = (await repository.loadTemplates('subject'))
          .single
          .prototype;
      expect(first.unit, 'g');
      expect(defaultPortionOption(portionOptionsFor(first)).unit, logged.unit);
      await pumpSheet(tester, food: first, model: model);
      expect(find.text('Nutrition for 55.5 g'), findsOneWidget);
      await define(tester, 'New bowl', '70');
      await tester.tap(find.text('Add to Snack'));
      await tester.pumpAndSettle();
      final latest = (await repository.loadTemplates('subject'))
          .single
          .prototype;
      final options = portionOptionsFor(model.quantityReference(logged));
      expect(
        options.where((o) => o.kind == PortionKind.custom).single.reference,
        'New bowl',
      );
      expect(defaultPortionOption(options).unit, isNot(logged.unit));
      final updated = applyNutritionFoodSnapshot(logged, latest);
      expect(updated.portionReference, 'My bowl');
      expect(updated.servingSizeGrams, 55.5);
      expect(portionOptionsFor(updated).first.unit, logged.unit);
      await pumpSheet(
        tester,
        food: updated,
        model: model,
        action: FoodQuantityAction.updateSelection,
        onResult: (value) => result = value,
      );
      await tester.tap(find.text('serving (35 g)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('g'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(result!.amount, closeTo(55.5, 1e-10));
      expect(result!.nutrition.energyKcal, closeTo(255.3, 1e-10));
    },
  );

  testWidgets('a remembered portion stays private when logging 100 g', (
    tester,
  ) async {
    final model = TemplateViewModel(
      userId: 'subject',
      repository: PreviewNutritionFoodRepository(),
    );
    addTearDown(model.dispose);
    FoodEntry? result;
    await pumpSheet(
      tester,
      food: corny(),
      model: model,
      onResult: (value) => result = value,
    );
    await define(tester, 'Private bowl', '55');
    await tester.tap(find.text('g'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '100');
    await tester.tap(find.text('Add to Snack'));
    await tester.pumpAndSettle();
    final definition = model.foodTemplates.single.prototype;
    expect(
      defaultPortionOption(portionOptionsFor(definition)).reference,
      'Private bowl',
    );
    expect(result!.amount, 100);
    expect(result!.unit, 'g');
    expect(result!.portionReference, isNull);
    expect(result!.originalValues, isNot(contains(savedPortionKey)));
    expect(result!.toJson().toString(), isNot(contains('Private bowl')));
    await pumpSheet(
      tester,
      food: definition,
      model: model,
      onResult: (value) => result = value,
    );
    await tester.tap(find.text('g'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to Snack'));
    await tester.pumpAndSettle();
    expect(result!.originalValues, isNot(contains(savedPortionKey)));
    expect(definition.originalValues, contains(savedPortionKey));
    final updated = await model.updateFoodTemplatePrototype(
      definition.foodId,
      normalizeNutritionFoodDefinition(result!),
    );
    expect(
      defaultPortionOption(portionOptionsFor(updated!.prototype)).reference,
      'Private bowl',
    );
  });

  testWidgets(
    'session-only volume reopens in ml and stays out of the library',
    (tester) async {
      final repository = PreviewNutritionFoodRepository();
      final model = TemplateViewModel(
        userId: 'subject',
        repository: repository,
      );
      addTearDown(model.dispose);
      final food = corny()
        ..unit = 'ml'
        ..servingSizeGrams = 0;
      FoodEntry? result;
      await pumpSheet(
        tester,
        food: food,
        model: model,
        onResult: (value) => result = value,
      );
      await define(tester, 'Glass', '125', remember: false);
      await tester.tap(find.text('Add to Snack'));
      await tester.pumpAndSettle();
      final logged = FoodEntry.fromJson(result!.toJson());
      expect(logged.servingSizeGrams, 0);
      expect(logged.originalValues.containsKey(savedPortionKey), isFalse);
      expect(await repository.loadTemplates('subject'), isEmpty);
      final definition = normalizeNutritionFoodDefinition(logged);
      expect(definition.unit, 'ml');
      expect(definition.originalValues.containsKey(loggedVolumeKey), isFalse);
      expect(defaultPortionOption(portionOptionsFor(definition)).unit, 'ml');
      await pumpSheet(
        tester,
        food: logged,
        action: FoodQuantityAction.updateSelection,
        onResult: (value) => result = value,
      );
      await tester.tap(find.text('ml'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(result!.amount, 125);
      expect(result!.nutrition.energyKcal, closeTo(575, 1e-10));
    },
  );

  testWidgets('two custom glasses reopen after a definition edit', (
    tester,
  ) async {
    final logged = corny()
      ..unit = 'custom:glass'
      ..amount = 2
      ..servingSizeGrams = 0
      ..portionReference = 'Glass'
      ..originalValues = {loggedVolumeKey: 125};
    final definition = normalizeNutritionFoodDefinition(logged)
      ..nutrition.energyKcal = 0.4;
    FoodEntry? result;
    await pumpSheet(
      tester,
      food: applyNutritionFoodSnapshot(logged, definition),
      action: FoodQuantityAction.updateSelection,
      onResult: (value) => result = value,
    );
    await tester.tap(find.text('ml'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(result!.amount, 250);
    expect(result!.nutrition.energyKcal, 100);
    expect(result!.originalValues, isNot(contains(loggedVolumeKey)));
  });

  testWidgets('non-debug menu has no source fields or switch', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: FoodQuantitySheet(food: corny(), debugMode: false),
        ),
      ),
    );
    expect(find.text('Source fields'), findsNothing);
    await tester.tap(find.byTooltip('Choose unit'));
    await tester.pumpAndSettle();
    expect(find.text('Package information'), findsOneWidget);
    expect(find.textContaining('serving_quantity:'), findsNothing);
  });

  for (final (label, unit, reference, grams) in [
    ('serving (35 g)', 'serving', '35g', 35),
    ('g', 'g', null, 1),
    ('package (105 g)', 'package', '105 g', 105),
  ]) {
    testWidgets('fresh source serving keeps nutrition when saved as $unit', (
      tester,
    ) async {
      FoodEntry? result;
      await pumpSheet(tester, food: corny(), onResult: (food) => result = food);
      final input = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      expect(input.text, '1');
      expect(find.text('161 kcal'), findsOneWidget);
      if (unit != 'serving') {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(input.text, unit == 'g' ? '35' : '0.3');
        expect(find.text('161 kcal'), findsOneWidget);
      }
      await tester.tap(find.text('Add to Snack'));
      await tester.pumpAndSettle();
      expect(result!.unit, unit);
      expect(result!.portionReference, reference);
      expect(result!.servingSizeGrams, grams);
      expect(result!.amount * grams, 35);
      expect(
        result!.portionEstimationMethod,
        unit == 'g'
            ? PortionEstimationMethod.userWeighted
            : PortionEstimationMethod.standardUnit,
      );
      expect(result!.nutrition.energyKcal, closeTo(161, 0.001));
    });
  }
  testWidgets('stepping uses the exact package fraction before saving', (
    tester,
  ) async {
    final food = corny()
      ..unit = 'ml'
      ..servingSizeGrams = 0
      ..nutrition.energyKcal = 100
      ..originalValues = {
        'serving_quantity': 15,
        'serving_quantity_unit': 'ml',
        'product_quantity': 1500,
        'product_quantity_unit': 'ml',
      };
    FoodEntry? result;
    await pumpSheet(tester, food: food, onResult: (value) => result = value);
    await tester.tap(find.text('package (1500 ml)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Increase ${food.name}'));
    await tester.pump();
    await tester.tap(find.text('Add to Snack'));
    await tester.pumpAndSettle();
    expect(result!.unit, 'package');
    expect(result!.amount, closeTo(0.51, 0.000001));
    expect(result!.nutrition.energyKcal, closeTo(765, 0.001));
  });

  testWidgets('decrement uses the unrounded amount after a unit switch', (
    tester,
  ) async {
    final food = corny()..originalValues['product_quantity'] = 68;
    FoodEntry? result;
    await pumpSheet(tester, food: food, onResult: (value) => result = value);
    await tester.tap(find.text('package (68 g)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Decrease ${food.name}'));
    await tester.pump();
    await tester.tap(find.text('Add to Snack'));
    await tester.pumpAndSettle();
    expect(result!.amount * 68, closeTo(1, 0.000001));
  });

  testWidgets('clearing a package amount shows nutrition per 100 g', (
    tester,
  ) async {
    final food = corny()
      ..unit = 'serving'
      ..amount = 1
      ..servingSizeGrams = 35
      ..portionReference = '35g'
      ..nutrition.energyKcal = 161;
    await pumpSheet(tester, food: food);
    await tester.tap(find.text('package (105 g)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(find.text('Nutrition per 100 g'), findsOneWidget);
    expect(find.text('460 kcal'), findsOneWidget);
    final addButton = find.widgetWithText(FilledButton, 'Add to Snack');
    expect(tester.widget<FilledButton>(addButton).onPressed, isNull);
  });

  testWidgets('100 g source starts empty and fields require debug opt-in', (
    tester,
  ) async {
    final food = corny()
      ..originalValues['serving_quantity'] = 100
      ..originalValues['serving_size'] = '100.0g';
    await pumpSheet(tester, food: food);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    await tester.tap(find.byTooltip('Choose unit'));
    await tester.pumpAndSettle();
    expect(find.textContaining('serving_quantity:'), findsNothing);
    await tester.tap(find.text('serving (100 g)').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '1',
    );
    await tester.tap(find.text('Source fields'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Choose unit'));
    await tester.pumpAndSettle();
    expect(find.textContaining('serving_quantity: 100 g'), findsOneWidget);
    expect(find.textContaining('reference 100?'), findsOneWidget);
  });
  testWidgets(
    'edit keeps a logged ml amount and switches to glasses without inventing grams',
    (tester) async {
      final food = corny()
        ..amount = 400
        ..unit = 'ml'
        ..servingSizeGrams = 0
        ..nutrition.energyKcal = 140
        ..originalValues = {
          'serving_size': '1 glass (200 ml)',
          'serving_quantity': 200,
          'serving_quantity_unit': 'ml',
        };
      FoodEntry? result;
      await pumpSheet(
        tester,
        food: food,
        action: FoodQuantityAction.updateSelection,
        gramsKnown: false,
        onResult: (food) => result = food,
      );
      await tester.tap(find.text('1 glass (200 ml)'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '2',
      );
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(result!.unit, 'serving');
      expect(result!.servingSizeGrams, 0);
      expect(result!.nutrition.energyKcal, 140);
      expect(result!.portionReference, '1 glass (200 ml)');
    },
  );

  testWidgets('shows source serving weight and scales legacy servings', (
    tester,
  ) async {
    FoodEntry? result;
    await pumpSheet(
      tester,
      food: apple()..unit = 'serving',
      onResult: (value) => result = value,
    );

    expect(find.textContaining('182 g per serving'), findsOneWidget);

    expect(find.text('Apple'), findsOneWidget);
    expect(find.text('95 kcal'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();

    expect(find.text('190 kcal'), findsOneWidget);
    await tester.tap(find.text('Add to Snack'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.amount, 2);
    expect(result!.servingSizeGrams, 182);
    expect(result!.nutrition.energyKcal, 190);
    expect(result!.nutrition.protein, 1);
    expect(result!.nutrition.micros['vitaminC'], 16.8);
  });

  for (final (unit, gramsPerUnit) in [('g', 1.0), ('ml', 0.0)]) {
    testWidgets('requires an amount for a fresh food in $unit', (tester) async {
      final food = apple()
        ..unit = unit
        ..amount = 100
        ..servingSizeGrams = gramsPerUnit
        ..portionReference = null;
      FoodEntry? result;
      await pumpSheet(tester, food: food, onResult: (value) => result = value);

      final input = find.byType(TextField);
      final addButton = find.widgetWithText(FilledButton, 'Add to Snack');
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(tester.widget<FilledButton>(addButton).onPressed, isNull);
      expect(find.text('Nutrition per 100 $unit'), findsOneWidget);
      expect(find.text('95 kcal'), findsOneWidget);

      await tester.enterText(input, '0');
      await tester.pump();
      expect(tester.widget<FilledButton>(addButton).onPressed, isNull);
      await tester.tap(find.byTooltip('Increase Apple'));
      await tester.pump();
      expect(tester.widget<TextField>(input).controller!.text, '10');
      final decrease = find.ancestor(
        of: find.byTooltip('Decrease Apple'),
        matching: find.byType(IconButton),
      );
      expect(tester.widget<IconButton>(decrease).onPressed, isNull);

      await tester.enterText(input, '120');
      await tester.pump();
      expect(find.text('Nutrition for 120 $unit'), findsOneWidget);
      await tester.tap(addButton);
      await tester.pumpAndSettle();

      expect(result!.amount, 120);
      expect(result!.unit, unit);
      expect(result!.amount * result!.servingSizeGrams, 120 * gramsPerUnit);
      expect(result!.nutrition.energyKcal, 114);
    });
  }

  testWidgets('legacy gram labels use the stored serving size', (tester) async {
    final food = apple()
      ..unit = 'g'
      ..amount = 2
      ..servingSizeGrams = 100;
    await pumpSheet(tester, food: food);
    expect(find.text('Nutrition for 200 g'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '2');
    expect(field.decoration!.suffixText, 'servings');
  });

  testWidgets('editing a weighed food prefills its recorded amount', (
    tester,
  ) async {
    final food = apple()
      ..unit = 'g'
      ..amount = 120
      ..servingSizeGrams = 1;
    await pumpSheet(
      tester,
      food: food,
      action: FoodQuantityAction.updateSelection,
    );

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '120',
    );
    expect(find.text('Nutrition for 120 g'), findsOneWidget);
  });

  testWidgets('shows nutrition for the current item amount', (tester) async {
    await pumpSheet(
      tester,
      action: FoodQuantityAction.updateSelection,
      initialAmount: 2,
    );

    expect(find.text('Nutrition for 364 g'), findsOneWidget);
    expect(find.text('190 kcal'), findsOneWidget);

    await tester.tap(find.byTooltip('Increase Apple'));
    await tester.pump();

    expect(find.text('Nutrition for 546 g'), findsOneWidget);
    expect(find.text('285 kcal'), findsOneWidget);
    expect(find.text('Save changes'), findsOneWidget);
  });

  testWidgets(
    'updates selected serving weight without changing baseline food',
    (tester) async {
      final baseline = apple()..templateId = 'library-apple';
      FoodEntry? result;
      await pumpSheet(
        tester,
        food: baseline,
        baselineFood: baseline,
        action: FoodQuantityAction.updateSelection,
        initialAmount: 2,
        onResult: (value) => result = value,
      );

      expect(find.text('Library serving: 182 g'), findsNothing);
      expect(find.text('Weight per serving'), findsOneWidget);
      expect(find.textContaining('182 g per serving'), findsNothing);
      expect(find.text('Total weight: 364 g'), findsOneWidget);

      await tester.tap(find.byTooltip('Decrease weight per serving'));
      await tester.pump();
      expect(find.text('Total weight: 362 g'), findsOneWidget);
      await tester.tap(find.byTooltip('Increase weight per serving'));
      await tester.pump();
      expect(find.text('Total weight: 364 g'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, '1');
      await tester.pump();
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byTooltip('Decrease weight per serving'),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );

      await tester.enterText(find.byType(TextField).last, '100');
      await tester.pump();

      expect(find.text('Total weight: 200 g'), findsOneWidget);
      expect(find.text('Use library weight (182 g)'), findsOneWidget);
      expect(find.text('Nutrition for 200 g'), findsOneWidget);
      expect(find.text('104 kcal'), findsOneWidget);
      expect(find.text('52 kcal per serving'), findsNothing);
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      expect(baseline.servingSizeGrams, 182);
      expect(baseline.nutrition.energyKcal, 95);
      expect(result!.amount, 2);
      expect(result!.servingSizeGrams, 100);
      expect(result!.nutrition.energyKcal, closeTo(104.4, 0.1));
    },
  );

  testWidgets('guards invalid weights and accepts decimal grams', (
    tester,
  ) async {
    FoodEntry? result;
    await pumpSheet(
      tester,
      action: FoodQuantityAction.updateSelection,
      initialAmount: 2,
      onResult: (value) => result = value,
    );

    final updateButton = find.widgetWithText(FilledButton, 'Save changes');
    await tester.enterText(find.byType(TextField).last, '0');
    await tester.pump();
    expect(tester.widget<FilledButton>(updateButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField).last, '');
    await tester.pump();
    expect(tester.widget<FilledButton>(updateButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField).last, '100.5');
    await tester.pump();
    expect(find.text('Total weight: 201 g'), findsOneWidget);
    expect(tester.widget<FilledButton>(updateButton).onPressed, isNotNull);

    await tester.tap(updateButton);
    await tester.pumpAndSettle();
    expect(result!.servingSizeGrams, 100.5);
  });

  testWidgets('reset restores baseline nutrition and keeps quantity', (
    tester,
  ) async {
    final baseline = apple();
    final overridden = rescaleFoodAmount(baseline, 100 / 182)
      ..amount = 1
      ..servingSizeGrams = 100;
    FoodEntry? result;
    await pumpSheet(
      tester,
      food: overridden,
      baselineFood: baseline,
      action: FoodQuantityAction.updateSelection,
      initialAmount: 2,
      onResult: (value) => result = value,
    );

    expect(find.text('Default serving: 182 g'), findsNothing);
    expect(find.text('Total weight: 200 g'), findsOneWidget);
    await tester.tap(find.text('Use default weight (182 g)'));
    await tester.pump();

    expect(find.text('Total weight: 364 g'), findsOneWidget);
    expect(find.text('190 kcal'), findsOneWidget);
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(result!.amount, 2);
    expect(result!.servingSizeGrams, 182);
    expect(result!.nutrition.energyKcal, 190);
    expect(overridden.servingSizeGrams, 100);
    expect(baseline.servingSizeGrams, 182);
  });

  testWidgets('unknown baseline keeps quantity editing available', (
    tester,
  ) async {
    final source = apple();
    FoodEntry? result;
    await pumpSheet(
      tester,
      food: source,
      baselineFood: source,
      action: FoodQuantityAction.updateSelection,
      initialAmount: 2,
      gramsKnown: false,
      baselineGramsKnown: false,
      onResult: (value) => result = value,
    );

    final updateButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Save changes'),
    );
    expect(updateButton.onPressed, isNotNull);
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(result!.amount, 2);
    expect(result!.nutrition.energyKcal, 190);
    expect(source.amount, 1);
  });

  testWidgets('keeps household units at the amount input end', (tester) async {
    await pumpSheet(tester, food: apple()..unit = 'cup');

    expect(find.text('cup'), findsOneWidget);
  });

  testWidgets('keeps unknown nutrition values descriptive', (tester) async {
    final food = apple()
      ..nutrition.unavailableNutrients = {
        'energyKcal',
        'protein',
        'carbs',
        'fat',
      };
    await pumpSheet(
      tester,
      food: food,
      action: FoodQuantityAction.updateSelection,
      initialAmount: 2,
      gramsKnown: false,
      baselineGramsKnown: false,
    );

    expect(find.text('Nutrition for 2 medium'), findsOneWidget);
    expect(find.text('— kcal'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(3));
    expect(find.text('Nutrition information unavailable'), findsOneWidget);
  });

  testWidgets('invalid direct amounts disable adding', (tester) async {
    await pumpSheet(tester);

    await tester.enterText(find.byType(TextField), '0');
    await tester.pump();

    expect(find.text('Enter an amount greater than zero'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Add to Snack'),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('invalid source amounts cannot be added', (tester) async {
    await pumpSheet(tester, food: apple()..amount = double.nan);

    expect(find.text('Enter an amount greater than zero'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Add to Snack'),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('dismissal returns no food and German action is localized', (
    tester,
  ) async {
    FoodEntry? result = apple();
    await pumpSheet(
      tester,
      locale: const Locale('de'),
      onResult: (value) => result = value,
    );

    expect(find.text('Zu Snack hinzufügen'), findsOneWidget);
    await tester.tap(find.byTooltip('Schließen'));
    await tester.pumpAndSettle();

    expect(result, isNull);
  });
}
