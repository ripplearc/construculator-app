import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/repositories/trade_stores_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// Rewrites the waste factor of one unit from the Waste pill's Update (UX
/// Design Doc Section 9: "waste starts at 0% and the Waste pill sets it
/// per unit"; walkthrough 20.2; decision tree row 235: "Waste is stored per
/// unit"). The bloc prices the cost on the display again at what the store
/// answers.
class UpdateWasteFactorUseCase {
  final TradeStoresRepository _repository;

  /// Creates the use case over the trade stores, which hold the waste.
  UpdateWasteFactorUseCase({required this._repository});

  /// Stores [percent] as the waste factor of [unit] and answers it as
  /// stored, or the store's [Failure].
  Future<Either<Failure, StoredWaste>> call({
    required RateUnit unit,
    required double percent,
  }) => _repository.updateWaste(StoredWaste(unit: unit, percent: percent));
}
