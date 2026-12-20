import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/util/nutrition_food_snapshots.dart';
import 'package:studyu_core/core.dart';

void main() {
  test(
    'availability survives normalization, replacement and nested hydration',
    () {
      final leaf =
          _food(
              id: 'leaf',
              foodId: 'leaf-food',
              versionId: 'leaf-v1',
              name: 'Leaf',
              amount: 2,
              energy: 20,
            )
            ..nutrition.unavailableNutrients = {'protein', 'micros.iron'}
            ..nutrition.partialNutrients = {'energyKcal'};
      FoodEntry meal(String id, FoodEntry component, double amount) =>
          _food(
              id: id,
              foodId: '$id-food',
              versionId: '$id-v1',
              name: id,
              amount: amount,
              energy: 20,
            )
            ..entryType = FoodEntryType.meal
            ..componentFoods = [_composition('$id-component', id, component, 0)]
            ..componentSnapshots = [component];
      final nested = FoodEntry.fromJson(
        meal('outer', meal('inner', leaf, 1), 3).toJson(),
      );
      final flattened = flattenNutritionFoodEntries([nested]);
      expect(flattened.single.amount, 6);
      expect(flattened.single.nutrition.energyKcal, 60);
      expect(flattened.single.nutrition.unavailableNutrients, {
        'protein',
        'micros.iron',
      });
      expect(flattened.single.nutrition.partialNutrients, {'energyKcal'});
      final definition = normalizeNutritionFoodDefinition(leaf);
      expect(definition.nutrition.energyKcal, 10);
      final replaced = applyNutritionFoodSnapshot(leaf, definition);
      expect(replaced.nutrition.energyKcal, 20);
      expect(
        replaced.nutrition.unavailableNutrients,
        leaf.nutrition.unavailableNutrients,
      );
      expect(replaced.nutrition.partialNutrients, {'energyKcal'});
      expect(leaf.nutrition.energyKcal, 20);
      expect(leaf.amount, 2);
    },
  );

  test(
    'definition normalization converts occurrence nutrition to one serving',
    () {
      final occurrence = _food(
        id: 'entry',
        foodId: 'food',
        versionId: 'version',
        name: 'Apple',
        amount: 2,
        energy: 200,
      )..nutrition.micros = {'iron': 4};

      final definition = normalizeNutritionFoodDefinition(occurrence);

      expect(definition.amount, 1);
      expect(definition.nutrition.energyKcal, 100);
      expect(definition.nutrition.protein, 0.5);
      expect(definition.nutrition.micros, {'iron': 2});
      expect(occurrence.amount, 2);
      expect(occurrence.nutrition.energyKcal, 200);
      expect(
        () => normalizeNutritionFoodDefinition(
          _food(
            id: 'invalid',
            foodId: 'food',
            versionId: 'version',
            name: 'Invalid',
            amount: 0,
            energy: 0,
          ),
        ),
        throwsArgumentError,
      );
    },
  );

  test(
    'definition replacement preserves logged identity and serving state',
    () {
      final logged =
          _food(
              id: 'entry',
              foodId: 'food',
              versionId: 'old-version',
              name: 'Old',
              amount: 2,
              energy: 200,
            )
            ..unit = 'logged servings'
            ..servingSizeGrams = 80
            ..portionReference = 'logged reference'
            ..templateId = 'template'
            ..modifiedAt = DateTime.utc(2026, 7, 15, 9)
            ..parentEntryId = 'meal';
      final definition =
          _food(
              id: 'definition-snapshot',
              foodId: 'food',
              versionId: 'new-version',
              name: 'New',
              amount: 1,
              energy: 150,
            )
            ..unit = 'new serving'
            ..servingSizeGrams = 120
            ..portionReference = 'new reference'
            ..originalValues = const {'reusable': true};

      final updated = applyNutritionFoodSnapshot(logged, definition);

      expect(updated.id, 'entry');
      expect(updated.foodId, 'food');
      expect(updated.foodVersionId, 'new-version');
      expect(updated.name, 'New');
      expect(updated.amount, 2);
      expect(updated.unit, logged.unit);
      expect(updated.servingSizeGrams, logged.servingSizeGrams);
      expect(updated.portionReference, logged.portionReference);
      expect(updated.originalValues, {'reusable': true});
      expect(updated.templateId, 'template');
      expect(updated.createdAt, logged.createdAt);
      expect(updated.modifiedAt, logged.modifiedAt);
      expect(updated.parentEntryId, 'meal');
      expect(updated.nutrition.energyKcal, 200);
    },
  );

  group('custom volume snapshots', () {
    FoodEntry glasses({double? mlPerUnit = 125}) =>
        _food(
            id: 'entry',
            foodId: 'juice',
            versionId: 'old',
            name: 'Juice',
            amount: 2,
            energy: 50,
          )
          ..unit = 'custom:glass'
          ..servingSizeGrams = 0
          ..portionReference = 'Glass'
          ..portionEstimationMethod = PortionEstimationMethod.householdMeasure
          ..portionConversion = PortionConversion(
            source: PortionConversionSource.userDefined,
            mlPerUnit: mlPerUnit,
          )
          ..originalValues = const {
            savedPortionKey: {'name': 'Private'},
            'old': true,
          };

    test('selected and propagated entries use the logged volume', () {
      final logged = glasses();
      final definition = normalizeNutritionFoodDefinition(logged)
        ..foodVersionId = 'new'
        ..amount = 100
        ..nutrition.energyKcal = 40
        ..originalValues = const {
          savedPortionKey: {'name': 'Private'},
          'new': true,
        };
      final recall = DailyRecall.withId(
        date: DateTime(2026),
        recallMode: RecallMode.realtimeRecord,
        meals: [
          MealLog.withId(
            mealType: MealType.lunch,
            timestamp: DateTime(2026),
            timezone: 'UTC',
            isSkipped: false,
            foods: [logged],
          ),
        ],
      );
      final propagated = replaceNutritionFoodSnapshots(recall, definition);
      for (final updated in [
        applyNutritionFoodSnapshot(logged, definition),
        propagated.meals.single.foods.single,
      ]) {
        expect(updated.foodVersionId, 'new');
        expect(updated.amount, 2);
        expect(updated.unit, logged.unit);
        expect(updated.portionReference, 'Glass');
        expect(updated.portionEstimationMethod, logged.portionEstimationMethod);
        expect(updated.servingSizeGrams, 0);
        expect(updated.nutrition.energyKcal, 100);
        expect(updated.portionConversion?.mlPerUnit, 125);
        expect(updated.originalValues, {'new': true});
      }
      final reversed = applyNutritionFoodSnapshot(definition, logged);
      expect(reversed.nutrition.energyKcal, 20);
      expect(reversed.portionConversion, isNull);
      expect(reversed.originalValues, {'old': true});
      expect(applyNutritionFoodSnapshot(logged, glasses()).originalValues, {
        'old': true,
      });
      expect(definition.originalValues, contains(savedPortionKey));
      expect(logged.originalValues, contains(savedPortionKey));
    });

    test(
      'unknown volumes and incompatible bases remove only the preference',
      () {
        final definition = normalizeNutritionFoodDefinition(glasses());
        for (final logged in [
          glasses()..servingSizeGrams = 50,
          glasses()
            ..unit = 'serving'
            ..portionConversion = null,
          for (final size in [null, 0.0, -1.0]) glasses(mlPerUnit: size),
        ]) {
          final expected = FoodEntry.fromJson(logged.toJson())
            ..originalValues = (Map.of(logged.originalValues)
              ..remove(savedPortionKey));
          expect(
            applyNutritionFoodSnapshot(logged, definition).toJson(),
            expected.toJson(),
          );
        }
      },
    );

    test('custom portions require a positive finite size and prefer grams', () {
      for (final size in [null, 0.0, -1.0, double.infinity, double.nan]) {
        expect(loggedCustomPortionSize(glasses(mlPerUnit: size)), isNull);
      }
      expect(loggedCustomPortionSize(glasses()..servingSizeGrams = 50), 50);
    });

    test('normalization does not depend on the custom label', () {
      final logged = glasses()..portionReference = '  ';
      expect(loggedCustomPortionSize(logged), 125);
      final normalized = normalizeNutritionFoodDefinition(logged);
      expect(normalized.unit, 'ml');
      expect(normalized.nutrition.energyKcal, closeTo(0.2, 1e-10));
    });
  });

  group('USDA snapshot replacement', () {
    final logged =
        _food(
            id: 'entry',
            foodId: 'food',
            versionId: 'old',
            name: 'Oil',
            amount: 2,
            energy: 150,
          )
          ..source = FoodSource.usda
          ..unit = 'household:id:1'
          ..servingSizeGrams = 15
          ..portionReference = '1 tablespoon'
          ..portionEstimationMethod = PortionEstimationMethod.householdMeasure
          ..originalValues = {
            'foodPortions': [
              {'id': 1, 'gramWeight': 15, 'modifier': 'tablespoon'},
            ],
          };

    for (final grams in [20.0, 0.0]) {
      test('same household unit takes the definition even at $grams g', () {
        final definition = normalizeNutritionFoodDefinition(logged)
          ..servingSizeGrams = grams
          ..portionReference = '1 spoon'
          ..portionEstimationMethod = PortionEstimationMethod.userWeighted
          ..nutrition.energyKcal = 100
          ..originalValues = {'foodPortions': []};

        final updated = applyNutritionFoodSnapshot(logged, definition);

        expect(updated.unit, 'household:id:1');
        expect(updated.amount, 2);
        expect(updated.servingSizeGrams, grams);
        expect(updated.portionReference, '1 spoon');
        expect(
          updated.portionEstimationMethod,
          PortionEstimationMethod.userWeighted,
        );
        expect(updated.nutrition.energyKcal, 200);
        expect(updated.originalValues, logged.originalValues);
      });
    }

    test('different household units require two known weights', () {
      final definition = normalizeNutritionFoodDefinition(logged)
        ..unit = 'household:id:2'
        ..servingSizeGrams = 0
        ..portionReference = '1 teaspoon'
        ..nutrition.energyKcal = 50;
      expect(
        applyNutritionFoodSnapshot(logged, definition).toJson(),
        logged.toJson(),
      );

      definition.servingSizeGrams = 5;
      final updated = applyNutritionFoodSnapshot(logged, definition);
      expect(updated.unit, logged.unit);
      expect(updated.servingSizeGrams, 15);
      expect(updated.portionReference, logged.portionReference);
      expect(updated.nutrition.energyKcal, 300);
    });

    test('gram entries keep rows missing from the definition', () {
      final grams = FoodEntry.fromJson(logged.toJson())
        ..unit = 'g'
        ..amount = 30
        ..servingSizeGrams = 1
        ..portionReference = null;
      final definition = normalizeNutritionFoodDefinition(grams)
        ..originalValues = {'fdcId': 1};
      final updated = applyNutritionFoodSnapshot(grams, definition);
      expect(updated.originalValues, {'fdcId': 1, ...logged.originalValues});
    });
  });

  test('entry-specific replacement leaves same-food siblings unchanged', () {
    final selected = _food(
      id: 'selected-entry',
      foodId: 'food',
      versionId: 'old-version',
      name: 'Selected old',
      amount: 2,
      energy: 200,
    );
    final sibling = _food(
      id: 'sibling-entry',
      foodId: 'food',
      versionId: 'old-version',
      name: 'Sibling old',
      amount: 3,
      energy: 300,
    );
    final recall = DailyRecall(
      id: 'recall',
      date: DateTime.utc(2026, 7, 15),
      recallMode: RecallMode.realtimeRecord,
      entryStartedAt: DateTime.utc(2026, 7, 15, 8),
      meals: [
        MealLog(
          id: 'meal',
          mealType: MealType.breakfast,
          mealContext: MealContext.home,
          timePrecision: MealOccurrenceTimePrecision.unknown,
          timezone: 'UTC',
          isSkipped: false,
          foods: [selected, sibling],
        ),
      ],
    );
    final definition = _food(
      id: 'definition-snapshot',
      foodId: 'food',
      versionId: 'new-version',
      name: 'New',
      amount: 1,
      energy: 150,
    );

    final updated = replaceNutritionFoodSnapshots(
      recall,
      definition,
      entryId: selected.id,
    );

    expect(updated.meals.single.foods.first.name, 'New');
    expect(updated.meals.single.foods.last.name, 'Sibling old');
    expect(updated.meals.single.foods.last.foodVersionId, 'old-version');
  });

  test(
    'composite normalization keeps ordered components on a one-serving basis',
    () {
      final first = _food(
        id: 'first-entry',
        foodId: 'first',
        versionId: 'first-v1',
        name: 'First',
        amount: 2,
        energy: 100,
      );
      final second = _food(
        id: 'second-entry',
        foodId: 'second',
        versionId: 'second-v1',
        name: 'Second',
        amount: 4,
        energy: 200,
      );
      final creatorResult =
          _food(
              id: 'meal-snapshot',
              foodId: 'meal-definition',
              versionId: 'meal-v1',
              name: 'Meal',
              amount: 2,
              energy: 300,
            )
            ..entryType = FoodEntryType.meal
            ..componentFoods = [
              _composition('first-composition', 'meal-snapshot', first, 0)
                ..amount = 1,
              _composition('second-composition', 'meal-snapshot', second, 1)
                ..amount = 2,
            ]
            ..componentSnapshots = [first, second];

      final definition = normalizeCompositeNutritionFoodDefinition(
        creatorResult,
      );
      final selected = applyNutritionFoodSnapshot(
        _food(
          id: 'selected-meal',
          foodId: 'meal-definition',
          versionId: 'meal-v1',
          name: 'Old',
          amount: 2,
          energy: 0,
        )..entryType = FoodEntryType.meal,
        definition,
      );
      final current = applyNutritionFoodSnapshot(
        _food(
          id: 'current-meal',
          foodId: 'meal-definition',
          versionId: 'meal-v1',
          name: 'Old',
          amount: 3,
          energy: 0,
        )..entryType = FoodEntryType.meal,
        definition,
      );

      expect(definition.amount, 1);
      expect(definition.nutrition.energyKcal, 150);
      expect(definition.componentFoods!.map((component) => component.foodId), [
        'first',
        'second',
      ]);
      expect(definition.componentFoods!.map((component) => component.amount), [
        1,
        2,
      ]);
      expect(
        definition.componentSnapshots!.map((component) => component.amount),
        [1, 2],
      );
      expect(
        definition.componentSnapshots!.map(
          (component) => component.nutrition.energyKcal,
        ),
        [50, 100],
      );
      expect(selected.amount, 2);
      expect(selected.nutrition.energyKcal, 300);
      expect(current.amount, 3);
      expect(current.nutrition.energyKcal, 450);
      expect(creatorResult.amount, 2);
      expect(creatorResult.componentFoods!.first.amount, 1);
    },
  );

  test('flattening recursively expands saved meals with serving scaling', () {
    final leaf = _food(
      id: 'leaf-entry',
      foodId: 'leaf',
      versionId: 'leaf-v1',
      name: 'Leaf',
      amount: 1,
      energy: 50,
    );
    final nested =
        _food(
            id: 'nested-entry',
            foodId: 'nested',
            versionId: 'nested-v1',
            name: 'Nested',
            amount: 1,
            energy: 50,
          )
          ..entryType = FoodEntryType.meal
          ..componentFoods = [
            _composition('nested-component', 'nested-entry', leaf, 0),
          ]
          ..componentSnapshots = [leaf];
    final meal =
        _food(
            id: 'meal-entry',
            foodId: 'meal',
            versionId: 'meal-v1',
            name: 'Meal',
            amount: 2,
            energy: 100,
          )
          ..entryType = FoodEntryType.meal
          ..componentFoods = [
            _composition('meal-component', 'meal-entry', nested, 0),
          ]
          ..componentSnapshots = [nested];

    final flattened = flattenNutritionFoodEntries([meal]);

    expect(flattened, hasLength(1));
    expect(flattened.single.foodId, 'leaf');
    expect(flattened.single.amount, 2);
    expect(flattened.single.nutrition.energyKcal, 100);

    final definition = normalizeCompositeNutritionFoodDefinition(meal);
    expect(definition.componentSnapshots, hasLength(1));
    expect(
      definition.componentSnapshots!.every(
        (food) => food.entryType != FoodEntryType.meal,
      ),
      isTrue,
    );
  });

  test('reusable occurrence normalization keeps scaled ingredient amounts', () {
    final food = _food(
      id: 'food-entry',
      foodId: 'food',
      versionId: 'food-v1',
      name: 'Food',
      amount: 1,
      energy: 50,
    );
    final occurrence =
        _food(
            id: 'meal-entry',
            foodId: 'meal',
            versionId: 'meal-v1',
            name: 'Meal',
            amount: 2,
            energy: 100,
          )
          ..entryType = FoodEntryType.meal
          ..templateId = 'template'
          ..componentFoods = [_composition('component', 'meal-entry', food, 0)]
          ..componentSnapshots = [food];

    final definition = normalizeCompositeNutritionFoodDefinition(occurrence);

    expect(definition.amount, 1);
    expect(definition.componentFoods!.single.amount, 1);
    expect(definition.componentSnapshots!.single.amount, 1);
    expect(definition.componentSnapshots!.single.nutrition.energyKcal, 50);
  });

  test('flattening rejects incomplete nested snapshots', () {
    final meal =
        _food(
            id: 'meal-entry',
            foodId: 'meal',
            versionId: 'meal-v1',
            name: 'Meal',
            amount: 1,
            energy: 0,
          )
          ..entryType = FoodEntryType.meal
          ..componentFoods = [
            FoodComposition.withId(
              parentEntryId: 'meal-entry',
              foodId: 'missing',
              amount: 1,
              unit: 'serving',
            ),
          ]
          ..componentSnapshots = [];

    expect(
      () => flattenNutritionFoodEntries([meal]),
      throwsA(isA<StateError>()),
    );
  });

  test('saved meal component snapshots are replaced but not cascaded', () {
    final oldComponent = _food(
      id: 'component-entry',
      foodId: 'component',
      versionId: 'component-v1',
      name: 'Component old',
      amount: 1,
      energy: 50,
    );
    final loggedMeal = _food(
      id: 'meal-entry',
      foodId: 'meal-definition',
      versionId: 'meal-v1',
      name: 'Meal old',
      amount: 1,
      energy: 50,
    )..componentSnapshots = [oldComponent];
    final newComponent = FoodEntry.fromJson(oldComponent.toJson())
      ..name = 'Component embedded in meal v2';
    final mealDefinition = FoodEntry.fromJson(loggedMeal.toJson())
      ..id = 'meal-snapshot'
      ..foodVersionId = 'meal-v2'
      ..name = 'Meal new'
      ..componentSnapshots = [newComponent];

    final updated = applyNutritionFoodSnapshot(loggedMeal, mealDefinition);

    expect(updated.foodVersionId, 'meal-v2');
    expect(
      updated.componentSnapshots!.single.name,
      'Component embedded in meal v2',
    );
    expect(oldComponent.name, 'Component old');
  });
}

