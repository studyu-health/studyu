import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/usda_models.dart';
import 'package:studyu_app/screens/study/nutrition/food_item_components.dart';
import 'package:studyu_app/screens/study/nutrition/meal_entry_screen_helper.dart';
import 'package:studyu_app/screens/study/nutrition/template_view_model.dart';
import 'package:studyu_app/services/usda_api_service.dart';
import 'package:studyu_app/util/nutrition_food_snapshots.dart';
import 'package:studyu_core/core.dart';
import 'package:uuid/uuid.dart';

Future<({Map<String, dynamic> data, bool remember})?> showCustomPortionDialog(
  BuildContext context,
  String basis, {
  bool libraryOnly = false,
}) {
  final l10n = AppLocalizations.of(context)!;
  var name = '';
  double? size;
  var remember = true;
  return showDialog<({Map<String, dynamic> data, bool remember})>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        scrollable: true,
        title: Text(l10n.food_quantity_own_portion),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.food_quantity_portion_name,
              ),
              onChanged: (value) => update(() => name = value.trim()),
            ),
            TextField(
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: basis == 'g'
                    ? l10n.food_quantity_weight
                    : l10n.food_quantity_volume,
                suffixText: basis,
              ),
              onChanged: (value) =>
                  update(() => size = positiveQuantity(value)),
            ),
            if (!libraryOnly)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.food_quantity_remember_portion),
                value: remember,
                onChanged: (value) => update(() => remember = value!),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: name.isEmpty || size == null
                ? null
                : () => Navigator.pop(context, (
                    data: <String, dynamic>{
                      'unit': 'custom:${const Uuid().v4()}',
                      'basis': basis,
                      'size': size,
                      'name': name,
                    },
                    remember: remember,
                  )),
            child: Text(l10n.food_quantity_use_portion),
          ),
        ],
      ),
    ),
  );
}

enum FoodQuantityAction() {
  updateSelection,
  addToMeal,
}

bool _usesUsdaPortions(FoodEntry food) =>
    food.source == FoodSource.usda &&
    const {'Foundation', 'SR Legacy'}.contains(food.originalValues['dataType']);

int? _uncachedUsdaId(FoodEntry food) {
  final raw = food.originalValues;
  final rows = raw['foodPortions'];
  if (!_usesUsdaPortions(food) || rows is List && rows.isNotEmpty) return null;
  return int.tryParse('${raw['fdcId'] ?? food.externalId}');
}

class const FoodQuantitySheet({
  required final FoodEntry food,
  final FoodEntry? baselineFood,
  final TemplateViewModel? templateViewModel,
  final ValueChanged<Map<String, dynamic>>? onRememberPortion,
  final String? mealLabel,
  final FoodQuantityAction action = FoodQuantityAction.addToMeal,
  final double? initialAmount,
  final bool caloriesKnown = true,
  final bool gramsKnown = true,
  final bool? baselineGramsKnown,
  final Future<UsdaFoodItem> Function(int) getFoodDetails =
      UsdaApiService.getFoodDetails,
  final bool debugMode = kDebugMode,
  super.key,
}) extends StatefulWidget {
  static bool canSelectUnit(FoodEntry food) =>
      portionOptionsFor(food).isNotEmpty;

  static Future<FoodEntry?> show(
    BuildContext context, {
    required FoodEntry food,
    FoodEntry? baselineFood,
    TemplateViewModel? templateViewModel,
    ValueChanged<Map<String, dynamic>>? onRememberPortion,
    String? mealLabel,
    FoodQuantityAction action = FoodQuantityAction.addToMeal,
    double? initialAmount,
    bool caloriesKnown = true,
    bool gramsKnown = true,
    bool? baselineGramsKnown,
    Future<UsdaFoodItem> Function(int) getFoodDetails =
        UsdaApiService.getFoodDetails,
  }) => showModalBottomSheet<FoodEntry>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => SafeArea(
      top: false,
      child: FoodQuantitySheet(
        food: food,
        onRememberPortion: onRememberPortion,
        templateViewModel: onRememberPortion != null
            ? null
            : templateViewModel ?? context.read<TemplateViewModel?>(),
        getFoodDetails: getFoodDetails,
        baselineFood: baselineFood,
        mealLabel: mealLabel,
        action: action,
        initialAmount: initialAmount,
        caloriesKnown: caloriesKnown,
        gramsKnown: gramsKnown,
        baselineGramsKnown: baselineGramsKnown,
      ),
    ),
  );

  @override
  State<FoodQuantitySheet> createState() => _FoodQuantitySheetState();
}

