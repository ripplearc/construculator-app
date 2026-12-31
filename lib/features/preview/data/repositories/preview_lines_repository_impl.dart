import 'package:construculator/features/preview/domain/entities/preview_lines_entity.dart';
import 'package:construculator/features/preview/domain/mappers/markup_line_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/quantity_line_mapper.dart';
import 'package:construculator/features/preview/domain/repositories/preview_lines_repository.dart';
import 'package:construculator/features/preview/domain/validators/estimate_cost_line_validator.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';
import 'package:construculator/libraries/estimation/domain/repositories/estimate_cost_lines_repository.dart';
import 'package:construculator/libraries/logging/app_logger.dart';

/// Builds the markup lines and the quantity lines of an estimate from one read
/// of its cost lines.
class PreviewLinesRepositoryImpl implements PreviewLinesRepository {
  static final _logger = AppLogger().tag('PreviewLinesRepositoryImpl');

  final EstimateCostLinesRepository _costLines;
  final MarkupLineMapper _markupMapper;
  final QuantityLineMapper _quantityMapper;
  final EstimateCostLineValidator _validator;

  /// Creates a repository that reads through [costLines] and names a line
  /// outside its limits with [validator].
  const PreviewLinesRepositoryImpl(
    this._costLines,
    this._markupMapper,
    this._quantityMapper,
    this._validator,
  );

  @override
  Future<Either<Failure, PreviewLines>> getPreviewLines(
    String estimateId,
  ) async {
    final result = await _costLines.getCostLines(estimateId);
    return result.fold(Left.new, (lines) => _mapAll(estimateId, lines));
  }

  Either<Failure, PreviewLines> _mapAll(
    String estimateId,
    List<EstimateCostLine> lines,
  ) {
    final outside = _validator.idsOutsideLimits(lines);
    if (outside.isNotEmpty) {
      _logger.error(
        'Cost lines of $estimateId are outside their limits: '
        '${outside.join(', ')}',
      );
    }
    final tooLarge = _quantityMapper.idsAboveQuantityLimit(lines);
    if (tooLarge.isNotEmpty) {
      _logger.warning(
        'Left out of the Quantities of $estimateId, above the quantity '
        'limit: ${tooLarge.join(', ')}',
      );
    }
    return _markupMapper
        .mapAll(lines)
        .fold(
          Left.new,
          (markupLines) => _quantityMapper
              .mapAll(lines)
              .fold(
                Left.new,
                (quantityLines) => Right(
                  PreviewLines(
                    markupLines: markupLines,
                    quantityLines: quantityLines,
                  ),
                ),
              ),
        );
  }
}
