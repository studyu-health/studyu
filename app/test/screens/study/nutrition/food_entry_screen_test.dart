import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/screens/study/nutrition/food_entry_screen.dart';
import 'package:studyu_app/screens/study/nutrition/food_search_screen.dart';
import 'package:studyu_app/screens/study/nutrition/portion_options.dart';
import 'package:studyu_app/screens/study/nutrition/template_view_model.dart';
import 'package:studyu_app/util/nutrition_food_snapshots.dart';
import 'package:studyu_core/core.dart';

import 'fake_nutrition_food_repository.dart';

Widget foodEntryApp({
  FoodEntry? existingFood,
  bool showSearchAction = true,
  Locale locale = const Locale('en'),
  bool historicalMode = false,
  bool isExternalLibraryCopy = false,
  String? mealLabel,
  TemplateViewModel? templateViewModel,
  ValueChanged<FoodEntry?>? onResult,
}) => ChangeNotifierProvider.value(
  value: AppState(),
  child: MaterialApp(
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    locale: locale,
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () async {
              final result = await Navigator.of(context).push<FoodEntry>(
                FoodEntryScreen.route(
                  existingFood: existingFood,
                  showSearchAction: showSearchAction,
                  historicalMode: historicalMode,
                  isExternalLibraryCopy: isExternalLibraryCopy,
                  mealLabel: mealLabel,
                  templateViewModel: templateViewModel,
                ),
              );
              onResult?.call(result);
            },
            child: const Text('Open food'),
          ),
        ),
      ),
    ),
  ),
);

Future<void> openFoodEntry(
  WidgetTester tester, {
  FoodEntry? existingFood,
  bool showSearchAction = true,
  Locale locale = const Locale('en'),
  bool historicalMode = false,
  bool isExternalLibraryCopy = false,
  String? mealLabel,
  TemplateViewModel? templateViewModel,
  ValueChanged<FoodEntry?>? onResult,
}) async {
  await tester.pumpWidget(
    foodEntryApp(
      existingFood: existingFood,
      showSearchAction: showSearchAction,
      locale: locale,
      historicalMode: historicalMode,
      isExternalLibraryCopy: isExternalLibraryCopy,
      mealLabel: mealLabel,
      templateViewModel: templateViewModel,
      onResult: onResult,
    ),
  );
  await tester.tap(find.text('Open food'));
  await tester.pumpAndSettle();
}

FoodEntry existingOffFood(Map<String, dynamic> originalValues) {
  return FoodEntry(
    id: 'off-food',
    foodId: 'off-food-definition',
    foodVersionId: 'off-food-version',
    entryType: FoodEntryType.brandedProduct,
    name: 'Original product',
    brandName: 'Brand',
    description: 'Source description',
    amount: 1,
    unit: 'bar',
    servingSizeGrams: 42,
    portionReference: 'one bar',
    portionEstimationMethod: PortionEstimationMethod.standardUnit,
    portionState: PortionState.asServed,
    yieldFactor: 0.9,
    ediblePortion: 0.8,
    nutrition: NutritionProfile(
      energyKcal: 200,
      protein: 5,
      carbs: 20,
      fat: 10,
      sugars: 8,
      fiber: 3,
      saturatedFat: 4,
      transFat: 0.5,
      cholesterol: 7,
      sodium: 100,
      waterContent: 12,
      micros: {'iron': 2},
    ),
    foodCode: 'off-code',
    externalId: 'off-external-id',
    source: FoodSource.openfoodfacts,
    confidenceScore: 0.73,
    templateId: 'template-id',
    createdAt: DateTime.utc(2025, 1, 2, 3, 4),
    modifiedAt: DateTime.utc(2025, 2, 3),
    originalValues: originalValues,
    parentEntryId: 'parent-recipe-id',
    preparationDetails: PreparationDetails(
      rawWeight: 100,
      cookedWeight: 80,
      yieldFactor: 0.8,
      preparationMethod: 'baked',
      retentionFactors: {'protein': 0.9},
    ),
    componentFoods: [
      FoodComposition(
        id: 'composition-id',
        parentEntryId: 'recipe-id',
        foodId: 'ingredient-id',
        amount: 1,
        unit: 'piece',
      ),
    ],
  );
}

