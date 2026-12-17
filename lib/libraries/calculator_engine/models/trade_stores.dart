import 'package:construculator/libraries/calculator_engine/cost.dart';
import 'package:construculator/libraries/calculator_engine/trades.dart';
import 'package:equatable/equatable.dart';

/// The trade stores as the ladder reads them (UX Design Doc term 2.16): the
/// stored sizes a trade counts by, the densities a volume is weighed in and
/// the rates a value is priced at, in the user's order, under the unit
/// system in force. A snapshot, so that the same tape over the same stores
/// always earns the same strip (requirement R5).
final class TradeStores extends Equatable {
  /// The drywall sheet sizes.
  final List<PieceSize> sheetSizes;

  /// The masonry piece sizes.
  final List<PieceSize> masonrySizes;

  /// The named densities a volume is weighed in, in the user's order.
  final List<NamedDensity> densities;

  /// The rate and waste of every unit a cost is quoted per (Section 9,
  /// "Cost"), one per [RateUnit] the store holds.
  final List<CostRate> rates;

  /// The stores holding [sheetSizes], [masonrySizes], [densities] and
  /// [rates]; all empty until the store has answered.
  const TradeStores({
    this.sheetSizes = const [],
    this.masonrySizes = const [],
    this.densities = const [],
    this.rates = const [],
  });

  /// These stores with [sheetSizes] in place of the sheet sizes, and every
  /// other store kept, so a deleted sheet row keeps the densities and the
  /// rates beside it.
  TradeStores copyWith({List<PieceSize>? sheetSizes}) => TradeStores(
    sheetSizes: sheetSizes ?? this.sheetSizes,
    masonrySizes: masonrySizes,
    densities: densities,
    rates: rates,
  );

  /// The sizes [trade] counts by.
  List<PieceSize> sizesFor(Trade trade) => switch (trade) {
    Trade.drywall => sheetSizes,
    Trade.masonry => masonrySizes,
  };

  @override
  List<Object?> get props => [sheetSizes, masonrySizes, densities, rates];
}
