import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/usda_models.dart';
import 'package:studyu_app/util/nutrition_food_snapshots.dart';
import 'package:studyu_core/core.dart';

enum PortionKind() {
  weight,
  serving,
  package,
  household,
  custom,
  measure,
}

const _quantity =
    r'\d+(?:[.,]\d+)?\s*(?:g|gr|gram|grams|gramm|ml|millilit(?:er|re)s?)';
final _quantityOnly = RegExp(
  r'^\s*' + _quantity + r'\.?\s*$',
  caseSensitive: false,
);
final _containsQuantity = RegExp(_quantity + r'\b', caseSensitive: false);

class const PortionOption({
  required final PortionKind kind,
  required final String basis,
  required final double? size,
  required final String description,
  required final PortionConversionSource source,
  final String? reference,
  final String? rawLabel,
  final String? customUnit,
  final String? measure,
  final UsdaFoodPortion? household,
}) {
  bool get isWeight => kind == PortionKind.weight;
  bool get suspicious =>
      source == PortionConversionSource.sourceServing && size == 100;
  String get unit {
    // USDA can assign the same sequence number to different portions.
    if (household != null) return 'household:id:${household!.id!}';
    if (measure != null) return 'measure:$measure';
    return customUnit ?? (isWeight ? basis : kind.name);
  }

  double get grams => basis == 'g' ? size ?? 0 : 0;

  bool get _isRaw =>
      rawLabel != null ||
      (household != null &&
          (_householdAmount(household!) != 1 || _lead(household!) == null));

  String label(AppLocalizations l10n, [double amount = 1]) =>
      rawLabel ??
      switch (kind) {
        PortionKind.weight => basis,
        PortionKind.measure => switch (measure) {
          'tbsp' => l10n.food_quantity_usda_tablespoon,
          'tsp' => l10n.food_quantity_usda_teaspoon,
          _ => l10n.food_quantity_handful(amount),
        },
        PortionKind.custom => reference!,
        PortionKind.household => _householdLabel(household!, l10n, amount),
        PortionKind.serving => l10n.food_quantity_serving_unit(amount),
        PortionKind.package =>
          amount == 1
              ? l10n.food_quantity_package
              : l10n.food_quantity_packages,
      };

  String optionLabel(AppLocalizations l10n) {
    if (isWeight) return basis;
    final weight = size == null ? '–' : '${formatFoodNumber(size!)} $basis';
    if (!_isRaw) return '${label(l10n)} ($weight)';
    final text = label(l10n);
    final hasWeight = RegExp(
      '\\d\\s*$basis\\b',
      caseSensitive: false,
    ).hasMatch(text);
    return hasWeight ? text : '$text · $weight';
  }

  String totalLabel(AppLocalizations l10n, double amount) {
    final count = formatFoodNumber(amount);
    if (isWeight) return '$count $basis';
    final weight = size == null
        ? '–'
        : '${formatFoodNumber(amount * size!)} $basis';
    if (_isRaw) {
      return amount == 1
          ? optionLabel(l10n)
          : '$count × ${label(l10n)} · $weight';
    }
    return '$count ${label(l10n, amount)} ($weight)';
  }
}

double _householdAmount(UsdaFoodPortion row) =>
    positiveQuantity(row.amount) ?? 1;

String _rawMeasureText(UsdaFoodPortion row) {
  for (final text in [row.modifier, row.portionDescription, row.measureUnit]) {
    if (text != null && text.trim().isNotEmpty && text != 'undetermined') {
      return text.trim();
    }
  }
  return '';
}

String _measureText(UsdaFoodPortion row) {
  // A portion description can already include the amount, e.g. "1 cup".
  final text = _rawMeasureText(row);
  final prefix = '${formatFoodNumber(_householdAmount(row))} ';
  return text.startsWith(prefix)
      ? text.substring(prefix.length).trimLeft()
      : text;
}

final _measureLead = RegExp(
  r'^(tablespoon|tbsp|teaspoon|tsp|cup|slice)\b[\s,]*',
  caseSensitive: false,
);
RegExpMatch? _lead(UsdaFoodPortion row) =>
    _measureLead.firstMatch(_measureText(row));

String _householdLabel(
  UsdaFoodPortion row,
  AppLocalizations l10n,
  double count,
) {
  var text = _measureText(row);
  final lead = _lead(row);
  if (lead != null) {
    final word = switch (lead[1]!.toLowerCase()) {
      'tablespoon' || 'tbsp' => l10n.food_quantity_usda_tablespoon,
      'teaspoon' || 'tsp' => l10n.food_quantity_usda_teaspoon,
      'slice' =>
        count == 1
            ? l10n.food_quantity_usda_slice
            : l10n.food_quantity_usda_slices,
      _ =>
        count == 1 ? l10n.food_quantity_usda_cup : l10n.food_quantity_usda_cups,
    };
    final rest = text.substring(lead.end);
    final separator = rest.startsWith('(') ? ' ' : ', ';
    text = rest.isEmpty ? word : '$word$separator$rest';
  }
  final amount = _householdAmount(row);
  if (amount == 1) return lead == null ? _rawMeasureText(row) : text;
  final value = formatFoodNumber(amount);
  return '${l10n.localeName == 'de' ? value.replaceFirst('.', ',') : value} $text';
}

