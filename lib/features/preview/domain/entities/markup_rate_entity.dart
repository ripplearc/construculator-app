import 'package:equatable/equatable.dart';

/// A markup the contractor typed or picked: a percentage or a flat amount.
sealed class MarkupRate extends Equatable {
  const MarkupRate();

  /// Whether the rate adds nothing to the cost.
  bool get isZero;
}

/// A percentage of the cost, kept to one decimal, such as `12.5`.
final class PercentMarkupRate extends MarkupRate {
  /// The percentage, for example `15` for 15%.
  final double percent;

  /// Creates a percentage rate.
  const PercentMarkupRate(this.percent);

  /// No markup.
  static const zero = PercentMarkupRate(0);

  @override
  bool get isZero => percent == 0;

  @override
  List<Object?> get props => [percent];
}

/// A flat amount in whole cents, such as `50000` for $500.00.
final class AmountMarkupRate extends MarkupRate {
  /// The amount in whole cents.
  final int cents;

  /// Creates a flat amount rate.
  const AmountMarkupRate(this.cents);

  @override
  bool get isZero => cents == 0;

  @override
  List<Object?> get props => [cents];
}
