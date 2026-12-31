import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:construculator/features/preview/domain/validators/estimate_cost_line_validator.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';

/// Turns cost lines into the lines the Quantities document prints.
///
/// A line with no unit has no quantity to print, so it is left out. A line
/// with a quantity above [QuantityLine.maxQuantity] cannot be printed either,
/// so it is left out too, see [idsAboveQuantityLimit]. A quantity keeps its
/// exact value, and the waste stays apart.
class QuantityLineMapper {
  final EstimateCostLineValidator _validator;

  /// Creates a mapper that checks lines with [validator].
  const QuantityLineMapper(this._validator);

  /// The quantity lines of [lines], in the same order.
  ///
  /// Returns an [EstimationFailure] when a line is outside the limits of
  /// [EstimateCostLineValidator].
  Either<Failure, List<QuantityLine>> mapAll(List<EstimateCostLine> lines) {
    final quantityLines = <QuantityLine>[];
    for (final line in lines) {
      final unit = line.unit;
      if (unit == null) continue;
      if (!_validator.isWithinLimits(line)) {
        return const Left(
          EstimationFailure(errorType: EstimationErrorType.unexpectedError),
        );
      }
      // TODO: [CA-1697] remove this skip once the forms cap quantity at 10,000,000
      // https://ripplearc.youtrack.cloud/issue/CA-1697
      if (line.quantity > QuantityLine.maxQuantity) continue;
      quantityLines.add(
        QuantityLine(
          id: line.id,
          category: MarkupCategory.values.byName(line.category.name),
          name: line.name,
          quantity: line.quantity,
          unit: QuantityUnit.values.byName(unit.name),
          wastePercent: line.wastePercent,
        ),
      );
    }
    return Right(quantityLines);
  }

  /// The ids of the lines of [lines] that [mapAll] leaves out only because
  /// their quantity is above [QuantityLine.maxQuantity].
  List<String> idsAboveQuantityLimit(List<EstimateCostLine> lines) => [
    for (final line in lines)
      if (line.unit != null &&
          _validator.isWithinLimits(line) &&
          line.quantity > QuantityLine.maxQuantity)
        line.id,
  ];
}