Iterable<PortionOption> householdOptions(Object? rows) sync* {
  if (rows is! List) return;
  for (final json in rows.whereType<Map<String, dynamic>>()) {
    final id = json['id'];
    if (id is! int || id <= 0) continue;
    final row = UsdaFoodPortion.fromJson(json);
    final grams = positiveQuantity(row.gramWeight);
    final text = _measureText(row);
    if (grams == null || text.isEmpty) continue;
    final amount = _householdAmount(row);
    yield PortionOption(
      kind: PortionKind.household,
      household: row,
      basis: 'g',
      size: grams,
      reference: '${formatFoodNumber(amount)} $text',
      description: 'foodPortions: ${row.toJson()}',
      source: PortionConversionSource.foodSpecific,
    );
  }
}

double? positiveQuantity(Object? value) {
  final number = value is num
      ? value.toDouble()
      : double.tryParse('$value'.replaceFirst(',', '.'));
  return number != null && number.isFinite && number > 0 ? number : null;
}

PortionOption? sourceServing(
  Map<String, dynamic> raw,
  FoodSource source,
  String basis,
) {
  final usda = source == FoodSource.usda;
  if (!usda && source != FoodSource.openfoodfacts) return null;
  final quantityField = usda ? 'servingSize' : 'serving_quantity';
  final labelField = usda ? 'householdServingFullText' : 'serving_size';
  final unit = raw[usda ? 'servingSizeUnit' : 'serving_quantity_unit']
      ?.toString()
      .trim()
      .toLowerCase();
  final size = positiveQuantity(raw[quantityField]);
  if (size == null ||
      (usda
          ? basis != 'g' || !const {'g', 'gram', 'grams'}.contains(unit)
          : unit != basis)) {
    return null;
  }
  final text = raw[labelField];
  final weight = '${formatFoodNumber(size)} $basis';
  final reference = text is String && text.trim().isNotEmpty ? text : weight;
  return PortionOption(
    kind: PortionKind.serving,
    basis: basis,
    size: size,
    reference: reference,
    rawLabel: _quantityOnly.hasMatch(reference) ? null : reference,
    description: '$labelField: "$text" · $quantityField: $weight',
    source: PortionConversionSource.sourceServing,
  );
}

PortionOption? servingForFood(FoodEntry food, String basis) {
  final manual = manualServingFor(food, basis);
  if (manual == null) {
    return sourceServing(food.originalValues, food.source, basis);
  }
  final reference = manual.reference;
  return PortionOption(
    kind: PortionKind.serving,
    basis: basis,
    size: manual.size,
    reference: reference,
    // The participant can change the weight without editing the reference.
    rawLabel: reference != null && !_containsQuantity.hasMatch(reference)
        ? reference
        : null,
    description: '${formatFoodNumber(manual.size)} $basis',
    source: manual.source,
  );
}

PortionOption? customPortion(Object? data, String basis) {
  if (data is! Map || data['basis'] != basis) return null;
  final unit = data['unit'];
  final name = data['name'];
  final size = positiveQuantity(data['size']);
  if (unit is! String ||
      !unit.startsWith('custom:') ||
      unit.length <= 7 ||
      name is! String ||
      name.trim().isEmpty ||
      size == null) {
    return null;
  }
  return PortionOption(
    kind: PortionKind.custom,
    customUnit: unit,
    basis: basis,
    size: size,
    reference: name.trim(),
    description: '${name.trim()} · ${formatFoodNumber(size)} $basis',
    source: PortionConversionSource.userDefined,
  );
}

const _measureKeys = ['handful', 'tbsp', 'tsp'];
final _specificMeasure = RegExp(
  r'^(?:1(?:[.,]0+)?\s*)?(handfuls?|handvoll|한 줌|tablespoons?|tbsp|el|esslöffel|eßlöffel|큰술|teaspoons?|tsp|tl|teelöffel|작은술)(?=$|[., (])',
  caseSensitive: false,
);
final _fluidOunce = RegExp(
  r'\bfl(?:uid)?\.?\s*o(?:z|unces?)\b',
  caseSensitive: false,
);

String? specificMeasureKey(PortionOption option) {
  final row = option.household;
  if (row != null && _householdAmount(row) != 1) return null;
  final text = row == null ? option.reference ?? '' : _measureText(row);
  return switch (_specificMeasure.firstMatch(text.trim())?[1]?.toLowerCase()) {
    null => null,
    'handful' || 'handfuls' || 'handvoll' || '한 줌' => 'handful',
    'tablespoon' ||
    'tablespoons' ||
    'tbsp' ||
    'el' ||
    'esslöffel' ||
    'eßlöffel' ||
    '큰술' => 'tbsp',
    _ => 'tsp',
  };
}

