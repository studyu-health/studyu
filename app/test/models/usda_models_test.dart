import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/models/usda_models.dart';

void main() {
  test('detail rows accept strings, objects and missing fields', () {
    final details = UsdaFoodItem.fromJson({
      'fdcId': 173944,
      'foodNutrients': [
        {
          'nutrient': {'id': 1008},
          'amount': 89,
        },
      ],
      'foodPortions': [
        {
          'id': 345,
          'sequenceNumber': 2,
          'amount': 1,
          'gramWeight': 150,
          'measureUnit': {'name': 'undetermined', 'abbreviation': 'und'},
          'modifier': 'cup, sliced',
        },
        {'measureUnit': 'cup'},
        {
          'measureUnit': {'abbreviation': 'tsp'},
        },
        <String, dynamic>{},
      ],
    });
    expect(details.energyKcal100g, 89);
    final rows = UsdaFoodItem.fromJson(details.toJson()).foodPortions!;
    expect(rows.map((p) => p.measureUnit), [
      'undetermined',
      'cup',
      'tsp',
      null,
    ]);
    expect(rows.first.id, 345);
    expect(rows.first.sequenceNumber, 2);
    expect(rows.first.gramWeight, 150);
    expect(rows.first.modifier, 'cup, sliced');
    expect(rows.last.gramWeight, isNull);
  });
}
