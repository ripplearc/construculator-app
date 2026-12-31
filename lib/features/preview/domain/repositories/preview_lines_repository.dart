// coverage:ignore-file
import 'package:construculator/features/preview/domain/entities/preview_lines_entity.dart';
import 'package:construculator/libraries/either/interfaces/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// Reads the lines the Preview document is made from.
abstract class PreviewLinesRepository {
  /// Reads the cost lines of [estimateId] once, and gives them as markup lines
  /// and as quantity lines, in the order they were entered. Nothing is kept
  /// for the next call.
  ///
  /// A line whose quantity is too large to print is not in the quantity lines.
  /// Returns a [Failure] when the cost lines cannot be read, or when one of
  /// them is outside the limits of the markup maths.
  Future<Either<Failure, PreviewLines>> getPreviewLines(String estimateId);
}
