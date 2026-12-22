import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/mappers/markup_line_mapper.dart';
import 'package:construculator/features/preview/domain/repositories/markup_lines_repository.dart';
import 'package:construculator/features/preview/domain/validators/estimate_cost_line_validator.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/repositories/estimate_cost_lines_repository.dart';
import 'package:construculator/libraries/logging/app_logger.dart';

/// Reads the cost lines of an estimate as the markup maths sees them.
class MarkupLinesRepositoryImpl implements MarkupLinesRepository {
  static final _logger = AppLogger().tag('MarkupLinesRepositoryImpl');

  final EstimateCostLinesRepository _costLines;
  final MarkupLineMapper _mapper;
  final EstimateCostLineValidator _validator;

  /// Creates a repository that reads through [costLines] and names a line
  /// outside its limits with [validator].
  const MarkupLinesRepositoryImpl(
    this._costLines,
    this._mapper,
    this._validator,
  );

  @override
  Future<Either<Failure, List<MarkupLine>>> getMarkupLines(
    String estimateId,
  ) async {
    final result = await _costLines.getCostLines(estimateId);
    return result.fold(Left.new, (lines) {
      final mapped = _mapper.mapAll(lines);
      if (mapped.isLeft()) {
        _logger.error(
          'Cost lines of $estimateId are outside their limits: '
          '${_validator.idsOutsideLimits(lines).join(', ')}',
        );
      }
      return mapped;
    });
  }
}
