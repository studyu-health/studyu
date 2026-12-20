import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/screens/study/nutrition/food_search_screen.dart';
import 'package:studyu_app/screens/study/nutrition/meal_entry_screen_helper.dart';
import 'package:studyu_core/core.dart' as studyu;

void main() {
  test(
    'selection tracks known partial zero independently of missing calories',
    () {
      final store = FoodSelectionStore();
      final known = food(id: 'zero', calories: 0);
      final missing = food(id: 'unknown', calories: 999)
        ..nutrition.unavailableNutrients = {'energyKcal'};
      store
        ..addOrIncrement('zero', known)
        ..addOrIncrement('unknown', missing);
      expect(store.knownCalories(), 0);
      expect(store.hasKnownCalories, isTrue);
      expect(store.unknownCaloriesCount, 1);
      expect(store.materialize().last.nutrition.isKnown('energyKcal'), isFalse);
      store.delete('zero');
      expect(store.hasKnownCalories, isFalse);
      final partial = food(id: 'partial', calories: 0)
        ..nutrition.partialNutrients = {'energyKcal'};
      store.addOrIncrement('partial', partial);
      expect(store.hasKnownCalories, isTrue);
      expect(store.unknownCaloriesCount, 2);
      expect(
        store.materialize().last.nutrition.isPartial('energyKcal'),
        isTrue,
      );
    },
  );

  test('selection store combines quantities and materializes scaled food', () {
    final store = FoodSelectionStore();
    final entry = food(id: 'apple', calories: 95);

    store
      ..addOrIncrement('apple', entry)
      ..addOrIncrement('apple', entry);

    expect(store.itemCount, 1);
    expect(store.servingCount, 2);
    expect(store.knownCalories(), 190);
    expect(store.materialize().single.amount, 2);

    store.decrement('apple');
    expect(store.itemFor('apple')?.quantity, 1);

    store.decrement('apple');
    expect(store.isEmpty, isTrue);
  });

  for (final (unit, gramsPerUnit) in [('g', 1.0), ('ml', 0.0)]) {
    for (final seeded in [false, true]) {
      test('steps by 10 $unit for ${seeded ? 'seeded' : 'fresh'} items', () {
        final store = FoodSelectionStore();
        final entry = food(id: 'apple', calories: 60)
          ..unit = unit
          ..amount = 120
          ..servingSizeGrams = gramsPerUnit;
        final key = canonicalFoodSelectionKey(entry);
        if (seeded) {
          store.seed([entry]);
        } else {
          store.addOrIncrement(key, entry);
        }
        store.increment(key);
        expect(store.materialize().single.amount, 130);
        expect(store.knownCalories(), closeTo(65, 0.000001));
        store.decrement(key);
        expect(store.materialize().single.amount, 120);
        store.addOrIncrement(key, entry);
        expect(store.materialize().single.amount, 130);

        store.replaceBase(
          key,
          rescaleFoodAmount(entry, 20),
          caloriesKnown: true,
        );
        store.decrement(key);
        expect(store.materialize().single.amount, 10);
        expect(store.itemFor(key)!.canDecrement, isFalse);
        store.decrement(key);
        expect(store.isEmpty, isTrue);
      });
    }
  }

  test('only validated manual servings use half steps', () {
    for (final size in [null, 50.0, 100.0]) {
      final entry = food(id: 'apple');
      if (size != null) {
        entry.portionConversion = studyu.PortionConversion(
          source: studyu.PortionConversionSource.userDefined,
          gramsPerUnit: size,
        );
      }
      final store = FoodSelectionStore()
        ..addOrIncrement('apple', entry)
        ..increment('apple');
      expect(store.materialize().single.amount, size == 100 ? 1.5 : 2);
      store.decrement('apple');
      expect(store.materialize().single.amount, 1);
      expect(store.itemFor('apple')!.canDecrement, size == 100);
    }
  });

  for (final unit in ['package', 'serving']) {
    test('increments a renamed $unit after switching from grams', () {
      final entry = food(id: 'bar', source: studyu.FoodSource.openfoodfacts)
        ..unit = 'g'
        ..amount = 70
        ..servingSizeGrams = 1
        ..originalValues = {
          'serving_quantity': 35,
          'serving_quantity_unit': 'g',
          'product_quantity': 70,
          'product_quantity_unit': 'g',
        };
      final store = FoodSelectionStore()..addOrIncrement('bar', entry);
      final switched = cloneFoodEntry(entry)
        ..unit = unit
        ..amount = unit == 'package' ? 1 : 2
        ..servingSizeGrams = unit == 'package' ? 70 : 35;
      store.replaceBase('bar', switched, caloriesKnown: true);
      switched.portionReference = 'My $unit';
      store
        ..replaceBase('bar', switched, caloriesKnown: true)
        ..increment('bar');
      final result = store.materialize().single;
      expect(result.unit, unit);
      expect(result.amount, switched.amount + 0.5);
      expect(result.nutrition.energyKcal, unit == 'package' ? 150 : 125);
    });
  }

  test('selection weight override retains baseline, scales, and resets', () {
    final store = FoodSelectionStore();
    final entry = food(id: 'apple', calories: 95);
    store
      ..addOrIncrement('apple', entry)
      ..addOrIncrement('apple', entry);

    final weighedServing = rescaleFoodAmount(entry, 0.5)
      ..amount = 1
      ..servingSizeGrams = 50;
    store.replaceBase(
      'apple',
      rescaleFoodAmount(weighedServing, 2),
      caloriesKnown: true,
      gramsKnown: true,
    );

    final item = store.itemFor('apple')!;
    expect(entry.servingSizeGrams, 100);
    expect(entry.nutrition.energyKcal, 95);
    expect(item.baselineFood.servingSizeGrams, 100);
    expect(item.baselineFood.nutrition.energyKcal, 95);
    expect(item.baseFood.servingSizeGrams, 50);
    expect(item.baseFood.nutrition.energyKcal, 47.5);
    expect(item.quantity, 2);
    expect(item.servingWeightOverridden, isTrue);

    store.increment('apple');
    final materialized = store.materialize().single;
    expect(materialized.amount, 3);
    expect(materialized.servingSizeGrams, 50);
    expect(materialized.nutrition.energyKcal, 142.5);

    store.replaceBase(
      'apple',
      rescaleFoodAmount(item.baselineFood, 3),
      caloriesKnown: true,
      gramsKnown: true,
    );
    expect(item.quantity, 3);
    expect(item.baseFood.servingSizeGrams, 100);
    expect(item.baseFood.nutrition.energyKcal, 95);
    expect(item.servingWeightOverridden, isFalse);
  });

  test('unknown baseline detects custom weight and survives removal undo', () {
    final store = FoodSelectionStore();
    final entry = food(id: 'apple');
    store.addOrIncrement('apple', entry, gramsKnown: false);

    store.replaceBase(
      'apple',
      entry..servingSizeGrams = 80,
      caloriesKnown: true,
      gramsKnown: true,
    );
    final removed = store.itemFor('apple')!;
    expect(removed.baselineGramsKnown, isFalse);
    expect(removed.servingWeightOverridden, isTrue);

    store.delete('apple');
    store.restore(removed);

    final restored = store.itemFor('apple')!;
    expect(restored.baselineGramsKnown, isFalse);
    expect(restored.baselineFood.servingSizeGrams, 100);
    expect(restored.baseFood.servingSizeGrams, 80);
    expect(restored.quantity, 1);
    expect(restored.servingWeightOverridden, isTrue);
  });

  test('canonical key prefers template and external identities', () {
    expect(
      canonicalFoodSelectionKey(
        food(id: 'local', templateId: 'template-id', externalId: 'external-id'),
      ),
      'template:template-id',
    );
    expect(
      canonicalFoodSelectionKey(
        food(id: 'local', source: studyu.FoodSource.usda, externalId: '123'),
      ),
      'usda:id:123',
    );
  });

  test('template lookup only shares a compatible unit basis', () {
    final serving = food(id: 'apple', templateId: 'apple');
    final store = FoodSelectionStore()..seed([serving]);
    final weighed = duplicateFoodEntry(serving)
      ..unit = 'g'
      ..servingSizeGrams = 1;
    final weighedKey = canonicalFoodSelectionKey(weighed);
    expect(
      store.itemFor(store.keyForFoodDefinition(weighed, weighedKey)),
      isNull,
    );
    store.addOrIncrement(weighedKey, weighed);
    final volume = duplicateFoodEntry(serving)
      ..unit = 'ml'
      ..servingSizeGrams = 0;
    final volumeKey = canonicalFoodSelectionKey(volume);
    expect(
      store.itemFor(store.keyForFoodDefinition(volume, volumeKey)),
      isNull,
    );
  });

  test('copies of a recent manual food share one selection item', () {
    final store = FoodSelectionStore();
    final recent = food(id: 'apple', calories: 95);
    final first = duplicateFoodEntry(recent);
    final second = duplicateFoodEntry(recent);

    store
      ..addOrIncrement(canonicalFoodSelectionKey(first), first)
      ..addOrIncrement(canonicalFoodSelectionKey(second), second);

    expect(store.itemFor(canonicalFoodSelectionKey(recent))?.quantity, 2);
    expect(store.materialize().single.amount, 2);
    expect(store.knownCalories(), 190);
    expect(
      canonicalFoodSelectionKey(food(id: 'another-apple')),
      isNot(canonicalFoodSelectionKey(recent)),
    );
  });
}

studyu.FoodEntry food({
  required String id,
  double calories = 100,
  String? templateId,
  String? externalId,
  studyu.FoodSource source = studyu.FoodSource.manual,
}) => studyu.FoodEntry(
  id: id,
  foodId: '$id-definition',
  foodVersionId: '$id-version',
  entryType: studyu.FoodEntryType.singleIngredient,
  name: 'Apple',
  amount: 1,
  unit: 'serving',
  servingSizeGrams: 100,
  portionEstimationMethod: studyu.PortionEstimationMethod.standardUnit,
  portionState: studyu.PortionState.asServed,
  nutrition: studyu.NutritionProfile(
    energyKcal: calories,
    protein: 1,
    carbs: 1,
    fat: 1,
    sugars: 0,
    fiber: 0,
    saturatedFat: 0,
    transFat: 0,
    cholesterol: 0,
    sodium: 0,
    waterContent: 0,
    micros: const {},
  ),
  templateId: templateId,
  externalId: externalId,
  source: source,
  confidenceScore: 1,
  createdAt: DateTime.utc(2024),
  originalValues: const {},
);
