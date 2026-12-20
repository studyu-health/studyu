import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/screens/study/nutrition/food_entry_screen.dart';
import 'package:studyu_app/screens/study/nutrition/meal_creator_screen.dart';
import 'package:studyu_app/screens/study/nutrition/nutrition_food_repository.dart';
import 'package:studyu_app/screens/study/nutrition/template_view_model.dart';
import 'package:studyu_app/util/nutrition_food_snapshots.dart';
import 'package:studyu_core/core.dart';

import 'fake_nutrition_food_repository.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('zero quantity cannot add food while editing a meal', (
    tester,
  ) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final viewModel = TemplateViewModel(
      userId: 'subject',
      repository: FakeNutritionFoodRepository(),
    );
    addTearDown(viewModel.dispose);
    await _pump(
      tester,
      () => MealCreatorScreen.route(existingMeal: _mealWithFoods([])),
      (_) {},
      viewModel,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.nutrition_add_food_manually));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, l10n.food_name),
      'Ingredient',
    );
    await tester.enterText(
      find.widgetWithText(TextField, l10n.nutrition_quantity_short),
      '0',
    );
    final add = find.widgetWithText(FilledButton, l10n.add);
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();

    expect(find.text(l10n.food_quantity_invalid_amount), findsOneWidget);
    expect(
      tester
          .widget<FloatingActionButton>(find.byType(FloatingActionButton))
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('ingredient amounts distinguish grams from legacy servings', (
    tester,
  ) async {
    final viewModel = TemplateViewModel(
      userId: 'subject',
      repository: FakeNutritionFoodRepository(),
    );
    addTearDown(viewModel.dispose);
    await _pump(
      tester,
      () => MealCreatorScreen.route(
        initialFoods: [
          _food()
            ..unit = 'g'
            ..amount = 2,
          _food()
            ..unit = 'g'
            ..amount = 0.04
            ..servingSizeGrams = 1,
        ],
        templateViewModel: viewModel,
      ),
      (_) {},
      viewModel,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 servings ·'), findsOneWidget);
    expect(find.textContaining('0.04 g ·'), findsOneWidget);
  });

  testWidgets('new meal can join a recall without writing to the library', (
    tester,
  ) async {
    final repository = _OfflineMealRepository();
    final viewModel = TemplateViewModel(
      userId: 'subject',
      repository: repository,
    );
    addTearDown(viewModel.dispose);
    FoodEntry? added;
    await _pump(
      tester,
      () => MealCreatorScreen.route(
        initialName: 'Soup',
        initialFoods: [_food(), _food()..servingSizeGrams = 0],
        templateViewModel: viewModel,
        onSavedToSelection: (food, _) => added = food,
      ),
      (_) {},
      viewModel,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(repository.writeAttempts, 0);
    expect(added!.name, 'Soup');
    expect(added!.servingSizeGrams, 0);
    expect(added!.nutrition.energyKcal, 200);
    expect(flattenNutritionFoodEntries([added!]), hasLength(2));
  });

  testWidgets('a new meal can add a manually created food through search', (
    tester,
  ) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final repository = _OfflineMealRepository();
    final viewModel = TemplateViewModel(
      userId: 'subject',
      repository: repository,
    );
    addTearDown(viewModel.dispose);
    FoodEntry? added;
    await _pump(
      tester,
      () => MealCreatorScreen.route(
        templateViewModel: viewModel,
        onSavedToSelection: (food, _) => added = food,
      ),
      (_) {},
      viewModel,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text(l10n.nutrition_add_food_manually), findsNothing);
    await tester.tap(find.text(l10n.add_food));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.add_food_action));
    await tester.pumpAndSettle();
    final editor = find.byType(FoodEntryScreen);
    await tester.enterText(
      find.descendant(
        of: editor,
        matching: find.widgetWithText(TextFormField, l10n.food_name),
      ),
      'Carrot',
    );
    await tester.enterText(
      find.descendant(
        of: editor,
        matching: find.widgetWithText(TextFormField, l10n.energy_kcal),
      ),
      '41',
    );
    await tester.tap(find.text(l10n.save));
    await tester.pumpAndSettle();
    expect(repository.writeAttempts, 0);
    expect(find.text(l10n.nutrition_per_serving), findsNothing);
    expect(find.text('Carrot'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, l10n.template_name_required),
      'Soup',
    );
    await tester.pump();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(added!.componentSnapshots!.single.name, 'Carrot');
    expect(added!.nutrition.energyKcal, 41);
    expect(added!.name, 'Soup');
  });

  testWidgets('quick add while editing keeps food and meal weights unknown', (
    tester,
  ) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final repository = FakeNutritionFoodRepository();
    final viewModel = TemplateViewModel(
      userId: 'subject',
      repository: repository,
    );
    addTearDown(viewModel.dispose);
    FoodEntry? edited;
    await _pump(
      tester,
      () => MealCreatorScreen.route(
        existingMeal: _mealWithFoods([_food()]),
        templateViewModel: viewModel,
      ),
      (value) => edited = value,
      viewModel,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.nutrition_add_food_manually));
    await tester.pumpAndSettle();
    final name = find.widgetWithText(TextField, l10n.food_name);
    await tester.ensureVisible(name);
    await tester.enterText(name, 'Unweighed food');
    final add = find.widgetWithText(FilledButton, l10n.add);
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text(l10n.nutrition_per_serving), findsOneWidget);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(edited!.servingSizeGrams, 0);
    expect(edited!.componentSnapshots!.last.servingSizeGrams, 0);
    expect(edited!.componentSnapshots!.last.name, 'Unweighed food');
  });

  testWidgets(
    'changing ingredient units updates the composition and snapshot',
    (tester) async {
      final ingredient = _food()
        ..source = FoodSource.openfoodfacts
        ..unit = 'g'
        ..amount = 25
        ..servingSizeGrams = 1
        ..originalValues = {
          'product_quantity': 25,
          'product_quantity_unit': 'g',
        };
      final repository = FakeNutritionFoodRepository();
      final templates = TemplateViewModel(
        userId: 'subject',
        repository: repository,
      );
      addTearDown(templates.dispose);
      await _pump(
        tester,
        () => MealCreatorScreen.route(
          initialName: 'Meal',
          initialFoods: [ingredient],
          templateViewModel: templates,
        ),
        (_) {},
        templates,
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final edit = find.byTooltip('Edit amount');
      await tester.ensureVisible(edit);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('package (25 g)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      final recipe = (await repository.loadTemplates('subject'))
          .single
          .prototype;
      expect(recipe.componentFoods!.single.unit, 'package');
      expect(recipe.componentFoods!.single.amount, 1);
      expect(recipe.componentSnapshots!.single.unit, 'package');
      expect(recipe.componentSnapshots!.single.servingSizeGrams, 25);
      expect(recipe.nutrition.energyKcal, 100);
    },
  );

  testWidgets('uncached SR Legacy ingredients reopen the quantity sheet', (
    tester,
  ) async {
    final ingredient = _food()
      ..source = FoodSource.usda
      ..unit = 'g'
      ..amount = 25
      ..servingSizeGrams = 1
      ..originalValues = {'dataType': 'SR Legacy', 'fdcId': 1};
    final templates = TemplateViewModel(
      userId: 'subject',
      repository: FakeNutritionFoodRepository(),
    );
    addTearDown(templates.dispose);
    await _pump(
      tester,
      () => MealCreatorScreen.route(
        initialName: 'Meal',
        initialFoods: [ingredient],
        templateViewModel: templates,
      ),
      (_) {},
      templates,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final edit = find.byTooltip('Edit amount');
    await tester.ensureVisible(edit);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(find.text('Nutrition for 25 g'), findsOneWidget);
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.textContaining('25 g · 100 kcal'), findsOneWidget);
  });

  testWidgets('ingredient quantity keeps its unit and scales nutrition', (
    tester,
  ) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final ingredient = _food()..unit = 'slice';
    final repository = FakeNutritionFoodRepository();
    final templates = TemplateViewModel(
      userId: 'subject',
      repository: repository,
    );
    addTearDown(templates.dispose);
    await _pump(
      tester,
      () => MealCreatorScreen.route(
        initialName: 'Meal',
        initialFoods: [ingredient],
        templateViewModel: templates,
      ),
      (_) {},
      templates,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final edit = find.byTooltip(l10n.food_quantity_edit_amount);
    await tester.ensureVisible(edit);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, l10n.food_quantity_amount),
      '2',
    );
    await tester.tap(find.widgetWithText(FilledButton, l10n.save));
    await tester.pumpAndSettle();
    expect(find.textContaining(l10n.kcal_value('200')), findsWidgets);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    final recipe = (await repository.loadTemplates('subject')).single.prototype;
    expect(recipe.nutrition.energyKcal, 200);
    expect(recipe.componentFoods!.single.unit, 'slice');
    expect(recipe.componentSnapshots!.single.unit, 'slice');
    expect(recipe.componentSnapshots!.single.amount, 2);
    expect(recipe.componentSnapshots!.single.nutrition.energyKcal, 200);
  });

  testWidgets('partial preparation input stays in the editor until complete', (
    tester,
  ) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final repository = FakeNutritionFoodRepository();
    final templates = TemplateViewModel(
      userId: 'subject',
      repository: repository,
    );
    addTearDown(templates.dispose);
    await _pump(
      tester,
      () => MealCreatorScreen.route(
        initialName: 'Meal',
        initialFoods: [_food()],
        templateViewModel: templates,
      ),
      (_) {},
      templates,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final preparation = find.text(l10n.nutrition_preparation_details);
    await Scrollable.ensureVisible(tester.element(preparation), alignment: 0.4);
    await tester.pumpAndSettle();
    await tester.tap(preparation);
    await tester.pumpAndSettle();
    final rawWeight = find.widgetWithText(
      TextFormField,
      l10n.nutrition_raw_weight_grams,
    );
    final cookedWeight = find.widgetWithText(
      TextFormField,
      l10n.nutrition_cooked_weight_grams,
    );
    final method = find.widgetWithText(
      TextFormField,
      l10n.nutrition_preparation_method,
    );
    await tester.enterText(rawWeight, '100');
    await tester.enterText(cookedWeight, '80');
    final save = find.byType(FloatingActionButton);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.byType(MealCreatorScreen), findsOneWidget);
    expect(await repository.loadTemplates('subject'), isEmpty);
    await tester.ensureVisible(method);
    await tester.enterText(method, 'Bake');
    await tester.tap(save);
    await tester.pumpAndSettle();

    final recipe = (await repository.loadTemplates('subject')).single.prototype;
    expect(recipe.preparationDetails?.rawWeight, 100);
    expect(recipe.preparationDetails?.cookedWeight, 80);
    expect(recipe.preparationDetails?.preparationMethod, 'Bake');
  });

  testWidgets('recipe name edits keep preparation retention factors', (
    tester,
  ) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final ingredient = _food();
    final recipe = _food()
      ..entryType = FoodEntryType.meal
      ..componentFoods = [
        FoodComposition.withId(
          parentEntryId: 'meal',
          foodId: ingredient.foodId,
          amount: 1,
          unit: ingredient.unit,
        ),
      ]
      ..componentSnapshots = [ingredient]
      ..preparationDetails = PreparationDetails(
        rawWeight: 100,
        cookedWeight: 80,
        yieldFactor: 0.8,
        preparationMethod: 'Bake',
        retentionFactors: {'protein': 0.75},
      );
    final templates = TemplateViewModel(
      userId: 'subject',
      repository: FakeNutritionFoodRepository(),
    );
    addTearDown(templates.dispose);
    FoodEntry? edited;
    await _pump(
      tester,
      () => MealCreatorScreen.route(existingMeal: recipe),
      (value) => edited = value,
      templates,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, l10n.template_name_required),
      'Renamed recipe',
    );
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(edited?.name, 'Renamed recipe');
    expect(edited?.preparationDetails?.retentionFactors, {'protein': 0.75});
  });

  testWidgets('repeat taps submit one meal template while saving', (
    tester,
  ) async {
    final repository = _PendingSaveRepository();
    final viewModel = TemplateViewModel(
      userId: 'subject',
      repository: repository,
    );
    addTearDown(viewModel.dispose);
    await _pump(
      tester,
      () => MealCreatorScreen.route(
        initialName: 'Meal',
        initialFoods: [_food()],
        templateViewModel: viewModel,
      ),
      (_) {},
      viewModel,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final save = find.byType(FloatingActionButton);
    await tester.tap(save);
    await tester.tap(save);
    await tester.pump();

    expect(repository.saveCalls, 1);
    repository.pending.complete();
    await tester.pumpAndSettle();
    expect(await repository.loadTemplates('subject'), hasLength(1));
  });

  testWidgets('save as creates a recipe separate from the logged recipe', (
    tester,
  ) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final ingredient = _food();
    final recipe = _food()
      ..entryType = FoodEntryType.meal
      ..name = 'Original'
      ..componentFoods = [
        FoodComposition.withId(
          parentEntryId: 'recipe',
          foodId: ingredient.foodId,
          amount: 1,
          unit: ingredient.unit,
        ),
      ]
      ..componentSnapshots = [ingredient];
    final repository = FakeNutritionFoodRepository();
    await repository.saveTemplate(
      subjectId: 'subject',
      name: recipe.name,
      food: recipe,
    );
    final viewModel = TemplateViewModel(
      userId: 'subject',
      repository: repository,
    );
    addTearDown(viewModel.dispose);
    await _pump(
      tester,
      () => MealCreatorScreen.route(
        existingMeal: recipe,
        editLoggedAmount: true,
        templateViewModel: viewModel,
      ),
      (_) {},
      viewModel,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(l10n.save_as_reusable_meal));
    await tester.pumpAndSettle();
    await tester.enterText(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          )
          .first,
      'Copy',
    );
    await tester.tap(find.widgetWithText(FilledButton, l10n.save_meal));
    await tester.pumpAndSettle();

    final templates = await repository.loadTemplates('subject');
    expect(templates.map((item) => item.name), ['Original', 'Copy']);
    expect(templates.last.id, isNot(recipe.foodId));
  });

  testWidgets(
    'meal creator retains known partial zero across save and reload',
    (tester) async {
      final known = _food()..nutrition.energyKcal = 0;
      final missing = _food()
        ..nutrition.energyKcal = 999
        ..nutrition.unavailableNutrients = {'energyKcal', 'protein'};
      final repository = FakeNutritionFoodRepository();
      final viewModel = TemplateViewModel(
        userId: 'subject',
        repository: repository,
      );
      addTearDown(viewModel.dispose);
      FoodEntry? result;
      await _pump(
        tester,
        () => MealCreatorScreen.route(
          initialName: 'Meal',
          initialFoods: [known, missing],
          templateViewModel: viewModel,
        ),
        (food) => result = food,
        viewModel,
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(result!.nutrition.energyKcal, 0);
      expect(result!.nutrition.isKnown('energyKcal'), isTrue);
      expect(result!.nutrition.isPartial('energyKcal'), isTrue);
      final stored = (await repository.loadTemplates('subject'))
          .single
          .prototype;
      expect(stored.nutrition.isPartial('energyKcal'), isTrue);
      expect(
        stored.componentSnapshots!.last.nutrition.isKnown('energyKcal'),
        isFalse,
      );
      expect(missing.nutrition.energyKcal, 999);
    },
  );

  testWidgets(
    'repeated meal edits preserve serving nutrition and composition',
    (tester) async {
      final ingredient = _food();
      var meal = _food()
        ..entryType = FoodEntryType.meal
        ..name = 'Soup'
        ..foodId = 'meal-definition'
        ..amount = 2
        ..nutrition.energyKcal = 200
        ..componentFoods = [
          FoodComposition.withId(
            parentEntryId: 'meal',
            foodId: ingredient.foodId,
            amount: 1,
            unit: 'serving',
            sortOrder: 0,
          ),
        ]
        ..componentSnapshots = [ingredient];
      final repository = FakeNutritionFoodRepository();
      final viewModel = TemplateViewModel(
        userId: 'subject',
        repository: repository,
      );
      addTearDown(viewModel.dispose);
      var editingLog = true;
      await _pump(
        tester,
        () => MealCreatorScreen.route(
          existingMeal: meal,
          editLoggedAmount: editingLog,
          showServings: editingLog,
        ),
        (result) => meal = result,
        viewModel,
      );

      final servingsField = find.widgetWithText(TextFormField, 'Servings *');
      for (final edit in [true, false]) {
        editingLog = edit;
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        if (editingLog) {
          await tester.enterText(servingsField, '3,5');
        } else {
          expect(servingsField, findsNothing);
        }
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        expect(meal.amount, 3.5);
        expect(meal.nutrition.energyKcal, 350);
        expect(meal.componentFoods!.single.amount, 1);
        expect(flattenNutritionFoodEntries([meal]).single.amount, 3.5);
      }
    },
  );

  testWidgets(
    'new multi-serving meal stores one-serving definition and total occurrence',
    (tester) async {
      final repository = FakeNutritionFoodRepository();
      final viewModel = TemplateViewModel(
        userId: 'subject',
        repository: repository,
      );
      addTearDown(viewModel.dispose);
      FoodEntry? result;
      await _pump(
        tester,
        () => MealCreatorScreen.route(
          initialName: 'Soup',
          initialFoods: [_food()],
          templateViewModel: viewModel,
        ),
        (food) => result = food,
        viewModel,
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final l10n = lookupAppLocalizations(const Locale('en'));
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.nutrition_servings_required),
        '2',
      );
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      expect(result!.amount, 2);
      expect(result!.nutrition.energyKcal, 100);
      expect(result!.componentFoods!.single.amount, 0.5);
      final template = (await repository.loadTemplates('subject'))
          .single
          .prototype;
      expect(template.amount, 1);
      expect(template.nutrition.energyKcal, 50);
      expect(template.componentFoods!.single.amount, 0.5);
    },
  );
}

