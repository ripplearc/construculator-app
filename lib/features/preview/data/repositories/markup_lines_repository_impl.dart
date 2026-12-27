import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/repositories/markup_lines_repository.dart';
import 'package:construculator/features/preview/domain/repositories/preview_lines_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// Reads the markup lines of an estimate, the same ones Preview prices.
class MarkupLinesRepositoryImpl implements MarkupLinesRepository {
  final PreviewLinesRepository _previewLines;

  /// Creates a repository that reads through [previewLines].
  const MarkupLinesRepositoryImpl(this._previewLines);

  @override
  Future<Either<Failure, List<MarkupLine>>> getMarkupLines(
    String estimationId,
  ) async {
    final result = await _previewLines.getPreviewLines(estimationId);
    return result.fold(Left.new, (lines) => Right(lines.markupLines));
  }
}
