import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/repositories/markup_lines_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// A fake [MarkupLinesRepository] that returns the lines a test sets.
class FakeMarkupLinesRepository implements MarkupLinesRepository {
  final Map<String, List<MarkupLine>> _linesByEstimate = {};

  /// The lines of every estimate that [setLines] was not called for.
  List<MarkupLine> lines = const [];

  /// The failure [getMarkupLines] returns instead of the lines, when set.
  Failure? failure;

  /// Makes [lines] the lines of [estimationId].
  void setLines(String estimationId, List<MarkupLine> lines) =>
      _linesByEstimate[estimationId] = lines;

  /// Forgets every line and the failure.
  void reset() {
    _linesByEstimate.clear();
    lines = const [];
    failure = null;
  }

  @override
  Future<Either<Failure, List<MarkupLine>>> getMarkupLines(
    String estimationId,
  ) async {
    final failed = failure;
    return failed == null
        ? Right(_linesByEstimate[estimationId] ?? lines)
        : Left(failed);
  }
}
