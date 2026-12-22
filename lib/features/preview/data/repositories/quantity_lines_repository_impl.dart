import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/mappers/quantity_line_mapper.dart';
import 'package:construculator/features/preview/domain/repositories/quantity_lines_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/repositories/estimate_cost_lines_repository.dart';
import 'package:construculator/libraries/logging/app_logger.dart';

/// Reads the cost lines of an estimate as the Quantities document sees them.
class QuantityLinesRepositoryImpl implements QuantityLinesRepository {
  static final _logger = AppLogger().tag('QuantityLinesRepositoryImpl');

  final EstimateCostLinesRepository _costLines;
  final QuantityLineMapper _mapper;

  /// Creates a repository that reads through [costLines].
  const QuantityLinesRepositoryImpl(this._costLines, this._mapper);

  @override
  Future<Either<Failure, List<QuantityLine>>> getQuantityLines(
    String estimateId,
  ) async {
    final result = await _costLines.getCostLines(estimateId);
    return result.fold(Left.new, (lines) {
      final tooLarge = _mapper.idsAboveQuantityLimit(lines);
      if (tooLarge.isNotEmpty) {
        _logger.warning(
          'Left out of the Quantities of $estimateId, above the quantity '
          'limit: ${tooLarge.join(', ')}',
        );
      }
      return _mapper.mapAll(lines);
    });
  }
}
