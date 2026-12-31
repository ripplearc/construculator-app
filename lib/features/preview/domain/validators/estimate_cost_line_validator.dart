import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';

/// Checks that a cost line holds numbers the markup maths and the Quantities
/// document can use.
class EstimateCostLineValidator {
  /// Creates a validator.
  const EstimateCostLineValidator();

  /// Whether [line] has a finite quantity of zero or more, a waste from 0 to
  /// [QuantityLine.maxWastePercent], and a price and a cost of zero or more.
  bool isWithinLimits(EstimateCostLine line) =>
      line.quantity.isFinite &&
      line.quantity >= 0 &&
      line.wastePercent >= 0 &&
      line.wastePercent <= QuantityLine.maxWastePercent &&
      line.unitPriceCents >= 0 &&
      line.costCents >= 0;

  /// The ids of the lines in [lines] that are outside the limits of
  /// [isWithinLimits], in the same order.
  List<String> idsOutsideLimits(List<EstimateCostLine> lines) => [
    for (final line in lines)
      if (!isWithinLimits(line)) line.id,
  ];
}
