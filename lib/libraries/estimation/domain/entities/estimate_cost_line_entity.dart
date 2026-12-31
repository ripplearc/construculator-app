import 'package:construculator/libraries/estimation/domain/entities/cost_line_category.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_unit.dart';
import 'package:equatable/equatable.dart';

/// One line of an estimate as other features read it: what was bought or
/// done, how much, and the price of one unit.
///
/// A cost item gives one line, and an equipment item with a delivery fee gives
/// a second line for the fee. Every amount is whole cents.
class EstimateCostLine extends Equatable {
  /// Identifies the line. A delivery fee line is the item's id followed by
  /// `-delivery`.
  final String id;

  /// The category the line is counted in.
  final CostLineCategory category;

  /// The name of the cost item the line comes from.
  final String name;

  /// How much the line has, exactly as entered, with no waste added.
  final double quantity;

  /// The unit [quantity] is counted in, or null when the line has no quantity
  /// to print: a delivery fee, a flat equipment job or labor priced per unit
  /// of work.
  final CostLineUnit? unit;

  /// The extra percentage of material added for waste, 0 when the line has
  /// none.
  final double wastePercent;

  /// The price of one unit in whole cents. For labor it already carries the
  /// burden. Waste is not in it, because waste adds to [quantity].
  final int unitPriceCents;

  /// The cost of the whole line in whole cents, as the estimate shows it. It
  /// carries waste and burden. A delivery fee is not in the equipment line.
  final int costCents;

  /// Creates a cost line.
  const EstimateCostLine({
    required this.id,
    required this.category,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.unitPriceCents,
    required this.costCents,
    this.wastePercent = 0,
  });

  @override
  List<Object?> get props => [
    id,
    category,
    name,
    quantity,
    unit,
    wastePercent,
    unitPriceCents,
    costCents,
  ];
}
