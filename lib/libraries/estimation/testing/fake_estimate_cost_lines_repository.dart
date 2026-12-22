import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';
import 'package:construculator/libraries/estimation/domain/repositories/estimate_cost_lines_repository.dart';

/// An [EstimateCostLinesRepository] for tests, which holds the lines of each
/// estimate.
class FakeEstimateCostLinesRepository implements EstimateCostLinesRepository {
  final Map<String, List<EstimateCostLine>> _lines = {};

  /// The failure every read returns, or null to read normally.
  Failure? failure;

  /// Makes [lines] the lines of [estimateId].
  void setLines(String estimateId, List<EstimateCostLine> lines) =>
      _lines[estimateId] = lines;

  /// Forgets every line and the failure.
  void reset() {
    _lines.clear();
    failure = null;
  }

  @override
  Future<Either<Failure, List<EstimateCostLine>>> getCostLines(
    String estimateId,
  ) async {
    final failure = this.failure;
    return failure != null
        ? Left(failure)
        : Right(_lines[estimateId] ?? const []);
  }
}