Future<void> _pump(
  WidgetTester tester,
  MaterialPageRoute<FoodEntry> Function() route,
  void Function(FoodEntry) onResult,
  TemplateViewModel viewModel,
) => tester.pumpWidget(
  MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => AppState()),
      ChangeNotifierProvider.value(value: viewModel),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: FilledButton(
            onPressed: () async {
              final result = await Navigator.of(context).push(route());
              if (result != null) onResult(result);
            },
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  ),
);

final class _OfflineMealRepository() extends NutritionFoodRepository {
  int writeAttempts = 0;

  @override
  Future<List<SavedFoodTemplate>> loadTemplates(String subjectId) async => [];

  @override
  Future<SavedFoodTemplate> saveTemplate({
    required String subjectId,
    required String name,
    required FoodEntry food,
    List<String>? tags,
    String? expectedVersionId,
  }) {
    writeAttempts++;
    return Future.error(StateError('offline'));
  }
}

FoodEntry _mealWithFoods(List<FoodEntry> foods) {
  final meal = _food()
    ..entryType = FoodEntryType.meal
    ..name = 'Soup'
    ..componentSnapshots = foods;
  return meal
    ..componentFoods = [
      for (final food in foods)
        FoodComposition.withId(
          parentEntryId: meal.id,
          foodId: food.foodId,
          amount: food.amount,
          unit: food.unit,
        ),
    ];
}

