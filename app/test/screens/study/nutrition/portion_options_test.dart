import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/usda_models.dart';
import 'package:studyu_app/screens/study/nutrition/food_item_components.dart';
import 'package:studyu_app/screens/study/nutrition/food_search_screen.dart';
import 'package:studyu_app/util/nutrition_food_snapshots.dart';
import 'package:studyu_core/core.dart';

void main() {
  final de = lookupAppLocalizations(const Locale('de'));
  test(
    'USDA translates only the leading measure and keeps the raw reference',
    () {
      final food = convertUsdaToFoodEntry(
        UsdaFoodItem(
          fdcId: 1,
          dataType: 'SR Legacy',
          foodPortions: [
            UsdaFoodPortion(id: 1, amount: 1, gramWeight: 81, modifier: 'cup'),
            UsdaFoodPortion(
              id: 2,
              amount: 0.33,
              gramWeight: 27,
              modifier: 'cup',
            ),
            UsdaFoodPortion(
              id: 3,
              amount: 1,
              gramWeight: 150,
              modifier: 'cup, sliced',
            ),
            UsdaFoodPortion(
              id: 4,
              gramWeight: 244,
              portionDescription: 'cup (8 fl oz)',
            ),
            UsdaFoodPortion(
              id: 5,
              gramWeight: 118,
              measureUnit: 'undetermined',
              modifier: 'medium (7" to 7-7/8" long)',
            ),
            UsdaFoodPortion(id: 6, gramWeight: 32, modifier: 'slice'),
            UsdaFoodPortion(id: 7, gramWeight: 4.5, modifier: 'tsp'),
            UsdaFoodPortion(id: 8, gramWeight: 4.5, modifier: 'teaspoon'),
            UsdaFoodPortion(id: 9, modifier: 'cup'),
            UsdaFoodPortion(id: 10, gramWeight: 0, modifier: 'slice'),
          ],
        ),
      );
      final options = portionOptionsFor(food);
      expect(options.skip(9).map((o) => o.unit), ['measure:tbsp']);
      expect(defaultPortionOption(options).unit, 'g');
      expect(options[1].optionLabel(de), 'Cup (US) (81 g)');
      expect(options[2].grams, 27);
      expect(options[2].reference, '0.33 cup');
      expect(options[2].label(de), '0,33 Cup (US)');
      expect(options[2].totalLabel(de, 2), '2 × 0,33 Cup (US) · 54 g');
      expect(options[3].unit, 'household:id:3');
      expect(options[3].totalLabel(de, 2), '2 Cups (US), sliced (300 g)');
      expect(options[4].label(de), 'Cup (US) (8 fl oz)');
      expect(
        options[5].totalLabel(de, 2),
        '2 × medium (7" to 7-7/8" long) · 236 g',
      );
      expect(options[6].label(de), 'Scheibe');
      expect(options[7].label(de), 'TL');
      expect(options[8].label(de), 'TL');
      expect(
        options[8].label(lookupAppLocalizations(const Locale('ko'))),
        '작은술',
      );
    },
  );

  for (final (fdcId, id, grams, description, modifier) in [
    (168789, 83785, 142.0, '1 cup', 'cup'),
    (168790, 83786, 141.0, '1 cup', null),
    (168796, 83793, 141.0, '1 cup', 'cup'),
    (169239, 84494, 94.0, '1 package', 'package'),
  ]) {
    test('USDA $fdcId uses one portion for a zero amount', () {
      final food = convertUsdaToFoodEntry(
        UsdaFoodItem(
          fdcId: fdcId,
          dataType: 'SR Legacy',
          foodPortions: [
            UsdaFoodPortion(
              id: id,
              amount: 0,
              gramWeight: grams,
              portionDescription: description,
              modifier: modifier,
            ),
          ],
        ),
      );
      final option = portionOptionsFor(food)[1];
      expect(option.grams, grams);
      expect(option.reference, description);
      expect(option.label(de), modifier == 'package' ? 'package' : 'Cup (US)');
      if (description == '1 cup') {
        expect(
          option.totalLabel(de, 2),
          '2 Cups (US) (${(2 * grams).toInt()} g)',
        );
      }
    });
  }

  test('USDA skips portions without a positive row ID', () {
    final options = householdOptions([
      for (final id in [null, 0, -1, 42])
        <String, dynamic>{
          'id': id,
          'sequenceNumber': 1,
          'amount': -1,
          'gramWeight': 15,
          'modifier': 'tablespoon',
        },
    ]);
    expect(options.single.unit, 'household:id:42');
    expect(options.single.label(de), 'EL');
  });

  FoodEntry off(
    String? text,
    double? size,
    double package, {
    String basis = 'g',
    String? servingUnit,
  }) => convertUsdaToFoodEntry(UsdaFoodItem(foodNutrients: [], fdcId: 1))
    ..source = FoodSource.openfoodfacts
    ..unit = basis
    ..servingSizeGrams = basis == 'g' ? 1 : 0
    ..originalValues = {
      'serving_size': text,
      'serving_quantity': size,
      'serving_quantity_unit': servingUnit ?? basis,
      'product_quantity': package,
      'product_quantity_unit': basis,
    };

  for (final (label, size, basis) in [
    ('35g', 35.0, 'g'),
    ('40.0g', 40.0, 'g'),
    ('71,4g', 71.4, 'g'),
    ('250ml', 250.0, 'ml'),
    ('40 gram', 40.0, 'g'),
    ('35gr', 35.0, 'g'),
  ]) {
    test('quantity-only $label uses the localized serving label', () {
      final options = portionOptionsFor(off(label, size, size, basis: basis));
      expect(options.where((o) => o.kind != PortionKind.measure), hasLength(2));
      final serving = defaultPortionOption(options);
      expect(serving.label(de), 'Portion');
      expect(serving.label(de, 2), 'Portionen');
      expect(serving.size, size);
      expect(serving.reference, label);
    });
  }
  for (final (label, size, package, basis) in [
    ('36 g = 1 Scheibe', 36.0, 400.0, 'g'),
    ('62.5 g (1 tranche)', 62.5, 500.0, 'g'),
    ('1 glass (200 ml)', 200.0, 900.0, 'ml'),
  ]) {
    test('$label stays raw and shows the total for multiples', () {
      final entry = off(label, size, package, basis: basis);
      final serving = defaultPortionOption(portionOptionsFor(entry));
      expect(serving.optionLabel(de), label);
      entry
        ..unit = serving.unit
        ..portionReference = serving.reference
        ..servingSizeGrams = serving.grams
        ..amount = 2;
      expect(
        foodTotalPortion(de, entry, 1),
        '2 × $label · ${(size * 2).toInt()} $basis',
      );
      expect(foodTotalGrams(entry, 1), basis == 'g' ? size * 2 : null);
    });
  }
  test('a saved portion takes precedence only on its own basis', () {
    const portion = {
      'name': 'Glass',
      'unit': 'custom:glass',
      'basis': 'ml',
      'size': 150,
    };
    final liquid = off('35ml', 35, 1000, basis: 'ml')
      ..originalValues[savedPortionKey] = portion;
    final options = portionOptionsFor(liquid);
    expect(options.first.unit, 'custom:glass');
    expect(defaultPortionOption(options).size, 150);
    expect(options.first.grams, 0);
    final solid = off('35g', 35, 1000)
      ..originalValues[savedPortionKey] = portion;
    expect(defaultPortionOption(portionOptionsFor(solid)).unit, 'serving');
  });

  test('100 g remains available, but does not become the default', () {
    final options = portionOptionsFor(off('100.0g', 100, 500));
    expect(options[1].suspicious, isTrue);
    expect(defaultPortionOption(options).unit, 'g');
  });
  test('SPAR bar offers a package without a serving', () {
    final options = portionOptionsFor(off(null, null, 25));
    expect(options.map((o) => o.unit), [
      'g',
      'package',
      'measure:handful',
      'measure:tbsp',
      'measure:tsp',
    ]);
    expect(options[1].totalLabel(de, 1), '1 Packung (25 g)');
    expect(defaultPortionOption(options).unit, 'g');
  });
  test('olive oil in ml ignores a gram serving', () {
    final options = portionOptionsFor(
      off('100 g', 100, 1000, basis: 'ml', servingUnit: 'g'),
    );
    expect(options.map((o) => o.unit), [
      'ml',
      'package',
      'measure:tbsp',
      'measure:tsp',
    ]);
    expect(options.skip(2).map((o) => o.size), [15, 5]);
    expect(options.every((o) => o.grams == 0), isTrue);
    expect(defaultPortionOption(options).unit, 'ml');
  });
  test(
    'specific measures replace generic measures before volume resolution',
    () {
      final liquid = off('1 tablespoon (12 ml)', 12, 1000, basis: 'ml')
        ..originalValues[savedPortionKey] = {
          'name': 'TL',
          'unit': 'custom:tea',
          'basis': 'ml',
          'size': 6,
        };
      final options = portionOptionsFor(liquid);
      expect(options.map((o) => o.unit), [
        'custom:tea',
        'ml',
        'serving',
        'package',
      ]);
      expect(options.first.size, 6);
      expect(options[2].size, 12);
    },
  );
  test(
    'USDA tablespoon replaces the generic option without assuming density',
    () {
      final food = convertUsdaToFoodEntry(
        UsdaFoodItem(
          fdcId: 2,
          foodPortions: [
            UsdaFoodPortion(id: 1, modifier: 'tablespoon', gramWeight: 13.5),
          ],
        ),
      );
      final options = portionOptionsFor(food);
      expect(options.map((o) => o.unit), [
        'g',
        'household:id:1',
        'measure:handful',
        'measure:tsp',
      ]);
      expect(options[1].grams, 13.5);
      expect(options.last.size, isNull);
    },
  );
  test('a personal spoon replaces the logged generic option', () {
    final logged = off(null, null, 250)
      ..unit = 'measure:tbsp'
      ..servingSizeGrams = 0
      ..originalValues[savedPortionKey] = {
        'unit': 'custom:spoon',
        'name': 'EL',
        'basis': 'g',
        'size': 12,
      };
    final options = portionOptionsFor(logged);
    expect(options.map((option) => option.unit), contains('custom:spoon'));
    expect(options.map((option) => option.unit), isNot(contains(logged.unit)));
    expect(foodTotalPortion(de, logged, 1), contains('EL (–)'));
  });

  for (final unit in ['serving', 'package']) {
    test('volume conversions scale between tablespoons and $unit', () {
      final serving = off(null, null, 200, basis: 'ml')
        ..unit = unit
        ..amount = 1
        ..portionConversion = const PortionConversion(
          source: PortionConversionSource.sourceServing,
          mlPerUnit: 200,
        )
        ..nutrition.energyKcal = 100;
      final spoons = off(null, null, 200, basis: 'ml')
        ..unit = 'measure:tbsp'
        ..amount = 2
        ..portionConversion = const PortionConversion(
          source: PortionConversionSource.volumeDefinition,
          mlPerUnit: 15,
        );
      final updated = applyNutritionFoodSnapshot(spoons, serving);
      expect(updated.nutrition.energyKcal, 15);
      serving.nutrition.energyKcal = 0;
      final reversed = applyNutritionFoodSnapshot(serving, updated);
      expect(reversed.nutrition.energyKcal, 100);
      expect(reversed.portionConversion?.mlPerUnit, 200);
    });
  }

  test('snapshot edits preserve measure volumes and skip unknown weights', () {
    final definition = off(null, null, 250, basis: 'ml')
      ..amount = 100
      ..nutrition.energyKcal = 50;
    final logged = off(null, null, 250, basis: 'ml')
      ..amount = 2
      ..unit = 'measure:tbsp'
      ..portionConversion = const PortionConversion(
        source: PortionConversionSource.volumeDefinition,
        mlPerUnit: 15,
      );
    final updated = applyNutritionFoodSnapshot(logged, definition);
    expect(updated.nutrition.energyKcal, 15);
    expect(updated.portionConversion?.mlPerUnit, 15);
    expect(updated.unit, 'measure:tbsp');
    expect(normalizeNutritionFoodDefinition(updated).nutrition.energyKcal, 0.5);
    logged.portionConversion = const PortionConversion(
      source: PortionConversionSource.none,
    );
    expect(
      applyNutritionFoodSnapshot(logged, definition).toJson(),
      logged.toJson(),
    );
  });
  test('USDA uses the household text and structured gram weight', () {
    final food = convertUsdaToFoodEntry(
      UsdaFoodItem(
        foodNutrients: [],
        fdcId: 1,
        servingSize: 35,
        servingSizeUnit: 'g',
        householdServingFullText: '1 bar',
      ),
    );
    final option = defaultPortionOption(portionOptionsFor(food));
    expect(option.optionLabel(de), '1 bar · 35 g');
    expect(food.portionReference, '1 bar');
  });
  test('unknown weights leave a mixed-unit occurrence unchanged', () {
    final logged = off('15 ml', 15, 1500, basis: 'ml')..amount = 15;
    final definition = off('15 ml', 15, 1500, basis: 'ml')
      ..unit = 'package'
      ..amount = 1
      ..nutrition.energyKcal = 600;
    final before = logged.toJson();
    expect(applyNutritionFoodSnapshot(logged, definition).toJson(), before);
  });
  for (final reference in ['105 g', 'Family pack']) {
    test('a package labeled $reference preserves the logged grams', () {
      final logged = off('35g', 35, 105)
        ..amount = 70
        ..portionEstimationMethod = PortionEstimationMethod.userWeighted;
      final definition = off('35g', 35, 105)
        ..unit = 'package'
        ..amount = 1
        ..servingSizeGrams = 105
        ..portionReference = reference
        ..portionEstimationMethod = PortionEstimationMethod.standardUnit
        ..nutrition.energyKcal = 483;
      final updated = applyNutritionFoodSnapshot(logged, definition);
      expect(updated.amount, 70);
      expect(updated.unit, 'g');
      expect(updated.servingSizeGrams, 1);
      expect(updated.portionReference, isNull);
      expect(
        updated.portionEstimationMethod,
        PortionEstimationMethod.userWeighted,
      );
      expect(updated.nutrition.energyKcal, closeTo(322, 0.001));
    });
  }
}
