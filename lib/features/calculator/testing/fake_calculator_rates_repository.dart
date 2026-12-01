import 'dart:async';

import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/repositories/calculator_rates_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// Fake [CalculatorRatesRepository] for testing the calculator: empty for a
/// new account, as the real one is (row 593), or holding a price for every
/// unit ([FakeCalculatorRatesRepository.withEveryPriceSaved]). It lets a test
/// fail the next write or sign the user out, as the trade stores fake does.
class FakeCalculatorRatesRepository implements CalculatorRatesRepository {
  /// A price for every unit, in [RateUnit]'s order: the prices the decision
  /// tree's cost rows use (row 236).
  static const List<StoredRate> everyPrice = [
    StoredRate(unit: RateUnit.squareFoot, dollars: 12.3),
    StoredRate(unit: RateUnit.squareYard, dollars: 123),
    StoredRate(unit: RateUnit.squareMetre, dollars: 132),
    StoredRate(unit: RateUnit.squareInch, dollars: 0.09),
    StoredRate(unit: RateUnit.cubicFoot, dollars: 6.5),
    StoredRate(unit: RateUnit.cubicYard, dollars: 150),
    StoredRate(unit: RateUnit.cubicMetre, dollars: 196),
    StoredRate(unit: RateUnit.sheet, dollars: 14.5),
    StoredRate(unit: RateUnit.thousandBoardFeet, dollars: 412),
  ];

  /// The failure every write answers with while set.
  Failure? writeFailure;

  /// What every write waits on before it answers while set, as a store
  /// that is slow to answer.
  Future<void>? writeGate;

  /// Whether a user is signed in; a write with nobody signed in is refused.
  bool signedIn = true;

  final Map<RateUnit, StoredRate> _rates;

  final _changes = StreamController<void>.broadcast();

  /// Creates the store of a new account, with no price in it.
  FakeCalculatorRatesRepository() : _rates = {};

  /// Creates the store of a user who saved [everyPrice].
  FakeCalculatorRatesRepository.withEveryPriceSaved()
    : _rates = {for (final rate in everyPrice) rate.unit: rate};

  /// Every saved rate, in [RateUnit]'s order.
  List<StoredRate> get rates => [
    for (final unit in RateUnit.values) ?_rates[unit],
  ];

  @override
  Stream<List<StoredRate>> watchRates() =>
      Stream<List<StoredRate>>.multi((controller) {
        controller.add(rates);
        final subscription = _changes.stream.listen(
          (_) => controller.add(rates),
          onDone: controller.close,
        );
        controller.onCancel = () => unawaited(subscription.cancel());
      });

  @override
  Future<Either<Failure, StoredRate>> updateRate(StoredRate rate) async {
    if (writeGate case final gate?) await gate;
    if (!signedIn) {
      return const Left(
        CalculatorFailure(errorType: CalculatorErrorType.notSignedIn),
      );
    }
    if (writeFailure case final failure?) return Left(failure);
    _rates[rate.unit] = rate;
    if (!_changes.isClosed) _changes.add(null);
    return Right(rate);
  }

  @override
  void dispose() {
    unawaited(_changes.close());
  }
}
