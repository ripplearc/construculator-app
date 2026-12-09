import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/repositories/trade_stores_repository.dart';
import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/trades.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// Rewrites the stored size a count was made from, as Update does in the
/// value editor opened from the count's pill (UX Design Doc rule 4.7:
/// "Update rewrites the stored row the pill came from"; term 2.18). The row
/// keeps its place in the store, so the strip and the table keep their
/// order, and the next count uses the new size.
///
/// The row rewritten is the one the size is named by ([PieceSize.id]). When
/// that row was deleted from the table while its count stayed on the tape,
/// a stored row of the same width and height, whatever unit each was
/// typed in (4ft x 8ft is 48in x 96in), is rewritten in its stead, so
/// no second row of one size is left (decision tree row 527); only a size
/// the store no longer holds at all is added back as a new row after the
/// last one (decision tree row 409).
///
/// Both unit systems' rows are looked at, the shown system's first: a
/// count made at the Imperial 48in x 96in still names that default under
/// Metric (row 225), and its row, or the default equal to a deleted row, is
/// rewritten in place rather than a row being added.
class UpdateMaterialSizeUseCase {
  final TradeStoresRepository _repository;

  /// Creates the use case over the repository that holds the sizes.
  UpdateMaterialSizeUseCase({required this._repository});

  /// Rewrites [size] of [trade]'s store to [width] × [height], looking
  /// first at the rows shown under [system], answering the size as stored
  /// or the repository's [Failure].
  Future<Either<Failure, StoredSize>> call({
    required Trade trade,
    required PieceSize size,
    required Length width,
    required Length height,
    required MeasurementSystem system,
  }) async {
    final sizes = [
      for (final shownUnder in {system, ...MeasurementSystem.values})
        ...await _repository.watchSizes(trade.sizeStore, shownUnder).first,
    ];
    final row =
        sizes.where((stored) => stored.isTheRowOf(size)).firstOrNull ??
        sizes
            .where(
              (stored) =>
                  stored.width.preciseTicks == size.width.preciseTicks &&
                  stored.height.preciseTicks == size.height.preciseTicks,
            )
            .firstOrNull;
    if (row != null) {
      return _repository.updateSize(row.copyWith(width: width, height: height));
    }
    return _repository.addSize(
      StoredSize(
        store: trade.sizeStore,
        width: width,
        height: height,
        // The repository gives the size its place, after the last one; this
        // value is not read.
        position: 0,
      ),
    );
  }
}