class _FoodQuantitySheetState() extends State<FoodQuantitySheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _servingWeightController;
  FoodEntry? _scaledFood;

  late FoodEntry _food = widget.food;
  late final _options = portionOptionsFor(widget.food);
  late final _original = loggedPortionOption(widget.food, _options);
  PortionOption? _unit;
  bool _showSources = false;
  Map<String, dynamic>? _pendingPortion;
  bool _saving = false;
  bool get _debugMode => kDebugMode && widget.debugMode;

  bool get _isWeightUnit => _unit?.isWeight ?? false;
  bool get _isEditing => widget.action == FoodQuantityAction.updateSelection;
  bool get _canEditServingWeight => _isEditing && _unit == null;
  bool get _startsEmpty =>
      _isWeightUnit && !_isEditing && widget.initialAmount == null;
  double get _amountStep => _isWeightUnit
      ? foodWeightAmountStep
      : _unit == null
      ? 1
      : 0.5;
  double get _stepperAmount =>
      _scaledFood?.amount ??
      _parseNumber(_amountController.text) ??
      (_unit != null ? 0 : widget.food.amount);

  FoodEntry get _baselineFood => widget.baselineFood ?? widget.food;
  bool get _gramsKnown => widget.gramsKnown && widget.food.servingSizeGrams > 0;
  bool get _baselineGramsKnown =>
      (widget.baselineGramsKnown ?? widget.gramsKnown) &&
      _baselineFood.servingSizeGrams > 0;

  @override
  void initState() {
    super.initState();
    final fresh = !_isEditing && widget.initialAmount == null;
    _unit = fresh && _options.isNotEmpty
        ? defaultPortionOption(_options)
        : _original;
    _amountController = TextEditingController(
      text: _startsEmpty
          ? ''
          : _formatNumber(
              fresh && _unit != null
                  ? 1
                  : widget.initialAmount ?? widget.food.amount,
            ),
    );
    _servingWeightController = TextEditingController(
      text:
          _gramsKnown &&
              widget.food.servingSizeGrams.isFinite &&
              widget.food.servingSizeGrams > 0
          ? _formatNumber(widget.food.servingSizeGrams)
          : '',
    );
    _updateAmount();
    _loadHouseholdOptions();
  }

  Future<void> _loadHouseholdOptions() async {
    final id = _uncachedUsdaId(_food);
    if (id == null || _original == null) return;
    final UsdaFoodItem details;
    try {
      details = await widget
          .getFoodDetails(id)
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      return;
    }
    if (!mounted || details.fdcId != id || details.foodPortions == null) return;
    final rows = details.foodPortions!.map((row) => row.toJson()).toList();
    setState(() {
      _food = cloneFoodEntry(_food)
        ..originalValues = {..._food.originalValues, 'foodPortions': rows};
      _scaledFood?.originalValues['foodPortions'] = rows;
      _options.insertAll(
        _options.indexWhere((o) => o.isWeight) + 1,
        householdOptions(rows),
      );
      final revalidate =
          _unit?.kind == PortionKind.measure && _options.contains(_unit);
      refreshMeasures(_options, _food);
      if (revalidate) {
        _unit = _currentMeasure(_unit!);
        if (_unit != null && _scaledFood != null) {
          _scaledFood = _inUnit(_unit!, _scaledFood!.amount);
        } else if (_unit == null) {
          _unit = _options.firstWhere((o) => o.isWeight);
          _amountController.clear();
          _scaledFood = null;
        }
      }
    });
  }

  @override
  void dispose() {
    _amountController.dispose();
    _servingWeightController.dispose();
    super.dispose();
  }

  static String _formatNumber(double value) => value == value.truncateToDouble()
      ? value.toStringAsFixed(0)
      : value.toString();

  double? _parseNumber(String value) =>
      double.tryParse(value.replaceFirst(',', '.'));

  FoodEntry? _inUnit(PortionOption unit, double amount) {
    final base = _original!.size == null
        ? normalizeNutritionFoodDefinition(_food)
        : _food;
    final equivalent =
        (unit.size == null ? 1 : amount * unit.size!) / (_original.size ?? 1);
    if (!equivalent.isFinite || equivalent <= 0) return null;
    final scaled = rescaleFoodAmount(base, equivalent);
    final raw = originalValuesForUnit(base, unit.unit)..remove(loggedVolumeKey);
    if (unit.size == null) {
      raw[measureBasisKey] = scaled.nutrition.toJson();
      scaled.nutrition = sumNutritionProfiles([]);
    }
    if (unit.kind == PortionKind.custom && unit.basis == 'ml') {
      raw[loggedVolumeKey] = unit.size;
    }
    return scaled
      ..portionConversion = PortionConversion(
        source: unit.source,
        gramsPerUnit: unit.basis == 'g' ? unit.size : null,
        mlPerUnit: unit.basis == 'ml' ? unit.size : null,
      )
      ..originalValues = raw
      ..amount = amount
      ..unit = unit.unit
      ..servingSizeGrams = unit.grams
      ..portionReference = unit.reference
      ..portionEstimationMethod = switch (unit.kind) {
        PortionKind.weight => PortionEstimationMethod.userWeighted,
        PortionKind.measure ||
        PortionKind.custom ||
        PortionKind.household => PortionEstimationMethod.householdMeasure,
        _ => PortionEstimationMethod.standardUnit,
      };
  }

  Future<void> _definePortion() async {
    final basis = _unit!.basis;
    final result = await showCustomPortionDialog(context, basis);
    if (!mounted || result == null) return;
    final option = customPortion(result.data, basis)!;
    _options.removeWhere((o) => o.kind == PortionKind.custom);
    _options.insert(0, option);
    refreshMeasures(_options, _food);
    _pendingPortion = result.remember ? result.data : null;
    _unit = option;
    _amountController.text = '1';
    _updateAmount();
  }

  Future<void> _confirm() async {
    final result = _scaledFood!;
    if (_unit?.kind == PortionKind.measure) {
      result.portionReference =
          result.unit == widget.food.unit &&
              widget.food.portionReference != null
          ? widget.food.portionReference
          : '1 ${_unit!.label(AppLocalizations.of(context)!)}';
    }
    stripSavedPortions(result);
    final model = widget.templateViewModel;
    final portion = _pendingPortion;
    if (portion != null && model != null) {
      setState(() => _saving = true);
      try {
        await model.rememberPortion(
          result,
          original: widget.food,
          portion: portion,
        );
      } catch (_) {
        if (!mounted) return;
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.could_not_save_results),
          ),
        );
        return;
      }
    }
    if (!mounted) return;
    if (portion != null) widget.onRememberPortion?.call(portion);
    Navigator.pop(context, result);
  }

  PortionOption? _currentMeasure(PortionOption measure) => _options
      .where(
        (o) =>
            o.unit == measure.unit || specificMeasureKey(o) == measure.measure,
      )
      .firstOrNull;

  void _selectUnit(PortionOption option) {
    // Details can arrive while the menu is open.
    final next = option.kind == PortionKind.measure
        ? _currentMeasure(option)
        : option;
    if (next == null || next == _unit) return;
    final current = _scaledFood?.amount;
    final amount = current == null || _unit!.size == null || next.size == null
        ? (next.isWeight ? null : 1.0)
        : current * _unit!.size! / next.size!;
    if (amount != null && !amount.isFinite) return;
    _unit = next;
    // Round only the field. Keep the exact ratio for nutrition and persistence.
    _amountController.text = amount == null
        ? ''
        : _formatNumber(
            next.isWeight && amount >= 10
                ? amount.roundToDouble()
                : math.max(0.1, (amount * 10).round() / 10),
          );
    _updateAmount(null, amount);
  }

  void _updateAmount([String? _, double? exact]) {
    final amount = exact ?? _parseNumber(_amountController.text);
    final weightText = _servingWeightController.text.trim();
    final weight = _canEditServingWeight
        ? _parseNumber(weightText)
        : widget.food.servingSizeGrams;
    final weightRequired =
        _canEditServingWeight &&
        (_baselineGramsKnown || _gramsKnown || weightText.isNotEmpty);
    final weightSource = _baselineGramsKnown ? _baselineFood : widget.food;
    final sourceAmount = weightSource.amount;
    final sourceWeight = weightSource.servingSizeGrams;
    final hasKnownSourceWeight =
        (_baselineGramsKnown || _gramsKnown) &&
        sourceWeight.isFinite &&
        sourceWeight > 0;
    setState(() {
      if (amount == null ||
          !amount.isFinite ||
          amount <= 0 ||
          (weightRequired &&
              (weight == null || !weight.isFinite || weight <= 0)) ||
          !sourceAmount.isFinite ||
          sourceAmount <= 0) {
        _scaledFood = null;
        return;
      }
      if (_unit != null) {
        _scaledFood = _inUnit(_unit!, amount);
        return;
      }
      if (!weightRequired) {
        _scaledFood = rescaleFoodAmount(widget.food, amount);
        return;
      }
      final foodAtWeight = _canEditServingWeight
          ? ((hasKnownSourceWeight
                  ? rescaleFoodAmount(
                      weightSource,
                      sourceAmount * weight! / sourceWeight,
                    )
                  : cloneFoodEntry(weightSource))
              ..amount = sourceAmount
              ..servingSizeGrams = weight!)
          : widget.food;
      _scaledFood = rescaleFoodAmount(foodAtWeight, amount);
    });
  }

  bool get _servingWeightOverridden {
    final weight = _parseNumber(_servingWeightController.text);
    if (!_canEditServingWeight || weight == null || !weight.isFinite) {
      return false;
    }
    if (!_baselineGramsKnown) {
      return _gramsKnown || _servingWeightController.text.trim().isNotEmpty;
    }
    return (weight - _baselineFood.servingSizeGrams).abs() > 0.000001;
  }

  void _resetServingWeight() {
    _servingWeightController.text = _formatNumber(
      _baselineFood.servingSizeGrams,
    );
    _servingWeightController.selection = TextSelection.collapsed(
      offset: _servingWeightController.text.length,
    );
    _updateAmount();
  }

  void _changeAmount(double delta) {
    final next = _stepperAmount + delta;
    if (!next.isFinite || next <= 0) return;
    _amountController.text = _formatNumber(next);
    _amountController.selection = TextSelection.collapsed(
      offset: _amountController.text.length,
    );
    _updateAmount(_amountController.text);
  }

  void _changeServingWeight(double delta) {
    final current = _parseNumber(_servingWeightController.text);
    if (current == null || !current.isFinite) return;
    final next = current + delta;
    if (!next.isFinite || next <= 0) return;
    _servingWeightController.text = _formatNumber(next);
    _servingWeightController.selection = TextSelection.collapsed(
      offset: _servingWeightController.text.length,
    );
    _updateAmount(_servingWeightController.text);
  }

  String _servingDescription(AppLocalizations l10n, FoodEntry food) {
    final portionReference = widget.food.portionReference?.trim();
    if (!_gramsKnown && !_servingWeightOverridden) {
      return portionReference == null || portionReference.isEmpty
          ? l10n.serving_amount(1)
          : portionReference;
    }
    final servingWeight = l10n.grams_per_serving(
      _formatNumber(food.servingSizeGrams),
    );
    if (portionReference != null &&
        portionReference.isNotEmpty &&
        food.servingSizeGrams == widget.food.servingSizeGrams) {
      return '$portionReference · $servingWeight';
    }
    return servingWeight;
  }

  String _amountUnit(AppLocalizations l10n, double amount) {
    final unit = foodAmountUnit(widget.food).trim();
    return unit.isEmpty || unit.toLowerCase() == 'serving'
        ? l10n.food_quantity_serving_unit(amount)
        : unit;
  }

  bool get _isLibraryBaseline => _baselineFood.templateId?.isNotEmpty == true;

  String _resetLabel(AppLocalizations l10n) {
    final weight = _formatNumber(_baselineFood.servingSizeGrams);
    return _isLibraryBaseline
        ? l10n.food_quantity_use_library_weight(weight)
        : l10n.food_quantity_use_default_weight(weight);
  }

  String? _foodImageUrl() {
    for (final key in [
      'image_front_small_url',
      'image_front_url',
      'image_url',
      'imageUrl',
    ]) {
      final value = widget.food.originalValues[key];
      if (value is String && value.trim().isNotEmpty) return value;
    }
    return null;
  }

  String _nutrientDisplay(FoodEntry food, String key, String formatted) =>
      food.nutrition.isKnown(key) ? formatted : '—';

  Iterable<PortionOption> get _chipOptions {
    final top = _options.where((o) => o.size != null).take(3).toList();
    if (!_options.contains(_unit)) return top;
    if (!top.contains(_unit)) return [...top.take(2), _unit!];
    return top;
  }

  Widget _unitMenu(AppLocalizations l10n) {
    final menu = [
      ..._options.where((o) => !o.isWeight && o.kind != PortionKind.measure),
      _options.firstWhere((o) => o.isWeight),
      ..._options.where((o) => o.kind == PortionKind.measure),
    ];
    String heading(PortionOption option) => switch (option.kind) {
      PortionKind.measure => l10n.food_quantity_measures,
      PortionKind.custom => l10n.food_quantity_own_portion,
      PortionKind.household => l10n.food_quantity_usda_portions,
      PortionKind.weight =>
        option.basis == 'g'
            ? l10n.food_quantity_weight
            : l10n.food_quantity_volume,
      _ => l10n.food_quantity_label_info,
    };
    return PopupMenuButton<PortionOption>(
      tooltip: l10n.food_quantity_choose_unit,
      initialValue: _unit,
      onSelected: _selectUnit,
      itemBuilder: (context) => [
        for (final (index, option) in menu.indexed) ...[
          if (index == 0 || heading(menu[index - 1]) != heading(option))
            PopupMenuItem(enabled: false, child: Text(heading(option))),
          PopupMenuItem(
            value: option,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (option.size == null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(option.label(l10n)),
                      Text(
                        ' –',
                        semanticsLabel: l10n.food_quantity_weight_unknown,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  )
                else
                  Text(option.optionLabel(l10n)),
                if (_debugMode && _showSources && option.size != null)
                  Text(
                    [
                      option.description,
                      if (option.suspicious) l10n.food_quantity_reference_hint,
                    ].join(' · '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ],
        PopupMenuItem(
          onTap: _definePortion,
          child: Text(l10n.food_quantity_own_portion),
        ),
      ],
      child: Row(
        children: [
          Expanded(child: Text(_unit!.optionLabel(l10n))),
          const Icon(Icons.arrow_drop_down),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final showReference =
        _unit != null &&
        _scaledFood == null &&
        widget.food.amount.isFinite &&
        widget.food.amount > 0;
    final food =
        _scaledFood ??
        (showReference
            ? _inUnit(_options.firstWhere((o) => o.isWeight), 100) ??
                  widget.food
            : widget.food);
    final amount = food.amount;
    final servingWeight = _parseNumber(_servingWeightController.text);
    final servingWeightKnown =
        servingWeight != null && servingWeight.isFinite && servingWeight > 0;
    final unavailable = food.nutrition.unavailableNutrients;
    final caloriesKnown =
        widget.caloriesKnown && !unavailable.contains('energyKcal');
    final nutritionUnavailable =
        !caloriesKnown ||
        const {'protein', 'carbs', 'fat'}.any(unavailable.contains);
    final brand = widget.food.brandName?.trim();
    final portionReference = widget.food.portionReference?.trim();
    final servingSubtitle = _unit != null
        ? null
        : _isEditing
        ? portionReference
        : _servingDescription(l10n, food);
    final imageUrl = _foodImageUrl();
    final subtitle = [
      if (brand != null && brand.isNotEmpty) brand,
      if (servingSubtitle != null && servingSubtitle.isNotEmpty)
        servingSubtitle,
    ].join(' · ');
    final totalGrams = food.servingSizeGrams * amount;
    final currentGramsKnown =
        (_gramsKnown || (_canEditServingWeight && servingWeightKnown)) &&
        totalGrams.isFinite &&
        totalGrams > 0;
    final nutritionHeading = showReference
        ? l10n.food_quantity_nutrition_per_100(_unit!.basis)
        : _unit != null && _unit!.size == null
        ? l10n.food_quantity_nutrition_for_amount(
            formatFoodNumber(amount),
            _unit!.label(l10n, amount),
          )
        : _unit != null
        ? l10n.food_quantity_nutrition_for_amount(
            formatFoodNumber(amount * _unit!.size!),
            _unit!.basis,
          )
        : l10n.food_quantity_nutrition_for_amount(
            currentGramsKnown && !_isWeightUnit
                ? _formatNumber(totalGrams)
                : _formatNumber(amount),
            currentGramsKnown && !_isWeightUnit
                ? 'g'
                : _amountUnit(l10n, amount),
          );
    final closeButton = IconButton(
      onPressed: () => Navigator.pop(context),
      tooltip: l10n.close,
      icon: const Icon(Icons.close),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        12,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_isEditing) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              l10n.food_quantity_edit_amount,
                              style: theme.textTheme.titleLarge,
                            ),
                          ),
                        ),
                        closeButton,
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 64,
                        height: 64,
                        child: imageUrl == null
                            ? _FoodImageFallback(
                                theme: theme,
                                semanticLabel: widget.food.name,
                              )
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.network(
                                  imageUrl,
                                  fit: BoxFit.cover,
                                  semanticLabel: widget.food.name,
                                  errorBuilder: (_, _, _) => _FoodImageFallback(
                                    theme: theme,
                                    semanticLabel: widget.food.name,
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.food.name,
                              style: theme.textTheme.headlineSmall,
                            ),
                            if (subtitle.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                subtitle,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (!_isEditing) closeButton,
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _options.length > 1
                            ? _unitMenu(l10n)
                            : Text(
                                l10n.food_quantity_amount,
                                style: theme.textTheme.titleMedium,
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              IconButton(
                                onPressed: _stepperAmount > _amountStep
                                    ? () => _changeAmount(-_amountStep)
                                    : null,
                                tooltip: l10n.food_selection_decrement(
                                  widget.food.name,
                                ),
                                icon: const Icon(Icons.remove),
                              ),
                              Expanded(
                                child: TextField(
                                  controller: _amountController,
                                  autofocus: _startsEmpty,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                      RegExp('[0-9.,]'),
                                    ),
                                  ],
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.titleMedium,
                                  decoration: InputDecoration(
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    contentPadding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    suffixText: _options.length > 1
                                        ? null
                                        : _amountUnit(l10n, amount),
                                  ),
                                  onChanged: _updateAmount,
                                ),
                              ),
                              IconButton(
                                onPressed: () => _changeAmount(_amountStep),
                                tooltip: l10n.food_selection_increment(
                                  widget.food.name,
                                ),
                                icon: const Icon(Icons.add),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_unit != null) ...[
                    Wrap(
                      spacing: 8,
                      children: [
                        if (_options.length > 1)
                          for (final option in _chipOptions)
                            ChoiceChip(
                              label: Text(option.optionLabel(l10n)),
                              selected: option == _unit,
                              onSelected: (_) => _selectUnit(option),
                            ),
                        ActionChip(
                          label: Text(l10n.food_quantity_own_portion),
                          avatar: const Icon(Icons.add),
                          onPressed: _definePortion,
                        ),
                      ],
                    ),
                    if (_debugMode && _options.length > 1)
                      SwitchListTile(
                        title: Text(l10n.food_quantity_source_fields),
                        value: _showSources,
                        onChanged: (value) =>
                            setState(() => _showSources = value),
                      ),
                  ],
                  if (_canEditServingWeight) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.food_quantity_weight_per_serving,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              children: [
                                IconButton(
                                  onPressed:
                                      servingWeightKnown && servingWeight > 1
                                      ? () => _changeServingWeight(-1)
                                      : null,
                                  tooltip: l10n.food_quantity_decrease_weight,
                                  icon: const Icon(Icons.remove),
                                ),
                                Expanded(
                                  child: Semantics(
                                    label:
                                        l10n.food_quantity_weight_per_serving,
                                    child: TextField(
                                      key: const ValueKey(
                                        'food-quantity-weight-field',
                                      ),
                                      controller: _servingWeightController,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp('[0-9.,]'),
                                        ),
                                      ],
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.titleMedium,
                                      decoration: const InputDecoration(
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        contentPadding: EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        suffixText: 'g',
                                      ),
                                      onChanged: _updateAmount,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: servingWeightKnown
                                      ? () => _changeServingWeight(1)
                                      : null,
                                  tooltip: l10n.food_quantity_increase_weight,
                                  icon: const Icon(Icons.add),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_scaledFood != null &&
                        amount > 1 &&
                        servingWeightKnown) ...[
                      const SizedBox(height: 4),
                      Text(
                        l10n.food_quantity_total_weight(
                          _formatNumber(_scaledFood!.servingSizeGrams * amount),
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (_servingWeightOverridden &&
                        _baselineGramsKnown &&
                        _baselineFood.servingSizeGrams.isFinite &&
                        _baselineFood.servingSizeGrams > 0)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: _resetServingWeight,
                          child: Text(_resetLabel(l10n)),
                        ),
                      ),
                  ],
                  if (_scaledFood == null &&
                      (!_startsEmpty || _amountController.text.isNotEmpty)) ...[
                    const SizedBox(height: 4),
                    Text(
                      l10n.food_quantity_invalid_amount,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                nutritionHeading,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              caloriesKnown
                                  ? _nutrientDisplay(
                                      food,
                                      'energyKcal',
                                      l10n.kcal_value(
                                        food.nutrition.energyKcal
                                            .toStringAsFixed(0),
                                      ),
                                    )
                                  : '— kcal',
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _NutrientGrid(
                          nutrients: [
                            (
                              l10n.food_quantity_protein,
                              _nutrientDisplay(
                                food,
                                'protein',
                                '${food.nutrition.protein.toStringAsFixed(1)} g',
                              ),
                            ),
                            (
                              l10n.food_quantity_carbs,
                              _nutrientDisplay(
                                food,
                                'carbs',
                                '${food.nutrition.carbs.toStringAsFixed(1)} g',
                              ),
                            ),
                            (
                              l10n.food_quantity_fat,
                              _nutrientDisplay(
                                food,
                                'fat',
                                '${food.nutrition.fat.toStringAsFixed(1)} g',
                              ),
                            ),
                          ],
                        ),
                        if (nutritionUnavailable) ...[
                          const SizedBox(height: 8),
                          Text(
                            l10n.food_quantity_nutrition_unavailable,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: _scaledFood == null || _saving ? null : _confirm,
              child: Text(switch (widget.action) {
                FoodQuantityAction.addToMeal =>
                  widget.mealLabel == null
                      ? l10n.add_food
                      : l10n.food_quantity_add_to_meal(
                          mealLabelInSentence(l10n, widget.mealLabel!),
                        ),
                FoodQuantityAction.updateSelection =>
                  l10n.food_quantity_update_selection,
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class const _FoodImageFallback({
  required final ThemeData theme,
  required final String semanticLabel,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(
      Icons.restaurant_outlined,
      color: theme.colorScheme.onSurfaceVariant,
      semanticLabel: semanticLabel,
    ),
  );
}

class const _NutrientGrid({required final List<(String, String)> nutrients})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
      final columns = largeText
          ? 1
          : constraints.maxWidth < 260
          ? 2
          : 3;
      const spacing = 12.0;
      final width = (constraints.maxWidth - spacing * (columns - 1)) / columns;
      return Wrap(
        spacing: spacing,
        runSpacing: 8,
        children: [
          for (final nutrient in nutrients)
            SizedBox(
              width: width,
              child: _NutrientValue(label: nutrient.$1, value: nutrient.$2),
            ),
        ],
      );
    },
  );
}

class const _NutrientValue({
  required final String label,
  required final String value,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label: $value',
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        Text(value, style: Theme.of(context).textTheme.bodyMedium),
      ],
    ),
  );
}
