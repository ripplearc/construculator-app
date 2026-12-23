import 'package:construculator/features/preview/domain/entities/kept_markup_rates_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:equatable/equatable.dart';

/// Which set of rates the estimate's prices use.
enum MarkupMode {
  /// One rate for the whole job.
  overall,

  /// One rate for each category.
  perCategory,
}

/// The markup saved on an estimate, with the rates of the tab that is not
/// applied.
///
/// Both sets are kept so a tap on the other tab brings the last values back.
/// A rate of zero counts as none.
class AppliedMarkup extends Equatable {
  /// The set of rates the prices use.
  final MarkupMode mode;

  /// The last Overall rate, or null when the estimate never had one.
  final MarkupRate? lastOverall;

  /// The per-category rates, empty when the estimate never had any.
  final Map<MarkupCategory, MarkupRate> perCategory;

  /// Creates an applied markup.
  const AppliedMarkup({
    required this.mode,
    this.lastOverall,
    this.perCategory = const {},
  });

  /// A new estimate: Overall, with no rate.
  static const none = AppliedMarkup(mode: MarkupMode.overall);

  /// The last Overall rate that adds something, or null.
  MarkupRate? get overallRateInUse {
    final rate = lastOverall;
    return rate == null || rate.isZero ? null : rate;
  }

  /// Whether the estimate holds a per-category rate that adds something.
  bool get hasSavedPerCategory =>
      perCategory.values.any((rate) => !rate.isZero);

  /// The rates the prices use: those of the applied tab only.
  KeptMarkupRates get appliedRates => switch (mode) {
    MarkupMode.overall => KeptMarkupRates(overall: overallRateInUse),
    MarkupMode.perCategory => KeptMarkupRates(perCategory: perCategory),
  };

  /// The rate a row of [category] starts from when the per-category form
  /// opens: its saved rate; when no per-category rate is saved, the Overall
  /// percentage; with no Overall rate or a dollar one, the rate the account
  /// keeps in [kept]; else 0%.
  MarkupRate rowRateOf(
    MarkupCategory category, {
    Map<MarkupCategory, MarkupRate> kept = const {},
  }) {
    if (hasSavedPerCategory) {
      return perCategory[category] ?? PercentMarkupRate.zero;
    }
    final overall = overallRateInUse;
    if (overall is PercentMarkupRate) return overall;
    return kept[category] ?? PercentMarkupRate.zero;
  }

  /// The categories whose rate in [after] differs from the rate their row
  /// started from, given the [kept] rates the form opened with. A category
  /// [after] leaves out is unchanged.
  List<MarkupCategory> categoriesChangedBy(
    AppliedMarkup after, {
    Map<MarkupCategory, MarkupRate> kept = const {},
  }) => [
    for (final category in MarkupCategory.values)
      if (after.perCategory[category] case final rate?
          when rate != rowRateOf(category, kept: kept))
        category,
  ];

  /// Whether the prices carry no markup.
  bool get isNone => switch (mode) {
    MarkupMode.overall => overallRateInUse == null,
    MarkupMode.perCategory => !hasSavedPerCategory,
  };

  /// A copy with the given fields replaced.
  AppliedMarkup copyWith({
    MarkupMode? mode,
    MarkupRate? lastOverall,
    Map<MarkupCategory, MarkupRate>? perCategory,
  }) => AppliedMarkup(
    mode: mode ?? this.mode,
    lastOverall: lastOverall ?? this.lastOverall,
    perCategory: perCategory ?? this.perCategory,
  );

  @override
  List<Object?> get props => [mode, lastOverall, perCategory];
}
