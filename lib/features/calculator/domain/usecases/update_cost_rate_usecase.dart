import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/repositories/calculator_rates_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// Rewrites the rate of one unit from the Rate pill's Update (UX Design
/// Doc rule 4.7: "editing the pill recomputes the result and updates the
/// store"; walkthrough 20.1; decision tree row 234: "The store keeps
/// \$15/ft², so the next ft² cost offer uses it"). The bloc prices the cost
/// on the display again at what the store answers.
class UpdateCostRateUseCase {
  final CalculatorRatesRepository _repository;

  /// Creates the use case over the rates store.
  UpdateCostRateUseCase({required this._repository});

  /// Stores [dollars] as the rate per [unit] and answers the rate as stored,
  /// or the store's [Failure].
  Future<Either<Failure, StoredRate>> call({
    required RateUnit unit,
    required double dollars,
  }) => _repository.updateRate(StoredRate(unit: unit, dollars: dollars));
}
