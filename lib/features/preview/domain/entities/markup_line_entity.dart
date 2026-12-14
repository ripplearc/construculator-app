import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:equatable/equatable.dart';

/// One cost line as the markup maths sees it.
///
/// [unitPriceCents] already carries burden, and [quantity] already carries
/// waste. A delivery fee is its own line with a quantity of 1, tied to the
/// line it belongs to through [deliveryOfLineId].
///
/// The name, the units and [printedQuantity] are only read by the Detailed
/// level, which prints each line. The Summary level and the maths ignore them.
/// A line that carries a unit price on the Detailed level needs a [rateUnit],
/// and a [quantityUnit] that already agrees with its quantity, for example
/// `1 day` and `4 days`.
class MarkupLine extends Equatable {
  /// Identifies the line in the result.
  final String id;

  /// The category whose markup applies to this line.
  final MarkupCategory category;

  /// How many units the line has, for example `410.67` ft².
  final double quantity;

  /// The price of one unit in whole cents.
  final int unitPriceCents;

  /// The name the line prints, for example `Flooring`.
  final String name;

  /// The quantity the line prints, or null to print [quantity].
  ///
  /// It differs from [quantity] when the price includes waste, because the
  /// waste never prints: 13.25 sheets print, and 14.575 sheets are priced.
  final double? printedQuantity;

  /// The unit printed after the quantity, for example `ft²`, `h` or `days`.
  final String quantityUnit;

  /// The unit printed after a unit price, for example `h` or `day`, so the
  /// price reads `$52.00/h`.
  final String rateUnit;

  /// The id of the line this delivery fee belongs to, or null when this line
  /// is not a delivery fee.
  final String? deliveryOfLineId;

  /// Creates a cost line.
  const MarkupLine({
    required this.id,
    required this.category,
    required this.quantity,
    required this.unitPriceCents,
    this.name = '',
    this.printedQuantity,
    this.quantityUnit = '',
    this.rateUnit = '',
    this.deliveryOfLineId,
  });

  @override
  List<Object?> get props => [
    id,
    category,
    quantity,
    unitPriceCents,
    name,
    printedQuantity,
    quantityUnit,
    rateUnit,
    deliveryOfLineId,
  ];
}
