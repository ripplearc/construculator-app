import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:equatable/equatable.dart';

/// The markup rates the account keeps, to offer them on the next estimate.
///
/// The two tabs are kept apart, and on the Per category tab so is each
/// category. A rate that adds nothing is never kept over one that does.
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
  /// The Overall rate and each category's rate are replaced only by one that
  /// adds something. A category [applied] leaves out, such as one the estimate
  /// has no lines in, keeps its rate.
  KeptMarkupRates keeping(KeptMarkupRates applied) {
    final appliedOverall = applied.overall;
    return KeptMarkupRates(
      overall: appliedOverall == null || appliedOverall.isZero
          ? overall
          : appliedOverall,
      perCategory: {
        ...perCategory,
        for (final MapEntry(:key, :value) in applied.perCategory.entries)
          if (!value.isZero) key: value,
      },
    );
  }

  @override
  List<Object?> get props => [overall, perCategory];
}
