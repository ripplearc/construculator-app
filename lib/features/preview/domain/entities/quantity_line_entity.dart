import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:equatable/equatable.dart';

/// One cost line as the Quantities document prints it: a name, the exact
/// quantity and its unit.
///
/// The repository that builds the lines must give a finite [quantity] of zero
/// to [maxQuantity] and a finite [wastePercent] of zero to
/// [maxWastePercent]. Larger or invalid numbers cannot be printed or rounded
/// up to an order exactly. The constructor only asserts this, so a release
/// build does not check it: the repository must reject or clamp such lines.
class QuantityLine extends Equatable {
  /// The largest quantity that can be printed and ordered exactly.
  static const double maxQuantity = 10000000;

  /// The largest waste percentage that can be added exactly.
  static const double maxWastePercent = 1000;

  /// Identifies the line.
  final String id;

  /// The category the line is printed under.
  final MarkupCategory category;

  /// The name printed on the line.
  final String name;

  /// How much the job needs, with no waste added.
  final double quantity;

  /// The unit [quantity] is counted in. Labor is in the unit it was priced in,
  /// hours or days, and equipment is in the unit that was entered.
  final QuantityUnit unit;

  /// The extra percentage the line adds for waste, 0 when it has none.
  final double wastePercent;

  /// Creates a quantity line.
  const QuantityLine({
    required this.id,
    required this.category,
    required this.name,
    required this.quantity,
    required this.unit,
    this.wastePercent = 0,
  }) : assert(
         quantity >= 0 && quantity <= maxQuantity,
         'quantity must be from 0 to maxQuantity',
       ),
       assert(
         wastePercent >= 0 && wastePercent <= maxWastePercent,
         'wastePercent must be from 0 to maxWastePercent',
       );

  @override
  List<Object?> get props => [id, category, name, quantity, unit, wastePercent];
}
