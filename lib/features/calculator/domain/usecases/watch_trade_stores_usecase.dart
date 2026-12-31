import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/repositories/calculator_rates_repository.dart';
import 'package:construculator/features/calculator/domain/repositories/trade_stores_repository.dart';
import 'package:construculator/libraries/calculator_engine/cost.dart';
import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/models/trade_stores.dart';
import 'package:construculator/libraries/calculator_engine/trades.dart';
import 'package:rxdart/rxdart.dart';

/// The trade stores as the ladder reads them, through the trade-stores
/// repository and the rates repository (UX Design Doc term 2.16, rule 4.4;
/// requirements R9 to R11): one [TradeStores] holding the sheet sizes and
/// the masonry sizes under the unit system in force, the densities, and
/// every saved rate with the waste factor of its unit, in the user's order,
/// re-emitted whenever any of the stores changes — a size added or deleted
/// in the detail panel, a material added there, or a rate or a waste the
/// pills rewrote, shows up in the next emission, and the strip counts,
/// weighs and prices by it without being asked.
///
/// The engine counts over a [PieceSize], weighs over a [NamedDensity] and
/// prices over a [CostRate]; this is where a stored size, a stored density
/// and a stored rate with its waste become one ([StoredSize.piece],
/// [_densityOf], [_ratesOf]), which keeps the engine free of the feature's
/// entities. The stream is built on the repositories' own watches, so it
/// ends when they are disposed.
class WatchTradeStoresUseCase {
  final TradeStoresRepository _repository;
  final CalculatorRatesRepository _rates;

  /// Creates the use case over the repository that holds the stores and
  /// the one that holds the rates.
  WatchTradeStoresUseCase({required this._repository, required this._rates});

  /// The stores as the ladder reads them under [system], now and after
  /// every change; a snapshot equal to the last is not emitted again.
  Stream<TradeStores> call({required MeasurementSystem system}) =>
      Rx.combineLatest5(
        _repository.watchSizes(SizeStore.sheet, system),
        _repository.watchSizes(SizeStore.masonry, system),
        _repository.watchDensities(),
        _rates.watchRates(),
        _repository.watchWaste(),
        (sheets, pieces, densities, rates, waste) => TradeStores(
          sheetSizes: [for (final size in sheets) size.piece],
          masonrySizes: [for (final size in pieces) size.piece],
          densities: [for (final density in densities) _densityOf(density)],
          rates: _ratesOf(rates, waste),
        ),
      ).distinct();

  static NamedDensity _densityOf(StoredDensity density) => NamedDensity(
    name: density.name,
    poundsPerCubicYard: density.poundsPerCubicYard,
  );

  static List<CostRate> _ratesOf(
    List<StoredRate> rates,
    List<StoredWaste> waste,
  ) =>
      // Each rate with the waste factor stored for its unit, 0% where none is.
      [
        for (final rate in rates)
          CostRate(
            unit: rate.unit,
            dollars: rate.dollars,
            wastePercent:
                waste
                    .where((w) => w.unit == rate.unit)
                    .map((w) => w.percent)
                    .firstOrNull ??
                0,
          ),
      ];
}