FoodEntry _food() => FoodEntry.withId(
  entryType: FoodEntryType.singleIngredient,
  name: 'Ingredient',
  amount: 1,
  unit: 'serving',
  servingSizeGrams: 100,
  portionEstimationMethod: PortionEstimationMethod.standardUnit,
  portionState: PortionState.asServed,
  source: FoodSource.manual,
  confidenceScore: 1,
  originalValues: {},
  nutrition: NutritionProfile(
    energyKcal: 100,
    protein: 0,
    carbs: 0,
    fat: 0,
    sugars: 0,
    fiber: 0,
    saturatedFat: 0,
    transFat: 0,
    cholesterol: 0,
    sodium: 0,
    waterContent: 0,
    micros: {},
  ),
);

class _PendingSaveRepository() extends FakeNutritionFoodRepository {
  final pending = Completer<void>();
  int saveCalls = 0;

  @override
  Future<SavedFoodTemplate> saveTemplate({
    required String subjectId,
    required String name,
    required FoodEntry food,
    List<String>? tags,
    String? expectedVersionId,
  }) async {
    saveCalls++;
    await pending.future;
    return await super.saveTemplate(
      subjectId: subjectId,
      name: name,
      food: food,
      tags: tags,
      expectedVersionId: expectedVersionId,
    );
  }
}
