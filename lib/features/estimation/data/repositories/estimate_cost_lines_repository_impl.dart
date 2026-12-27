import 'package:construculator/features/estimation/domain/mappers/cost_item_cost_line_mapper.dart';
import 'package:construculator/features/estimation/domain/repositories/cost_item_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:construculator/libraries/estimation/domain/repositories/estimate_cost_lines_repository.dart';
import 'package:construculator/libraries/logging/app_logger.dart';

/// Reads the cost items an estimate's total counts, with those the server
/// refused, and turns them into cost lines.
class EstimateCostLinesRepositoryImpl implements EstimateCostLinesRepository {
  static final _logger = AppLogger().tag('EstimateCostLinesRepositoryImpl');

  final CostItemRepository _costItems;
  final CostItemCostLineMapper _mapper;

  /// Creates a repository that reads through [costItems].
  const EstimateCostLinesRepositoryImpl(this._costItems, this._mapper);

  @override
  Future<Either<Failure, List<EstimateCostLine>>> getCostLines(
    String estimateId,
  ) async {
    final result = await _costItems.getCountedCostItemsForEstimate(estimateId);
    return result.fold(Left.new, (items) {
      try {
        return Right([for (final item in items) ..._mapper.map(item)]);
      } on UnsupportedError catch (e, stack) {
        _logger.error(
          'A cost item holds an amount that is not a number',
          e,
          stack,
        );
        return const Left(
          EstimationFailure(errorType: EstimationErrorType.unexpectedError),
        );
      }
    });
  }
}
