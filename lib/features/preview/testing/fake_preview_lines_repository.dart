import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_lines_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/repositories/preview_lines_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// A [PreviewLinesRepository] for tests, which holds the lines of each
/// estimate.
class FakePreviewLinesRepository implements PreviewLinesRepository {
  final Map<String, PreviewLines> _lines = {};

  /// The failure every read returns, or null to read normally.
  Failure? failure;

  /// Makes [markupLines] and [quantityLines] the lines of [estimateId].
  void setLines(
    String estimateId, {
    List<MarkupLine> markupLines = const [],
    List<QuantityLine> quantityLines = const [],
  }) => _lines[estimateId] = PreviewLines(
    markupLines: markupLines,
    quantityLines: quantityLines,
  );

  /// Forgets every line and the failure.
  void reset() {
    _lines.clear();
    failure = null;
  }

  @override
  Future<Either<Failure, PreviewLines>> getPreviewLines(
    String estimateId,
  ) async {
    final failure = this.failure;
    return failure != null
        ? Left(failure)
        : Right(
            _lines[estimateId] ??
                const PreviewLines(markupLines: [], quantityLines: []),
          );
  }
}