Finder inputWithLabel(String label) => find
    .ancestor(
      of: find.textContaining(label),
      matching: find.byType(TextFormField),
    )
    .first;

Finder decoratorWithLabel(String label) => find.byWidgetPredicate(
  (widget) =>
      widget is InputDecorator &&
      widget.decoration.labelText?.contains(label) == true,
);

class _TrackingTemplateRepository() extends FakeNutritionFoodRepository {
  int saveCalls = 0;

  @override
  Future<SavedFoodTemplate> saveTemplate({
    required String subjectId,
    required String name,
    required FoodEntry food,
    List<String>? tags,
    String? expectedVersionId,
  }) {
    saveCalls++;
    return super.saveTemplate(
      subjectId: subjectId,
      name: name,
      food: food,
      tags: tags,
      expectedVersionId: expectedVersionId,
    );
  }
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  test(
    'manual servings require a consistent conversion for generic measures',
    () {
      final food = existingOffFood({})
        ..source = FoodSource.manual
        ..unit = 'serving'
        ..servingSizeGrams = 100;
      expect(portionOptionsFor(food), isEmpty);
      food.portionConversion = const PortionConversion(
        source: PortionConversionSource.userDefined,
        mlPerUnit: 200,
      );
      expect(portionOptionsFor(food), isEmpty);
      food.servingSizeGrams = 0;
      expect(
        {
          for (final option in portionOptionsFor(food))
            option.unit: option.size,
        },
        {'ml': 1, 'serving': 200, 'measure:tbsp': 15, 'measure:tsp': 5},
      );
    },
  );

