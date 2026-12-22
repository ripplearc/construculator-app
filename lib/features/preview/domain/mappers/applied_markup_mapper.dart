import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';

/// Converts between the markup an estimate saves and the markup the sheet
/// shows.
///
/// The saved [MarkupConfiguration] keeps the Overall rate and the
/// per-category rates side by side, and `overallType` says which of the two
/// the prices use. A stored value that is not a finite, non-negative number
/// reads as 0%.
class AppliedMarkupMapper {
  const AppliedMarkupMapper._();

  static const _centsPerDollar = 100;

  /// The sheet's view of [configuration].
  static AppliedMarkup fromConfiguration(MarkupConfiguration configuration) {
    final material = configuration.materialValue;
    final labor = configuration.laborValue;
    final equipment = configuration.equipmentValue;
    final perCategory = <MarkupCategory, MarkupRate>{
      if (material != null) MarkupCategory.material: _rateOf(material),
      if (labor != null) MarkupCategory.labor: _rateOf(labor),
      if (equipment != null) MarkupCategory.equipment: _rateOf(equipment),
    };
    final hasPerCategoryMarkup = perCategory.values.any((rate) => !rate.isZero);
    final isGranular = configuration.overallType == MarkupType.granular;
    return AppliedMarkup(
      mode: isGranular && hasPerCategoryMarkup
          ? MarkupMode.perCategory
          : MarkupMode.overall,
      lastOverall: isGranular && !hasPerCategoryMarkup
          ? PercentMarkupRate.zero
          : _rateOf(configuration.overallValue),
      perCategory: perCategory,
    );
  }

  /// The configuration to save for [markup].
  static MarkupConfiguration toConfiguration(AppliedMarkup markup) {
    final material = markup.perCategory[MarkupCategory.material];
    final labor = markup.perCategory[MarkupCategory.labor];
    final equipment = markup.perCategory[MarkupCategory.equipment];
    return MarkupConfiguration(
      overallType: markup.mode == MarkupMode.perCategory
          ? MarkupType.granular
          : MarkupType.overall,
      overallValue: _valueOf(markup.lastOverall ?? PercentMarkupRate.zero),
      materialValueType: material == null ? null : MarkupType.granular,
      materialValue: material == null ? null : _valueOf(material),
      laborValueType: labor == null ? null : MarkupType.granular,
      laborValue: labor == null ? null : _valueOf(labor),
      equipmentValueType: equipment == null ? null : MarkupType.granular,
      equipmentValue: equipment == null ? null : _valueOf(equipment),
    );
  }

  static MarkupRate _rateOf(MarkupValue value) {
    final number = value.value;
    if (!number.isFinite || number < 0) return PercentMarkupRate.zero;
    return switch (value.type) {
      MarkupValueType.percentage => PercentMarkupRate(number),
      MarkupValueType.amount => AmountMarkupRate(
        (number * _centsPerDollar).round(),
      ),
    };
  }

  static MarkupValue _valueOf(MarkupRate rate) => switch (rate) {
    PercentMarkupRate() => MarkupValue(
      type: MarkupValueType.percentage,
      value: rate.percent,
    ),
    AmountMarkupRate() => MarkupValue(
      type: MarkupValueType.amount,
      value: rate.cents / _centsPerDollar,
    ),
  };
}
