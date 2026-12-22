// coverage:ignore-file
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/libraries/either/interfaces/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// Reads the cost lines of an estimate as the Quantities document prints them.
abstract class QuantityLinesRepository {
  /// Reads the lines of [estimateId], in the order they were entered.
  ///
  /// Returns a [Failure] when the phone cannot read the cost items. Every line
  /// keeps the limits of a quantity line: a finite quantity from 0 to
  /// [QuantityLine.maxQuantity] and a finite waste from 0 to
  /// [QuantityLine.maxWastePercent].
  Future<Either<Failure, List<QuantityLine>>> getQuantityLines(
    String estimateId,
  );
}