FoodComposition _composition(
  String id,
  String parentEntryId,
  FoodEntry food,
  int sortOrder,
) => FoodComposition(
  id: id,
  parentEntryId: parentEntryId,
  foodId: food.foodId,
  amount: food.amount,
  unit: food.unit,
  sortOrder: sortOrder,
);

FoodEntry _food({
  required String id,
  required String foodId,
  required String versionId,
  required String name,
  required double amount,
  required double energy,
}) => FoodEntry(
  id: id,
  foodId: foodId,
  foodVersionId: versionId,
  entryType: FoodEntryType.singleIngredient,
  name: name,
  amount: amount,
  unit: 'serving',
  servingSizeGrams: 100,
  portionEstimationMethod: PortionEstimationMethod.standardUnit,
  portionState: PortionState.asServed,
  nutrition: NutritionProfile(
    energyKcal: energy,
    protein: 1,
    carbs: 2,
    fat: 3,
    sugars: 0,
    fiber: 0,
    saturatedFat: 0,
    transFat: 0,
    cholesterol: 0,
    sodium: 0,
    waterContent: 0,
    micros: const {},
  ),
  source: FoodSource.manual,
  confidenceScore: 1,
  createdAt: DateTime.utc(2026, 7, 15),
  originalValues: const {},
);
