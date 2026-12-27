// coverage:ignore-file
import 'package:construculator/libraries/either/interfaces/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';

/// Reads the cost lines of an estimate for features that must not import the
/// estimation feature.
abstract class EstimateCostLinesRepository {
  /// Reads the lines of [estimateId] that its total counts: the lines on the
  /// server in the order they were entered, then the lines the server refused,
  /// then the lines saved only on this phone.
  ///
  /// An estimate with no cost items gives an empty list. Returns a [Failure]
  /// when the cost items cannot be read, or when one of them holds an amount
  /// that cannot be turned into whole cents.
  Future<Either<Failure, List<EstimateCostLine>>> getCostLines(
    String estimateId,
  );
}
