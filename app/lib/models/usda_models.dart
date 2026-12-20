import 'package:json_annotation/json_annotation.dart';

part 'usda_models.g.dart';

/// USDA Search Response Model
@JsonSerializable()
class UsdaSearchResponse({
  required final int totalHits,
  required final int currentPage,
  required final int totalPages,
  required final List<UsdaFoodItem> foods,
}) {
  factory fromJson(Map<String, dynamic> json) =>
      _$UsdaSearchResponseFromJson(json);

  Map<String, dynamic> toJson() => _$UsdaSearchResponseToJson(this);
}

/// USDA Food Item Model
@JsonSerializable(explicitToJson: true)
class UsdaFoodItem({
  required final int fdcId,
  final String? description,
  final String? dataType,
  final String? brandOwner,
  final String? brandName,
  final String? gtinUpc,
  final String? ingredients,
  final double? servingSize,
  final String? servingSizeUnit,
  final String? householdServingFullText,
  final List<UsdaFoodNutrient> foodNutrients = const [],
  final List<UsdaFoodPortion>? foodPortions,
}) {
  // Foundation, SR Legacy, etc.
  factory fromJson(Map<String, dynamic> json) => _$UsdaFoodItemFromJson(json);

  Map<String, dynamic> toJson() => _$UsdaFoodItemToJson(this);

  bool hasNutrient(int nutrientId) => foodNutrients.any(
    (nutrient) => nutrient.nutrientId == nutrientId && nutrient.value != null,
  );

  /// Get nutrient value by nutrient ID
  /// Common IDs: 1008 (Energy/Calories), 1003 (Protein), 1005 (Carbs), 1004 (Fat)
  double? getNutrientValue(int nutrientId) {
    final nutrient = foodNutrients.firstWhere(
      (n) => n.nutrientId == nutrientId,
      orElse: () => UsdaFoodNutrient(nutrientId: nutrientId),
    );
    return nutrient.value;
  }

  /// Get energy in kcal per 100g
  double? get energyKcal100g {
    final calculatedEnergy = getNutrientValue(2048) ?? getNutrientValue(2047);
    final legacyEnergy = getNutrientValue(1008);
    return dataType == 'Foundation'
        ? calculatedEnergy ?? legacyEnergy
        : legacyEnergy ?? calculatedEnergy;
  }

  /// Get protein in g per 100g
  double get protein100g {
    return getNutrientValue(1003) ?? 0.0; // Protein
  }

  /// Get carbohydrates in g per 100g
  double get carbohydrates100g {
    return getNutrientValue(1005) ?? 0.0; // Carbohydrate, by difference
  }

  /// Get total fat in g per 100g
  double get fat100g {
    return getNutrientValue(1004) ?? 0.0; // Total lipid (fat)
  }

  /// Get sugars in g per 100g
  double get sugars100g {
    return getNutrientValue(2000) ?? 0.0; // Sugars, total including NLEA
  }

  /// Get fiber in g per 100g
  double get fiber100g {
    return getNutrientValue(1079) ?? 0.0; // Fiber, total dietary
  }

  /// Get saturated fat in g per 100g
  double get saturatedFat100g {
    return getNutrientValue(1258) ?? 0.0; // Fatty acids, total saturated
  }

  /// Get sodium in mg per 100g
  double get sodium100g {
    return getNutrientValue(1093) ?? 0.0; // Sodium, Na
  }
}

/// USDA Food Nutrient Model
@JsonSerializable()
class UsdaFoodNutrient({
  required final int nutrientId,
  final String? nutrientName,
  final String? nutrientNumber,
  final String? unitName,
  final double? value,
  final int? derivationId,
  final String? derivationDescription,
}) {
  factory fromJson(Map<String, dynamic> json) {
    // Detail responses nest the nutrient and call its value amount.
    if (json case {'nutrient': {'id': final num id}}) {
      return UsdaFoodNutrient(
        nutrientId: id.toInt(),
        value: (json['amount'] as num?)?.toDouble(),
      );
    }
    return _$UsdaFoodNutrientFromJson(json);
  }

  Map<String, dynamic> toJson() => _$UsdaFoodNutrientToJson(this);
}

/// USDA Food Portion Model
@JsonSerializable()
class UsdaFoodPortion({
  final int? id,
  final int? sequenceNumber,
  final double? amount,
  final double? gramWeight,
  @JsonKey(fromJson: _measureUnit) final String? measureUnit,
  final String? portionDescription,
  final String? modifier,
}) {
  factory fromJson(Map<String, dynamic> json) =>
      _$UsdaFoodPortionFromJson(json);

  Map<String, dynamic> toJson() => _$UsdaFoodPortionToJson(this);
}

String? _measureUnit(Object? value) => switch (value) {
  final String name ||
  {'name': final String name} ||
  {'abbreviation': final String name} => name,
  _ => null,
};