  for (final volume in [false, true]) {
    testWidgets('weight override replaces conversion (volume: $volume)', (
      tester,
    ) async {
      final food = existingOffFood({})
        ..unit = 'serving'
        ..servingSizeGrams = volume ? 0 : 35
        ..portionConversion = PortionConversion(
          source: PortionConversionSource.sourceServing,
          gramsPerUnit: volume ? null : 35,
          mlPerUnit: volume ? 200 : null,
        );
      FoodEntry? result;
      await openFoodEntry(
        tester,
        existingFood: food,
        onResult: (value) => result = value,
      );
      await tester.enterText(
        inputWithLabel(l10n.nutrition_values_are_for),
        '40',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final saved = FoodEntry.fromJson(result!.toJson());
      expect(saved.servingSizeGrams, 40);
      expect(saved.portionConversion?.toJson(), {
        'source': 'userDefined',
        'gramsPerUnit': 40,
      });
    });
  }

  testWidgets(
    'manual serving labels use the edited weight, not the reference',
    (tester) async {
      final food = existingOffFood({})
        ..source = FoodSource.manual
        ..unit = 'serving'
        ..servingSizeGrams = 40
        ..portionReference = '1 scoop (40 g)'
        ..portionConversion = const PortionConversion(
          source: PortionConversionSource.userDefined,
          gramsPerUnit: 40,
        );
      FoodEntry? result;
      await openFoodEntry(
        tester,
        existingFood: food,
        onResult: (value) => result = value,
      );
      await tester.enterText(
        inputWithLabel(l10n.nutrition_values_are_for),
        '60',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final serving = defaultPortionOption(portionOptionsFor(result!));
      expect(serving.optionLabel(l10n), contains('60 g'));
      expect(serving.totalLabel(l10n, 1), contains('60 g'));
      expect(serving.totalLabel(l10n, 2), contains('120 g'));
      expect(serving.optionLabel(l10n), isNot(contains('40 g')));
      expect(serving.totalLabel(l10n, 2), isNot(contains('40 g')));
    },
  );

  testWidgets('legacy gram labels keep the serving conversion editable', (
    tester,
  ) async {
    final food = existingOffFood({})
      ..unit = 'g'
      ..amount = 2
      ..servingSizeGrams = 100;
    await openFoodEntry(tester, existingFood: food, mealLabel: 'Lunch');

    expect(inputWithLabel(l10n.nutrition_servings_required), findsOneWidget);
    final grams = tester.widget<TextFormField>(
      inputWithLabel(l10n.nutrition_values_are_for),
    );
    expect(double.parse(grams.controller!.text), 100);
  });

  testWidgets(
    'library editor defines a default without changing the nutrient basis',
    (tester) async {
      final food = existingOffFood({})
        ..unit = 'g'
        ..servingSizeGrams = 1;
      FoodEntry? result;
      await openFoodEntry(
        tester,
        existingFood: food,
        onResult: (value) => result = value,
      );
      await tester.tap(find.text(l10n.food_quantity_own_portion));
      await tester.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.first, 'Bowl');
      await tester.enterText(fields.last, '55');
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.food_quantity_use_portion));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final option = defaultPortionOption(portionOptionsFor(result!));
      expect(option.reference, 'Bowl');
      expect(option.size, 55);
      expect(result!.unit, 'g');
      expect(result!.nutrition.energyKcal, food.nutrition.energyKcal);
      expect(food.originalValues, isEmpty);
    },
  );

  testWidgets(
    'remembering a portion before sync saves only the original food',
    (tester) async {
      final food = existingOffFood({})
        ..templateId = null
        ..unit = 'g'
        ..servingSizeGrams = 1
        ..portionReference = null
        ..amount = 100;
      final model = TemplateViewModel(
        userId: 'subject',
        repository: FakeNutritionFoodRepository(),
      );
      addTearDown(model.dispose);
      FoodEntry? result;
      await openFoodEntry(
        tester,
        existingFood: food,
        mealLabel: 'Lunch',
        templateViewModel: model,
        onResult: (value) => result = value,
      );
      await tester.enterText(inputWithLabel(l10n.food_name), 'Selection only');
      await tester.enterText(inputWithLabel(l10n.energy_kcal), '3');
      await tester.tap(find.text(l10n.food_quantity_choose_unit));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.food_quantity_own_portion));
      await tester.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.first, 'Bowl');
      await tester.enterText(fields.last, '50');
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.food_quantity_use_portion));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(model.foodTemplates, isEmpty);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final saved = model.foodTemplates.single.prototype;
      expect(saved.name, food.name);
      expect(saved.nutrition.energyKcal, 2);
      expect(defaultPortionOption(portionOptionsFor(saved)).reference, 'Bowl');
      expect(result!.name, 'Selection only');
      expect(result!.nutrition.energyKcal, 150);
      expect(result!.originalValues, isNot(contains(savedPortionKey)));
    },
  );

  testWidgets(
    'a custom portion requires a nonblank name even after collapsing advanced options',
    (tester) async {
      final food = existingOffFood({loggedVolumeKey: 125})
        ..unit = 'custom:glass'
        ..servingSizeGrams = 0
        ..portionReference = 'Glass';
      FoodEntry? result;
      await openFoodEntry(
        tester,
        existingFood: food,
        mealLabel: 'Lunch',
        onResult: (value) => result = value,
      );
      final advanced = find.text(l10n.advanced_options);
      await tester.ensureVisible(advanced);
      await tester.tap(advanced);
      await tester.pumpAndSettle();
      final field = inputWithLabel(l10n.portion_reference);
      await tester.ensureVisible(field);
      await tester.enterText(field, '  ');
      await tester.ensureVisible(advanced);
      await tester.tap(advanced);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(result, isNull);
      await tester.tap(advanced);
      await tester.pumpAndSettle();
      await tester.ensureVisible(field);
      await tester.enterText(field, '  Cup  ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(result!.portionReference, 'Cup');
      expect(loggedCustomPortionSize(result!), 125);
    },
  );

  testWidgets('name-only edits retain unknown and partial nutrients', (
    tester,
  ) async {
    final food = existingOffFood({})
      ..nutrition.unavailableNutrients = {'protein', 'transFat', 'micros.iron'}
      ..nutrition.partialNutrients = {'energyKcal'};
    FoodEntry? result;
    await openFoodEntry(
      tester,
      existingFood: food,
      onResult: (value) => result = value,
    );
    final proteinField = tester.widget<TextFormField>(
      inputWithLabel(l10n.protein),
    );
    expect(proteinField.controller!.text, isEmpty);
    await tester.enterText(inputWithLabel(l10n.food_name), 'Renamed');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(result!.nutrition.unavailableNutrients, {
      'protein',
      'transFat',
      'micros.iron',
    });
    expect(result!.nutrition.partialNutrients, {'energyKcal'});
    expect(result!.nutrition.protein, 5);
    expect(food.nutrition.protein, 5);
    expect(food.name, 'Original product');
  });

  testWidgets('manual entered zero is known and blank fields are unknown', (
    tester,
  ) async {
    FoodEntry? result;
    await openFoodEntry(
      tester,
      historicalMode: true,
      onResult: (value) => result = value,
    );
    await tester.enterText(inputWithLabel(l10n.food_name), 'Zero food');
    await tester.enterText(inputWithLabel(l10n.energy_kcal), '0');
    await tester.enterText(inputWithLabel(l10n.protein), '0');
    await tester.tap(find.text(l10n.save));
    await tester.pumpAndSettle();
    expect(result!.nutrition.energyKcal, 0);
    expect(result!.nutrition.isKnown('energyKcal'), isTrue);
    expect(result!.nutrition.isKnown('protein'), isTrue);
    expect(
      result!.nutrition.unavailableNutrients,
      containsAll([
        'carbs',
        'fat',
        'sugars',
        'fiber',
        'saturatedFat',
        'sodium',
        'transFat',
        'cholesterol',
        'waterContent',
      ]),
    );
  });

  testWidgets('comma decimals retain the complete value in German', (
    tester,
  ) async {
    const locale = Locale('de');
    final german = lookupAppLocalizations(locale);
    FoodEntry? result;
    await openFoodEntry(
      tester,
      locale: locale,
      existingFood: existingOffFood({}),
      onResult: (value) => result = value,
    );
    final energy = inputWithLabel(german.energy_kcal);
    final weight = inputWithLabel(german.nutrition_values_are_for);
    final save = find.byType(FloatingActionButton);
    await tester.enterText(energy, '1,5,5');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.byType(FoodEntryScreen), findsOneWidget);

    await tester.enterText(energy, '1,5');
    await tester.enterText(weight, '12,5');
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(result?.nutrition.energyKcal, 1.5);
    expect(result?.servingSizeGrams, 12.5);
  });

  testWidgets('shows database search outside the search flow', (tester) async {
    await openFoodEntry(tester);

    expect(find.byTooltip('Search Food Database'), findsOneWidget);
  });

  testWidgets('does not open nested search from the search flow', (
    tester,
  ) async {
    await openFoodEntry(tester, showSearchAction: false);

    expect(find.byTooltip('Search Food Database'), findsNothing);
  });

  testWidgets('current recall can add a food without saving to the library', (
    tester,
  ) async {
    final repository = _TrackingTemplateRepository();
    final templates = TemplateViewModel(
      userId: 'subject',
      repository: repository,
    );
    addTearDown(templates.dispose);
    FoodEntry? result;

    await openFoodEntry(
      tester,
      mealLabel: 'Dinner',
      templateViewModel: templates,
      onResult: (value) => result = value,
    );
    await tester.enterText(inputWithLabel(l10n.food_name), 'Soup');
    await tester.tap(
      find.widgetWithText(FilledButton, 'Save and add to Dinner'),
    );
    await tester.pumpAndSettle();

    expect(result?.name, 'Soup');
    expect(result?.templateId, isNull);
    expect(repository.saveCalls, 0);
  });

  testWidgets(
    'historical search saves reusable food after opt-in and returns selection',
    (tester) async {
      final repository = _TrackingTemplateRepository();
      FoodSearchSelection? result;
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: AppState(),
          child: MaterialApp(
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            locale: const Locale('en'),
            home: Builder(
              builder: (context) => Scaffold(
                body: FilledButton(
                  onPressed: () async {
                    result = await FoodSearchScreen.show(
                      context,
                      mealLabel: 'Dinner',
                      historicalMode: true,
                      repository: repository,
                    );
                  },
                  child: const Text('Open search'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open search'));
      await tester.pumpAndSettle();
      final createFood = find.text('Create food');
      expect(createFood, findsOneWidget);
      expect(find.text('Create meal'), findsNothing);

      await tester.tap(createFood);
      await tester.pumpAndSettle();
      final saveToMyItems = find.widgetWithText(
        CheckboxListTile,
        'Save item to library',
      );
      expect(tester.widget<CheckboxListTile>(saveToMyItems).value, isFalse);
      await tester.tap(saveToMyItems);
      await tester.pump();
      expect(find.byTooltip('Search Food Database'), findsNothing);

      await tester.enterText(inputWithLabel(l10n.food_name), 'Historical soup');
      await tester.tap(
        find.widgetWithText(FilledButton, 'Save and add to Dinner'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add 1 item to Dinner'));
      await tester.pumpAndSettle();

      expect(repository.saveCalls, 1);
      expect(result?.foods.single.name, 'Historical soup');
      expect(result?.foods.single.templateId, isNotNull);
    },
  );

  testWidgets(
    'historical manual food returns an occurrence without a Library write',
    (tester) async {
      final repository = _TrackingTemplateRepository();
      final templateViewModel = TemplateViewModel(
        userId: 'subject',
        repository: repository,
      );
      FoodEntry? result;

      await openFoodEntry(
        tester,
        historicalMode: true,
        mealLabel: 'Dinner',
        templateViewModel: templateViewModel,
        onResult: (value) => result = value,
      );

      expect(
        tester
            .widget<CheckboxListTile>(
              find.widgetWithText(CheckboxListTile, 'Save item to library'),
            )
            .value,
        isFalse,
      );

      await tester.enterText(inputWithLabel(l10n.food_name), 'One-off soup');
      await tester.tap(
        find.widgetWithText(FilledButton, 'Save and add to Dinner'),
      );
      await tester.pumpAndSettle();

      expect(repository.saveCalls, 0);
      expect(result?.name, 'One-off soup');
      final saved = FoodEntry.fromJson(result!.toJson());
      final options = portionOptionsFor(saved);
      expect(saved.unit, 'serving');
      expect(defaultPortionOption(options).unit, 'serving');
      expect(
        {for (final option in options) option.unit: option.size},
        {
          'g': 1,
          'serving': 100,
          'measure:handful': null,
          'measure:tbsp': null,
          'measure:tsp': null,
        },
      );
      expect(result?.templateId, isNull);
    },
  );

  testWidgets('external copy mode exposes review and save semantics', (
    tester,
  ) async {
    final existingFood = existingOffFood(const {
      'image_front_small_url': 'https://images.openfoodfacts.org/product.jpg',
    });
    FoodEntry? result;

    await openFoodEntry(
      tester,
      existingFood: existingFood,
      showSearchAction: false,
      isExternalLibraryCopy: true,
      onResult: (value) => result = value,
    );

    expect(find.text('Review food'), findsOneWidget);
    expect(find.text('Save to Library'), findsOneWidget);
    expect(
      find.textContaining('Your edits apply to the saved copy.'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextFormField).first, 'Copied product');
    await tester.tap(find.widgetWithText(FilledButton, 'Save to Library'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.name, 'Copied product');
    expect(result!.id, existingFood.id);
    expect(result!.foodId, existingFood.foodId);
    expect(result!.foodVersionId, existingFood.foodVersionId);
    expect(result!.foodCode, existingFood.foodCode);
    expect(result!.externalId, existingFood.externalId);
    expect(result!.source, existingFood.source);
    expect(result!.originalValues, equals(existingFood.originalValues));
  });

  testWidgets('normal editing of imported food does not show copy mode', (
    tester,
  ) async {
    await openFoodEntry(
      tester,
      existingFood: existingOffFood(const {}),
      showSearchAction: false,
    );

    expect(find.text('Review food'), findsNothing);
    expect(find.text('Save to Library'), findsNothing);
    expect(find.text('Edit food'), findsOneWidget);
  });

  testWidgets('discarding external copy returns no result', (tester) async {
    FoodEntry? result;
    await openFoodEntry(
      tester,
      existingFood: existingOffFood(const {}),
      showSearchAction: false,
      isExternalLibraryCopy: true,
      onResult: (value) => result = value,
    );

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(result, isNull);
  });

  testWidgets('editing preserves food identity and source provenance', (
    tester,
  ) async {
    const imageUrl = 'https://images.openfoodfacts.org/product.jpg';
    final originalValues = <String, dynamic>{
      'image_front_small_url': imageUrl,
      'source_name': 'Open Food Facts',
      'nested': {'value': 'keep'},
    };
    final existingFood = existingOffFood(originalValues);
    FoodEntry? result;

    await openFoodEntry(
      tester,
      existingFood: existingFood,
      onResult: (value) => result = value,
    );

    await tester.enterText(inputWithLabel(l10n.food_name), 'Edited product');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.name, 'Edited product');
    expect(result!.id, existingFood.id);
    expect(result!.createdAt, existingFood.createdAt);
    expect(result!.modifiedAt, isNotNull);
    expect(result!.modifiedAt, isNot(existingFood.modifiedAt));
    expect(result!.foodCode, existingFood.foodCode);
    expect(result!.externalId, existingFood.externalId);
    expect(result!.source, existingFood.source);
    expect(result!.confidenceScore, existingFood.confidenceScore);
    expect(result!.templateId, existingFood.templateId);
    expect(result!.originalValues, equals(originalValues));
    expect(result!.parentEntryId, existingFood.parentEntryId);
    expect(
      result!.preparationDetails?.toJson(),
      equals(existingFood.preparationDetails?.toJson()),
    );
    expect(
      result!.componentFoods?.map((food) => food.toJson()).toList(),
      equals(
        existingFood.componentFoods?.map((food) => food.toJson()).toList(),
      ),
    );
    expect(result!.nutrition.transFat, existingFood.nutrition.transFat);
    expect(result!.nutrition.cholesterol, existingFood.nutrition.cholesterol);
    expect(result!.nutrition.waterContent, existingFood.nutrition.waterContent);
    expect(result!.nutrition.micros, equals(existingFood.nutrition.micros));

    (result!.originalValues['nested'] as Map<String, dynamic>)['value'] =
        'changed';
    result!.preparationDetails!.retentionFactors['protein'] = 0.1;
    result!.componentFoods!.single.amount = 2;
    result!.nutrition.micros['iron'] = 1;

    expect(
      (existingFood.originalValues['nested'] as Map<String, dynamic>)['value'],
      'keep',
    );
    expect(existingFood.preparationDetails!.retentionFactors['protein'], 0.9);
    expect(existingFood.componentFoods!.single.amount, 1);
    expect(existingFood.nutrition.micros['iron'], 2);
  });

  testWidgets('missing or malformed image values render no product image', (
    tester,
  ) async {
    await openFoodEntry(tester, existingFood: existingOffFood(const {}));
    expect(find.byType(Image), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await openFoodEntry(
      tester,
      existingFood: existingOffFood(const {'image_front_small_url': 42}),
    );
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('failed product image leaves no empty space', (tester) async {
    await openFoodEntry(
      tester,
      existingFood: existingOffFood(const {
        'image_front_small_url': 'https://example.invalid/image.jpg',
      }),
    );
    final nameField = inputWithLabel(l10n.food_name);
    final failedImageFieldTop = tester.getTopLeft(nameField).dy;

    await tester.pageBack();
    await tester.pumpAndSettle();
    await openFoodEntry(tester, existingFood: existingOffFood(const {}));
    final absentImageFieldTop = tester.getTopLeft(nameField).dy;

    expect(failedImageFieldTop, absentImageFieldTop);
  });

  testWidgets('uses themed cards and unfilled field decorations', (
    tester,
  ) async {
    await openFoodEntry(tester, existingFood: existingOffFood(const {}));

    expect(
      tester
          .widget<InputDecorator>(decoratorWithLabel(l10n.food_name))
          .decoration
          .filled,
      isNot(true),
    );

    final detailedNutrition = find.text(l10n.detailed_nutrition);
    await tester.ensureVisible(detailedNutrition);
    await tester.tap(detailedNutrition);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<InputDecorator>(decoratorWithLabel('Fiber'))
          .decoration
          .filled,
      isNot(true),
    );
  });
}
