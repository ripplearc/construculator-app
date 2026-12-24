// coverage:ignore-file
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/libraries/either/interfaces/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// Reads the cost lines of an estimate as the markup maths sees them.
// TODO: [CA-1611] Build the implementation that turns an estimate's cost items into these lines. https://ripplearc.youtrack.cloud/issue/CA-1611
abstract class MarkupLinesRepository {
  /// Reads the lines of [estimateId], in the order they were entered.
  ///
  /// Returns a [Failure] when the phone cannot read the cost items.
  Future<Either<Failure, List<MarkupLine>>> getMarkupLines(String estimateId);
}
