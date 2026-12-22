import 'package:equatable/equatable.dart';

/// What an estimate costs, what a markup adds and what the client is charged,
/// in whole cents.
///
/// This is the library-level view of the charge. The markup maths of CA-1502
/// keeps its own result inside the preview feature, and CA-1611 maps one to the
/// other.
class EstimateCharge extends Equatable {
  static const int _centsPerDollar = 100;

  /// The sum of every line total, with no markup.
  final int costCents;

  /// What the markup adds to the cost.
  final int markupCents;

  /// Creates a charge from its cost and markup.
  const EstimateCharge({required this.costCents, required this.markupCents});

  /// Creates a charge from a [cost] in dollars, rounded to the cent.
  factory EstimateCharge.fromCost({
    required double cost,
    required int markupCents,
  }) => EstimateCharge(
    costCents: (cost * _centsPerDollar).round(),
    markupCents: markupCents,
  );

  /// The cost plus the markup: the amount every screen calls Total.
  int get totalCents => costCents + markupCents;

  /// [costCents] in dollars.
  double get cost => costCents / _centsPerDollar;

  /// [markupCents] in dollars.
  double get markup => markupCents / _centsPerDollar;

  /// [totalCents] in dollars.
  double get total => totalCents / _centsPerDollar;

  /// Whether the markup changes the cost, so a Total that differs from the cost
  /// is always explained.
  bool get hasMarkup => markupCents != 0;

  @override
  List<Object?> get props => [costCents, markupCents];
}
