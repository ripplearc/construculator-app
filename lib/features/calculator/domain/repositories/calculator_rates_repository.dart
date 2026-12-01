// coverage:ignore-file
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// The rates a cost is priced at (UX Design Doc Section 9, "Cost": "Rates
/// are stored per unit"), one per [RateUnit] the user saved a price for,
/// read by the Cost chip and rewritten by the Rate pill's Update (decision
/// tree rows 234 and 593). The rates are the one calculator store that is not a
/// trade store: since the decision of 28 October 2026 (CA-1304) a
/// calculator rate is the company's saved rate in `your_rates`, read and
/// written through this interface, which estimation implements.
///
/// `watch` emits the rates the user saved as they are now, none for a new
/// account (row 593), in [RateUnit]'s order, and again after each change. A
/// write answers with what was stored or a [Failure], never a throw.
abstract class CalculatorRatesRepository {
  /// Every saved rate, at most one per [RateUnit], in the enum's order.
  Stream<List<StoredRate>> watchRates();

  /// Stores the rate of one unit, in place of the one it had, and answers
  /// it as stored.
  Future<Either<Failure, StoredRate>> updateRate(StoredRate rate);

  /// Ends every stream handed out.
  void dispose();
}
