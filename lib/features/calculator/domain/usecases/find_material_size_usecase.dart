import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/repositories/trade_stores_repository.dart';
import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/trades.dart';

/// Finds the stored row a count was made from, under either unit system,
/// so a row gone from the table can be told apart from one rewritten on
/// another phone: a default edited there takes a new name in the table but
/// is still the row the count names ([StoredSize.isTheRowOf]), while a
/// deleted row is no longer stored at all (decision tree row 409).
class FindMaterialSizeUseCase {
  final TradeStoresRepository _repository;

  /// Creates the use case over the repository that holds the sizes.
  FindMaterialSizeUseCase({required this._repository});

  /// Answers the row of [trade]'s store that [size] is named by, or `null`
  /// when the store no longer holds it.
  Future<StoredSize?> call({
    required Trade trade,
    required PieceSize size,
  }) async {
    for (final system in MeasurementSystem.values) {
      final sizes = await _repository.watchSizes(trade.sizeStore, system).first;
      for (final stored in sizes) {
        if (stored.isTheRowOf(size)) return stored;
      }
    }
    return null;
  }
}
