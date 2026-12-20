import 'package:studyu_core/core.dart';

const savedPortionKey = '_customPortion';
const loggedVolumeKey = '_customPortionMl';
// An unweighed occurrence cannot reconstruct its definition from its totals.
const measureBasisKey = '_measureNutritionPerGram';

const _manualServingKey = '_manualServing';

/// The serving is the definition. Other units describe only the logged amount.
({double size, String? reference, PortionConversionSource source})?
manualServingFor(FoodEntry food, String basis) {
  if (food.source != FoodSource.manual) return null;
  if (food.unit != 'serving') {
    final saved = food.originalValues[_manualServingKey];
    if (saved is! Map || saved['basis'] != basis) return null;
    final size = saved['size'];
    final reference = saved['reference'];
    final source = switch (saved['source']) {
      'userDefined' => PortionConversionSource.userDefined,
      'direct' => PortionConversionSource.direct,
      _ => null,
    };
    if (source == null ||
        size is! num ||
        !size.isFinite ||
        size <= 0 ||
        reference is! String?) {
      return null;
    }
    return (size: size.toDouble(), reference: reference, source: source);
  }
  final conversion = food.portionConversion;
  if (conversion == null ||
      (conversion.source != PortionConversionSource.userDefined &&
          conversion.source != PortionConversionSource.direct)) {
    return null;
  }
  final size = basis == 'g' ? conversion.gramsPerUnit : conversion.mlPerUnit;
  if (size == null ||
      !size.isFinite ||
      size <= 0 ||
      (conversion.gramsPerUnit != null && conversion.mlPerUnit != null) ||
      food.servingSizeGrams != (conversion.gramsPerUnit ?? 0)) {
    return null;
  }
  return (
    size: size,
    reference: food.portionReference,
    source: conversion.source,
  );
}

Map<String, dynamic> originalValuesForUnit(FoodEntry food, String unit) {
  final raw = Map.of(food.originalValues);
  if (food.source != FoodSource.manual) return raw;
  if (unit == 'serving') {
    raw.remove(_manualServingKey);
  } else if (food.unit == 'serving') {
    final basis = food.servingSizeGrams == 0 ? 'ml' : 'g';
    final serving = manualServingFor(food, basis);
    if (serving != null) {
      raw[_manualServingKey] = {
        'basis': basis,
        'size': serving.size,
        'reference': ?serving.reference,
        'source': serving.source.name,
      };
    }
  }
  return raw;
}

double? loggedCustomPortionSize(FoodEntry food) {
  if (!food.unit.startsWith('custom:') || food.unit.length <= 7) {
    return null;
  }
  final size = food.servingSizeGrams == 0
      ? food.originalValues[loggedVolumeKey]
      : food.servingSizeGrams;
  return size is num && size.isFinite && size > 0 ? size.toDouble() : null;
}

/// Removes library preferences from a detached occurrence and its ingredients.
void stripSavedPortions(FoodEntry food) {
  if (food.originalValues.containsKey(savedPortionKey)) {
    food.originalValues = Map.of(food.originalValues)..remove(savedPortionKey);
  }
  food.componentSnapshots?.forEach(stripSavedPortions);
}

/// Converts occurrence-scaled nutrition to a reusable basis of one unit.
FoodEntry normalizeNutritionFoodDefinition(FoodEntry occurrence) {
  final definition = FoodEntry.fromJson(occurrence.toJson());
  final occurrenceAmount = occurrence.amount;
  if (!occurrenceAmount.isFinite || occurrenceAmount <= 0) {
    throw ArgumentError.value(occurrenceAmount, 'amount');
  }
  var units = occurrenceAmount;
  // Session units belong to occurrences. Keep reusable definitions in g/ml.
  final measure = occurrence.unit.startsWith('measure:');
  final size = measure
      ? occurrence.portionConversion?.mlPerUnit
      : loggedCustomPortionSize(occurrence);
  if (measure && size == null) {
    final profile = definition.originalValues[measureBasisKey];
    definition
      ..amount = 1
      ..unit = 'g'
      ..servingSizeGrams = 1
      ..portionReference = null
      ..portionConversion = null
      ..portionEstimationMethod = PortionEstimationMethod.userWeighted
      ..nutrition = profile is Map<String, dynamic>
          ? NutritionProfile.fromJson(profile)
          : sumNutritionProfiles([])
      ..originalValues = (Map.of(definition.originalValues)
        ..remove(measureBasisKey));
    return definition;
  }
  if (size != null) {
    final volume = occurrence.servingSizeGrams == 0;
    units *= size;
    definition
      ..portionConversion = null
      ..unit = volume ? 'ml' : 'g'
      ..servingSizeGrams = volume ? 0 : 1
      ..portionReference = null
      ..portionEstimationMethod = PortionEstimationMethod.userWeighted
      ..originalValues = (Map.of(definition.originalValues)
        ..remove(loggedVolumeKey));
  }
  _scaleNutrition(definition.nutrition, 1 / units);
  return definition..amount = 1;
}

