import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/repositories/markup_lines_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// A fake [MarkupLinesRepository] that returns the lines a test sets.
class FakeMarkupLinesRepository implements MarkupLinesRepository {
  /// The lines [getMarkupLines] returns.
  List<MarkupLine> lines = const [];

  /// The failure [getMarkupLines] returns instead of [lines], when set.
  Failure? failure;

  @override
  Future<Either<Failure, List<MarkupLine>>> getMarkupLines(
    String estimationId,
  ) async {
    final failed = failure;
    return failed == null ? Right(lines) : Left(failed);
  }
}