void refreshMeasures(List<PortionOption> options, FoodEntry food) {
  options.removeWhere((o) => o.kind == PortionKind.measure);
  final basis = options.first.basis;
  final specific = options.map(specificMeasureKey).toSet();
  final raw = food.originalValues;
  final rows = raw['foodPortions'];
  bool fluidOunce(Object? value) =>
      value is String && _fluidOunce.hasMatch(value);
  final liquid =
      basis == 'ml' ||
      food.source == FoodSource.usda &&
          (fluidOunce(raw['householdServingFullText']) ||
              rows is List &&
                  rows.whereType<Map>().any(
                    (row) =>
                        fluidOunce(row['modifier']) ||
                        fluidOunce(row['portionDescription']) ||
                        fluidOunce(row['measureUnit']),
                  ));
  for (final key in _measureKeys) {
    if (key == 'handful' && liquid || specific.contains(key)) {
      continue;
    }
    final ml = basis == 'ml' ? (key == 'tbsp' ? 15.0 : 5.0) : null;
    options.add(
      PortionOption(
        kind: PortionKind.measure,
        measure: key,
        basis: basis,
        size: ml,
        description: ml == null ? '' : '$ml ml',
        source: ml == null
            ? PortionConversionSource.none
            : PortionConversionSource.volumeDefinition,
      ),
    );
  }
}

/// An empty list keeps legacy entries and participant overrides on the old editor.
List<PortionOption> portionOptionsFor(FoodEntry food) {
  final direct = foodWeightUnit(food);
  final customSize = loggedCustomPortionSize(food);
  final measure =
      food.servingSizeGrams == 0 &&
      _measureKeys.any((key) => food.unit == 'measure:$key');
  if (direct == null &&
      !measure &&
      customSize == null &&
      food.unit != 'serving' &&
      food.unit != 'package' &&
      !food.unit.startsWith('household:id:')) {
    return [];
  }
  final basis =
      direct ??
      (food.servingSizeGrams == 0 &&
              (!measure || food.portionConversion?.mlPerUnit != null)
          ? 'ml'
          : 'g');
  final raw = food.originalValues;
  final serving = servingForFood(food, basis);
  final package = positiveQuantity(raw['product_quantity']);
  final own = customPortion(
    customSize != null
        ? {
            'unit': food.unit,
            'name': food.portionReference,
            'size': customSize,
            'basis': basis,
          }
        : raw[savedPortionKey],
    basis,
  );
  final options = [
    ?own,
    PortionOption(
      kind: PortionKind.weight,
      basis: basis,
      size: 1,
      description: '100 $basis',
      source: PortionConversionSource.direct,
    ),
    if (food.source == FoodSource.usda && basis == 'g')
      ...householdOptions(raw['foodPortions']),
    ?serving,
    if (food.source == FoodSource.openfoodfacts &&
        package != null &&
        raw['product_quantity_unit'] == basis &&
        package != serving?.size)
      PortionOption(
        kind: PortionKind.package,
        basis: basis,
        size: package,
        reference: '${formatFoodNumber(package)} $basis',
        description: 'product_quantity: ${formatFoodNumber(package)} $basis',
        source: PortionConversionSource.productQuantity,
      ),
  ];
  refreshMeasures(options, food);
  if (direct == null &&
      !measure &&
      !options.any(
        (o) =>
            o.unit == food.unit &&
            o.grams == food.servingSizeGrams &&
            (food.portionReference == null ||
                o.reference == food.portionReference),
      )) {
    return [];
  }
  return options;
}

/// A specific portion can replace a generic measure in the menu, not in the log.
PortionOption? loggedPortionOption(
  FoodEntry food,
  List<PortionOption> options,
) {
  if (options.isEmpty) return null;
  final option = options.where((o) => o.unit == food.unit).firstOrNull;
  if (option != null || !food.unit.startsWith('measure:')) return option;
  final conversion = food.portionConversion;
  return PortionOption(
    kind: PortionKind.measure,
    measure: food.unit.substring('measure:'.length),
    basis: options.first.basis,
    size: conversion?.mlPerUnit,
    reference: food.portionReference,
    description: '',
    source: conversion?.source ?? PortionConversionSource.none,
  );
}

PortionOption defaultPortionOption(List<PortionOption> options) =>
    options.firstWhere(
      (o) =>
          o.kind == PortionKind.custom ||
          o.kind == PortionKind.serving && !o.suspicious,
      orElse: () => options.firstWhere((o) => o.isWeight),
    );

String formatFoodNumber(double value) {
  if (value == value.roundToDouble()) return value.round().toString();
  if (value.abs() < 0.001) return value.toString();
  return value.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
}

const foodWeightAmountStep = 10.0;

// Older entries can have a free-text unit unrelated to the serving weight.
String? foodWeightUnit(FoodEntry? food) => switch (food) {
  FoodEntry(unit: 'g', servingSizeGrams: 1) => 'g',
  FoodEntry(unit: 'ml', servingSizeGrams: 0) => 'ml',
  _ => null,
};

String? foodSelectionUnit(FoodEntry food) =>
    portionOptionsFor(food).firstOrNull?.basis;