/// Expands meal occurrences into leaf food snapshots.
///
/// Saved meal components are stored on a one-serving basis. [FoodEntry.amount]
/// therefore scales every component, including components of nested meals.
List<FoodEntry> flattenNutritionFoodEntries(Iterable<FoodEntry> foods) => [
  for (final food in foods) ..._flattenFood(food, multiplier: 1),
];

List<FoodEntry> _flattenFood(FoodEntry food, {required double multiplier}) {
  if (food.entryType != FoodEntryType.meal) {
    return [_rescaleFoodAmount(food, food.amount * multiplier)];
  }
  final servings = food.amount;
  if (!servings.isFinite || servings <= 0) {
    throw StateError('Saved meal amount must be positive');
  }
  final compositions = food.componentFoods;
  final snapshots = food.componentSnapshots;
  if (compositions == null ||
      snapshots == null ||
      compositions.length != snapshots.length) {
    throw StateError('Saved meal requires complete food ingredients');
  }
  final flattened = <FoodEntry>[];
  for (var index = 0; index < compositions.length; index++) {
    final composition = compositions[index];
    final snapshot = snapshots[index];
    if (composition.foodId != snapshot.foodId) {
      throw StateError('Saved meal ingredients do not match their snapshots');
    }
    if (!composition.amount.isFinite || composition.amount <= 0) {
      throw StateError('Saved meal ingredient amount must be positive');
    }
    if (!snapshot.amount.isFinite || snapshot.amount <= 0) {
      throw StateError('Saved meal ingredient snapshot is incomplete');
    }
    final componentMultiplier =
        multiplier * servings * composition.amount / snapshot.amount;
    flattened.addAll(_flattenFood(snapshot, multiplier: componentMultiplier));
  }
  return flattened;
}

/// Converts a meal creator result to a one-serving reusable definition.
FoodEntry normalizeCompositeNutritionFoodDefinition(FoodEntry meal) {
  final servings = meal.amount;
  if (meal.entryType != FoodEntryType.meal ||
      !servings.isFinite ||
      servings <= 0) {
    throw ArgumentError.value(servings, 'amount');
  }
  final definition = normalizeNutritionFoodDefinition(meal);
  final flattened = flattenNutritionFoodEntries([definition]);
  if (flattened.isEmpty) {
    throw StateError('Saved meals require at least one food ingredient');
  }
  definition.componentFoods = [
    for (var index = 0; index < flattened.length; index++)
      FoodComposition.withId(
        parentEntryId: definition.id,
        foodId: flattened[index].foodId,
        amount: flattened[index].amount,
        unit: flattened[index].unit,
        sortOrder: index,
      ),
  ];
  definition.componentSnapshots = flattened;
  return definition;
}

({double amount, String basis})? _total(FoodEntry food) {
  if (food.servingSizeGrams > 0) {
    return (amount: food.amount * food.servingSizeGrams, basis: 'g');
  }
  final volume = food.portionConversion?.mlPerUnit;
  if (volume != null && volume > 0) {
    return (amount: food.amount * volume, basis: 'ml');
  }
  final ml = food.originalValues[loggedVolumeKey];
  if (food.unit.startsWith('custom:') && ml is num && ml > 0) {
    return (amount: food.amount * ml, basis: 'ml');
  }
  return food.unit == 'ml' ? (amount: food.amount, basis: 'ml') : null;
}

bool isUnweighedMeasure(FoodEntry food) =>
    food.unit.startsWith('measure:') && _total(food) == null;

