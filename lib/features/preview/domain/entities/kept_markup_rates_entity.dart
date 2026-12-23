import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:equatable/equatable.dart';

/// The markup rates the account keeps, to offer them on the next estimate.
///
/// The two tabs are kept apart. A tab with no rate that adds something is
/// empty.
class KeptMarkupRates extends Equatable {
  /// The kept Overall rate, or null when none was kept.
  final MarkupRate? overall;

  /// The kept per-category rates, empty when none were kept.
  final Map<MarkupCategory, MarkupRate> perCategory;

  /// Creates the kept rates.
  const KeptMarkupRates({this.overall, this.perCategory = const {}});

  /// An account that has kept nothing.
  static const none = KeptMarkupRates();

  /// These rates after [applied] is kept on top of them.
  ///
  /// Each tab is replaced only when [applied] holds a rate on it that adds
  /// something, so 0% never replaces a kept rate.
  KeptMarkupRates keeping(KeptMarkupRates applied) {
    final appliedOverall = applied.overall;
    return KeptMarkupRates(
      overall: appliedOverall == null || appliedOverall.isZero
          ? overall
          : appliedOverall,
      perCategory: applied.perCategory.values.any((rate) => !rate.isZero)
          ? applied.perCategory
          : perCategory,
    );
  }

  @override
  List<Object?> get props => [overall, perCategory];
}
