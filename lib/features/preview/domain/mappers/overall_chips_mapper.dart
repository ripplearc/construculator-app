import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:equatable/equatable.dart';

/// What a chip on the Overall tab does when tapped.
enum OverallChipKind {
  /// Applies a percentage at once.
  percent,

  /// Opens the markup form on $ to type a flat amount.
  amount,

  /// Opens the markup form on % to type another rate.
  otherPercent,
}

/// One chip of the Overall tab.
class OverallChip extends Equatable {
  /// What the chip does.
  final OverallChipKind kind;

  /// The percentage a [OverallChipKind.percent] chip applies, otherwise null.
  final double? percent;

  /// Whether the chip shows the applied markup.
  final bool isSelected;

  /// Creates a chip.
  const OverallChip({
    required this.kind,
    this.percent,
    this.isSelected = false,
  });

  @override
  List<Object?> get props => [kind, percent, isSelected];
}

/// Builds the six chips of the Overall tab: 0%, 10%, 15%, 20%, "$ amount" and
/// "Other %".
///
/// A saved rate that is not a preset takes the place of the nearest of 10%,
/// 15% and 20%, and a tie goes to the higher preset. 0% is never replaced.
/// When the estimate has no such rate of its own, the rate the account keeps
/// takes that place in the same way, but never that of the estimate's own
/// rate. A dollar rate takes no chip.
class OverallChipsMapper {
  const OverallChipsMapper._();

  static const _zero = 0.0;
  static const _replaceable = [10.0, 15.0, 20.0];
  static const _tenthsPerPercent = 10;

  /// The chips for [markup], in the order they are drawn, offering the
  /// [kept] Overall rate of the account.
  static List<OverallChip> map(AppliedMarkup markup, {MarkupRate? kept}) {
    final applied = markup.mode == MarkupMode.overall
        ? markup.overallRateInUse
        : null;
    final appliedPercent = applied is PercentMarkupRate
        ? applied.percent
        : null;
    final own = markup.overallRateInUse;
    final ownPercent = own is PercentMarkupRate ? own.percent : null;
    final custom = ownPercent != null && !_replaceable.contains(ownPercent)
        ? ownPercent
        : kept is PercentMarkupRate && !kept.isZero
        ? kept.percent
        : null;
    var replaced = custom == null ? null : _presetReplacedBy(custom);
    if (replaced == ownPercent) replaced = null;
    final percents = [
      _zero,
      for (final preset in _replaceable)
        custom != null && preset == replaced ? custom : preset,
    ];
    final noneIsApplied =
        markup.mode == MarkupMode.overall && markup.overallRateInUse == null;
    return [
      for (final percent in percents)
        OverallChip(
          kind: OverallChipKind.percent,
          percent: percent,
          isSelected: percent == _zero
              ? noneIsApplied
              : appliedPercent == percent,
        ),
      OverallChip(
        kind: OverallChipKind.amount,
        isSelected: applied is AmountMarkupRate,
      ),
      const OverallChip(kind: OverallChipKind.otherPercent),
    ];
  }

  static double? _presetReplacedBy(double percent) {
    final tenths = (percent * _tenthsPerPercent).round();
    double? nearest;
    int? nearestGap;
    for (final preset in _replaceable) {
      final gap = (tenths - (preset * _tenthsPerPercent).round()).abs();
      if (nearestGap == null || gap <= nearestGap) {
        nearest = preset;
        nearestGap = gap;
      }
    }
    return nearest;
  }
}
