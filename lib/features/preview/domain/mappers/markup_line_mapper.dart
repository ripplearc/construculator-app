import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/validators/estimate_cost_line_validator.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';

/// Turns cost lines into the lines the markup maths reads.
///
/// The quantity of a line carries its waste, rounded to the six decimals the
/// markup maths keeps.
class MarkupLineMapper {
  static const int _quantityScale = 1000000;
  static const int _wholePercent = 100;

  final EstimateCostLineValidator _validator;

  /// Creates a mapper that checks lines with [validator].
  const MarkupLineMapper(this._validator);

  /// The markup lines of [lines], in the same order.
  ///
  /// Returns an [EstimationFailure] when a line is outside the limits of
  /// [EstimateCostLineValidator], so no total is worked out from a bad line.
  Either<Failure, List<MarkupLine>> mapAll(List<EstimateCostLine> lines) {
    if (!lines.every(_validator.isWithinLimits)) {
      return const Left(
        EstimationFailure(errorType: EstimationErrorType.unexpectedError),
      );
    }
    return Right(lines.map(_map).toList());
  }

  MarkupLine _map(EstimateCostLine line) => MarkupLine(
    id: line.id,
    category: MarkupCategory.values.byName(line.category.name),
    quantity: _withWaste(line),
    unitPriceCents: line.unitPriceCents,
    costCents: line.costCents,
  );

  double _withWaste(EstimateCostLine line) {
    final quantity = line.quantity * (1 + line.wastePercent / _wholePercent);
    return (quantity * _quantityScale).round() / _quantityScale;
  }
}
