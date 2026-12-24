import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/repositories/markup_lines_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// A [MarkupLinesRepository] for tests, which holds the lines of each estimate.
class FakeMarkupLinesRepository implements MarkupLinesRepository {
  final Map<String, List<MarkupLine>> _lines = {};

  /// The failure every read returns, or null to read normally.
  Failure? failure;

  /// Makes [lines] the lines of [estimateId].
  void setLines(String estimateId, List<MarkupLine> lines) =>
      _lines[estimateId] = lines;

  /// Forgets every line and the failure.
  void reset() {
    _lines.clear();
    failure = null;
  }

  @override
  Future<Either<Failure, List<MarkupLine>>> getMarkupLines(
    String estimateId,
  ) async {
    final failure = this.failure;
    return failure != null
        ? Left(failure)
        : Right(_lines[estimateId] ?? const []);
  }
}