/// An explicit library edit can refresh the per-gram basis of a selection.
/// Its logged totals remain unavailable until the participant chooses a weight.
FoodEntry applyLibraryEdit(FoodEntry logged, FoodEntry definition) {
  if (!isUnweighedMeasure(logged)) {
    return applyNutritionFoodSnapshot(logged, definition);
  }
  final gram = normalizeNutritionFoodDefinition(logged);
  final updated = applyNutritionFoodSnapshot(gram, definition);
  updated.originalValues[measureBasisKey] = updated.nutrition.toJson();
  return updated
    ..amount = logged.amount
    ..unit = logged.unit
    ..servingSizeGrams = 0
    ..portionReference = logged.portionReference
    ..portionConversion = logged.portionConversion
    ..portionEstimationMethod = logged.portionEstimationMethod
    ..nutrition = sumNutritionProfiles([]);
}

/// Applies reusable fields while retaining occurrence-owned identity/quantity.
FoodEntry applyNutritionFoodSnapshot(FoodEntry logged, FoodEntry definition) {
  final updated = FoodEntry.fromJson(definition.toJson());
  updated.originalValues = originalValuesForUnit(definition, logged.unit)
    ..remove(savedPortionKey)
    ..remove(loggedVolumeKey);
  updated.componentSnapshots?.forEach(stripSavedPortions);
  final household = logged.unit.startsWith('household:');
  if (logged.source == FoodSource.usda &&
      logged.originalValues['foodPortions'] != null &&
      (household || updated.originalValues['foodPortions'] == null)) {
    updated.originalValues['foodPortions'] =
        logged.originalValues['foodPortions'];
  }
  var quantity = logged.amount;
  var basis = definition.amount;
  if (logged.unit != definition.unit || logged.unit.startsWith('measure:')) {
    final occurrenceTotal = _total(logged);
    final definitionTotal = _total(definition);
    if (occurrenceTotal == null ||
        definitionTotal == null ||
        occurrenceTotal.basis != definitionTotal.basis ||
        !occurrenceTotal.amount.isFinite ||
        occurrenceTotal.amount <= 0 ||
        !definitionTotal.amount.isFinite ||
        definitionTotal.amount <= 0) {
      final unchanged = FoodEntry.fromJson(logged.toJson());
      stripSavedPortions(unchanged);
      return unchanged;
    }
    quantity = occurrenceTotal.amount;
    basis = definitionTotal.amount;
    if (logged.originalValues.containsKey(loggedVolumeKey)) {
      updated.originalValues[loggedVolumeKey] =
          logged.originalValues[loggedVolumeKey];
    }
    updated
      ..portionConversion = logged.portionConversion
      ..unit = logged.unit
      ..servingSizeGrams = logged.servingSizeGrams
      ..portionReference = logged.portionReference
      ..portionEstimationMethod = logged.portionEstimationMethod;
  }
  if (basis.isFinite && basis > 0) {
    _scaleNutrition(updated.nutrition, quantity / basis);
  }
  return updated
    ..id = logged.id
    ..amount = logged.amount
    ..templateId = logged.templateId
    ..createdAt = logged.createdAt
    ..modifiedAt = logged.modifiedAt
    ..parentEntryId = logged.parentEntryId;
}

DailyRecall replaceNutritionFoodSnapshots(
  DailyRecall recall,
  FoodEntry definition, {
  String? entryId,
}) {
  final updated = DailyRecall.fromJson(recall.toJson());
  for (final meal in updated.meals) {
    for (var index = 0; index < meal.foods.length; index++) {
      final logged = meal.foods[index];
      if (logged.foodId == definition.foodId &&
          (entryId == null || logged.id == entryId)) {
        meal.foods[index] = applyNutritionFoodSnapshot(logged, definition);
      }
    }
  }
  return updated;
}

FoodEntry _rescaleFoodAmount(FoodEntry food, double amount) {
  if (!food.amount.isFinite ||
      food.amount <= 0 ||
      !amount.isFinite ||
      amount <= 0) {
    throw ArgumentError.value(amount, 'amount');
  }
  final scaled = FoodEntry.fromJson(food.toJson());
  stripSavedPortions(scaled);
  _scaleNutrition(scaled.nutrition, amount / food.amount);
  return scaled..amount = amount;
}

void _scaleNutrition(NutritionProfile nutrition, double factor) {
  nutrition
    ..energyKcal *= factor
    ..protein *= factor
    ..carbs *= factor
    ..fat *= factor
    ..sugars *= factor
    ..fiber *= factor
    ..saturatedFat *= factor
    ..transFat *= factor
    ..cholesterol *= factor
    ..sodium *= factor
    ..waterContent *= factor
    ..micros = nutrition.micros.map(
      (nutrient, value) => MapEntry(nutrient, value * factor),
    );
}
