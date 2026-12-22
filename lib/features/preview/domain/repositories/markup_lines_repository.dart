// coverage:ignore-file
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/libraries/either/interfaces/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// The cost lines of an estimate as the markup maths reads them.
abstract class MarkupLinesRepository {
  /// Reads the lines of the estimate [estimationId], or a [Failure] when they
  /// cannot be read.
  Future<Either<Failure, List<MarkupLine>>> getMarkupLines(String estimationId);
}
