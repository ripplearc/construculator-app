import 'dart:async';

import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/repositories/calculator_rates_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// The rates store on the phone while one user stays signed in: empty for a
/// new account, since the app never shows a made-up price (decision tree
/// row 593), then every price the user saved, kept in memory and in
/// [RateUnit]'s order, closing the calculator included. The company's saved
/// rates in `your_rates` (CA-1304) are not read yet: the interface that
/// estimation implements over them is this one, and the binding moves there
/// when it lands, with nothing else to change.
class CalculatorRatesRepositoryImpl implements CalculatorRatesRepository {
  final Map<RateUnit, StoredRate> _rates = {};

  final _changes = StreamController<void>.broadcast();

  /// Creates the store with no rate in it.
  CalculatorRatesRepositoryImpl();

  @override
  Stream<List<StoredRate>> watchRates() =>
      Stream<List<StoredRate>>.multi((controller) {
        controller.add(_snapshot);
        final subscription = _changes.stream.listen(
          (_) => controller.add(_snapshot),
          onDone: controller.close,
        );
        controller.onCancel = () => unawaited(subscription.cancel());
      });

  @override
  Future<Either<Failure, StoredRate>> updateRate(StoredRate rate) async {
    // TODO: [CA-1569] Save the first price through the price sheet, and price
    // the other units of its kind from it (rows 593 and 626).
    // https://ripplearc.youtrack.cloud/issue/CA-1569
    // TODO: [CA-1525] Save a price from the rates and waste table too
    // (row 629).
    // https://ripplearc.youtrack.cloud/issue/CA-1525
    // TODO: [CA-1304] Keep the price with the company's saved rates in
    // `your_rates`; here it is lost when the app ends.
    // https://ripplearc.youtrack.cloud/issue/CA-1304
    _rates[rate.unit] = rate;
    if (!_changes.isClosed) _changes.add(null);
    return Right(rate);
  }

  @override
  void dispose() {
    unawaited(_changes.close());
  }

  List<StoredRate> get _snapshot => [
    for (final unit in RateUnit.values) ?_rates[unit],
  ];
}
