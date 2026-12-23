import 'package:construculator/features/preview/domain/entities/kept_markup_rates_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';

/// Converts between [KeptMarkupRates] and the JSON under the `markup` key of
/// `users.user_preferences`.
class KeptMarkupRatesMapper {
  const KeptMarkupRatesMapper._();

  /// The key under `user_preferences` that holds the kept rates.
  static const preferencesKey = 'markup';

  static const _overallKey = 'overall';
  static const _perCategoryKey = 'per_category';
  static const _percentKey = 'percent';
  static const _centsKey = 'cents';

  /// Reads the stored value. Anything that is not a finite, non-negative
  /// rate is left out, so a damaged value reads as nothing kept.
  static KeptMarkupRates fromJson(Object? json) {
    if (json is! Map) return KeptMarkupRates.none;
    final categories = json[_perCategoryKey];
    final perCategory = <MarkupCategory, MarkupRate>{};
    if (categories is Map) {
      for (final category in MarkupCategory.values) {
        final rate = _rateFrom(categories[category.name]);
        if (rate != null) perCategory[category] = rate;
      }
    }
    return KeptMarkupRates(
      overall: _rateFrom(json[_overallKey]),
      perCategory: perCategory,
    );
  }

  /// The value to store.
  static Map<String, dynamic> toJson(KeptMarkupRates rates) {
    final overall = rates.overall;
    return {
      if (overall != null) _overallKey: _jsonOf(overall),
      if (rates.perCategory.isNotEmpty)
        _perCategoryKey: {
          for (final MapEntry(:key, :value) in rates.perCategory.entries)
            key.name: _jsonOf(value),
        },
    };
  }

  static MarkupRate? _rateFrom(Object? json) {
    if (json is! Map) return null;
    final percent = json[_percentKey];
    if (percent is num && percent.isFinite && percent >= 0) {
      return PercentMarkupRate(percent.toDouble());
    }
    final cents = json[_centsKey];
    if (cents is int && cents >= 0) return AmountMarkupRate(cents);
    return null;
  }

  static Map<String, dynamic> _jsonOf(MarkupRate rate) => switch (rate) {
    PercentMarkupRate() => {_percentKey: rate.percent},
    AmountMarkupRate() => {_centsKey: rate.cents},
  };
}
