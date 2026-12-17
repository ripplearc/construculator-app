import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';
import 'package:construculator/libraries/calculator_engine/quantity_formatter.dart';
import 'package:equatable/equatable.dart';

/// The units a cost is quoted per (UX Design Doc Section 9, "Cost"): what
/// a rate is per, and what the Waste pill sets waste per. A quantity on the
/// display is priced in the unit it is shown in, so 16,000ft² takes the
/// ft² rate and 1750.7yd³ the yd³ one; lumber is the one rate quoted per
/// thousand board feet ("$412 per 1,000 bf"). A quantity in a unit with no
/// rate — an acre, in³ (decision tree row 589), a bare number that is no
/// count — has no cost.
enum RateUnit {
  /// $/ft²
  squareFoot(Unit.foot, power: 2, basis: 'ft²'),

  /// $/yd²
  squareYard(Unit.yard, power: 2, basis: 'yd²'),

  /// $/m²
  squareMetre(Unit.metre, power: 2, basis: 'm²'),

  /// $/in²
  squareInch(Unit.inch, power: 2, basis: 'in²'),

  /// $/ft³
  cubicFoot(Unit.foot, power: 3, basis: 'ft³'),

  /// $/yd³
  cubicYard(Unit.yard, power: 3, basis: 'yd³'),

  /// $/m³
  cubicMetre(Unit.metre, power: 3, basis: 'm³'),

  /// $ per sheet: a drywall count is priced by the count it shows.
  sheet(null, power: 0, basis: 'sheet'),

  /// $ per 1,000 board feet, how lumber is priced.
  thousandBoardFeet(
    Unit.boardFoot,
    power: 1,
    quantityPer: 1000,
    basis: '1,000bf',
  );

  /// The length unit the priced quantity is written in, raised to
  /// [power]; `null` for a count.
  final Unit? unit;

  /// 2 for an area, 3 for a volume, 1 for board feet, 0 for a count.
  final int power;

  /// How many of the quantity one rate buys: 1,000 for lumber, 1 for the
  /// rest.
  final int quantityPer;

  /// The text after the slash in "\$12.30/ft²" and "\$412.00/1,000bf": the
  /// unit as the tape writes it, or the thousand of board feet.
  final String basis;

  /// A unit that prices [unit] raised to [power], [quantityPer] of it to
  /// the rate, written after the slash as [basis].
  const RateUnit(
    this.unit, {
    required this.power,
    required this.basis,
    this.quantityPer = 1,
  });

  /// The unit [value] is priced per, by the unit it is shown in; `null`
  /// for a value no rate is quoted per. An area in cm² or mm² is priced at
  /// the m² rate and a volume in cm³ or mm³ at the m³ rate, as there is no
  /// price per a smaller metric unit (decision tree row 677). A count is
  /// only priced when the caller says it is a sheet count.
  static RateUnit? of(Quantity value) {
    final (shownIn, power) = switch (value) {
      Area(:final unit) => (unit, 2),
      Volume(unit: Unit.boardFoot) => (Unit.boardFoot, 1),
      Volume(:final unit) => (unit, 3),
      _ => (null, 0),
    };
    final unit = switch (shownIn) {
      Unit.centimetre || Unit.millimetre => Unit.metre,
      _ => shownIn,
    };
    if (unit == null) return null;
    for (final rate in values) {
      if (rate.unit == unit && rate.power == power) return rate;
    }
    return null;
  }
}

/// A rate as the store holds it for one [RateUnit] (Section 9: "Rates are
/// stored per unit; waste starts at 0% and the Waste pill sets it per
/// unit"): the dollars one [RateUnit.quantityPer] of the quantity costs,
/// and the waste factor in percent.
final class CostRate extends Equatable {
  /// The unit the rate is per.
  final RateUnit unit;

  /// Dollars per [RateUnit.quantityPer] of the quantity.
  final double dollars;

  /// The waste factor in percent, 0 until the Waste pill sets it.
  final double wastePercent;

  /// [dollars] per [unit], with [wastePercent] of waste.
  const CostRate({
    required this.unit,
    required this.dollars,
    this.wastePercent = 0,
  });

  /// Whether the rate can price anything: a finite number of dollars, zero
  /// or more, and a finite waste factor of zero or more. A rate below zero
  /// is no price, and waste below zero no allowance, so the pill editor
  /// keeps the last good one.
  bool get isUsable =>
      dollars.isFinite &&
      dollars >= 0 &&
      wastePercent.isFinite &&
      wastePercent >= 0;

  /// The same rate with [dollars] or [wastePercent] replaced.
  CostRate copyWith({double? dollars, double? wastePercent}) => CostRate(
    unit: unit,
    dollars: dollars ?? this.dollars,
    wastePercent: wastePercent ?? this.wastePercent,
  );

  @override
  List<Object?> get props => [unit, dollars, wastePercent];
}

/// The cost of a quantity at a stored rate (UX Design Doc Section 9,
/// "Cost": cost = quantity × rate × (1 + waste ÷ 100), where quantity is
/// the value expressed in the rate's unit; "Sheets are priced by the
/// displayed count"; requirement R10). The offer the strip makes for any
/// priced value on the display, and, once accepted, the result that carries
/// its Rate and Waste pills. A recount after a pill is edited goes through
/// [recount], which keeps the quantity the cost was made from.
///
/// The quantity is priced as the display shows it, in every unit, with no
/// rounding up to an order amount (row 624; decision tree rows 237 and
/// 238: "Each cost uses the shown quantity"; row 464: "The cost uses the
/// shown count: 1.56 × $10.00 = $15.60. Never $15.63, which uses the
/// stored count"): a result at two decimals in the rate's unit, and a
/// typed value as it was typed, so 0.0741yd³ typed costs 0.0741 × the yd³
/// rate. A volume is priced as it was first made, before any unit tap, at
/// the rate of that unit, as a weight is weighed
/// ([MaterialWeight.cubicYardsAsFirstMade]; rule 4.15): 2ft³ keeps its cost
/// once the Yards key writes it as 0.07yd³ (row 624, Case 4). A count that
/// shows 0.00 costs $0.00 (row 467: "0.00 is a number, not words").
final class MaterialCost extends Equatable {
  /// The key the strip labels the offer and the accepted cost by.
  static const String key = 'Cost';

  /// The quantity priced: an area, a volume, board feet, or a sheet count.
  final Quantity quantity;

  /// The rate it is priced at.
  final CostRate rate;

  /// Whether [quantity] is a value the user typed, which the display shows
  /// as typed, so it is priced as stored; a result is shown, and priced,
  /// rounded.
  final bool isTyped;

  /// [quantity] at [rate], typed when [isTyped]. The caller pairs them
  /// through [of], which picks the rate by the quantity's unit.
  const MaterialCost({
    required this.quantity,
    required this.rate,
    this.isTyped = false,
  });

  /// [value] priced at the rate of its unit among [rates], or `null` when
  /// no rate is quoted per that unit, or the rate cannot price anything.
  /// A bare number is priced per sheet only when [isSheetCount] says it is
  /// a drywall count (the number on the display under "Number of sheets").
  /// An area or a volume is priced in the unit it was first shown in, so a
  /// unit tap never changes its cost (row 624: "Cost keeps the amount as it
  /// was first shown"): an area in [Area.firstMadeIn], a volume in
  /// [Volume.firstMadeIn] as an answer shows it under [system], so 450ft³
  /// that lands as 16.67yd³ is priced in yd³ and 2ft³ that a tap writes as
  /// 0.07yd³ in ft³; a typed volume shows in the unit it was typed in.
  /// [isTyped] says [value] is shown as it was typed.
  static MaterialCost? of(
    Quantity value,
    List<CostRate> rates, {
    bool isSheetCount = false,
    bool isTyped = false,
    MeasurementSystem system = MeasurementSystem.imperial,
  }) {
    final priced = switch (value) {
      Area(:final firstMadeIn) => value.spelledIn(firstMadeIn),
      Volume(:final firstMadeIn) when isTyped => value.spelledIn(firstMadeIn),
      Volume(:final firstMadeIn) =>
        value.spelledIn(firstMadeIn).shownAsAnswerUnder(system),
      _ => value,
    };
    final unit = switch (priced) {
      Scalar() => isSheetCount ? RateUnit.sheet : null,
      _ => RateUnit.of(priced),
    };
    if (unit == null) return null;
    for (final rate in rates) {
      if (rate.unit == unit) {
        return rate.isUsable
            ? MaterialCost(quantity: priced, rate: rate, isTyped: isTyped)
            : null;
      }
    }
    return null;
  }

  /// The quantity as the display shows it in the rate's unit: a typed value
  /// as typed, and a result rounded as a result is, half up to two
  /// decimals — an area on its decimal text, as the formatter writes it —
  /// and read back. An amount that rounds to 0.00 is shown in words, not as
  /// a number, so it is priced as stored — except a count, which shows 0.00
  /// and costs $0.00.
  double get shownAmount {
    final stored = _amountInRateUnit;
    if (isTyped) return stored;
    final shown = quantity is Area
        ? QuantityFormatter.roundedAsWritten(stored)
        : _roundedAsAResult(stored);
    return shown == 0 && quantity is! Scalar ? stored : shown;
  }

  /// The cost in cents, rounded at display: the shown quantity times the
  /// rate, plus the waste, per [RateUnit.quantityPer]. The cents are kept
  /// to a ten-thousandth, so that a half-way cent the binary product
  /// writes a hair under (2.81 sheets at \$14.50 is 4,074.4999… cents)
  /// still rounds half up from the exact value (Section 6, "Nothing is
  /// rounded until it is displayed"; decision tree row 545), as the
  /// prototype's `money` does.
  Money get cost => Money(
    (shownAmount *
                rate.dollars *
                (1 + rate.wastePercent / QuantityFormatter.percent) /
                rate.unit.quantityPer *
                _centsPerDollar *
                _partsPerCent)
            .roundToDouble() /
        _partsPerCent,
  );

  /// The same quantity at another rate or waste, as the pills recompute
  /// it, or `null` for a rate that can price nothing
  /// ([CostRate.isUsable]) or one quoted per another unit, which are
  /// refused so that the caller keeps the last good one.
  MaterialCost? recount(CostRate rate) {
    if (!rate.isUsable || rate.unit != this.rate.unit) return null;
    return MaterialCost(quantity: quantity, rate: rate, isTyped: isTyped);
  }

  double get _amountInRateUnit {
    // Measured in the rate's unit, not the one the value is shown in: an
    // area shown in cm² or mm² is priced at the m² rate, so it is counted
    // in m² (decision tree row 677), 10,000cm² as 1m².
    return switch ((quantity, rate.unit.unit)) {
      (Scalar(:final value), _) => value,
      (Volume(unit: Unit.boardFoot) && final volume, _) => volume.boardFeet,
      (Volume(:final cubicFeet), final unit?) =>
        cubicFeet * _feetPer(unit) * _feetPer(unit) * _feetPer(unit),
      (Area(:final squareTicks), final unit?) =>
        squareTicks / unit.ticksPerUnit / unit.ticksPerUnit,
      _ => 0,
    };
  }

  static double _feetPer(Unit unit) => Length.ticksPerFoot / unit.ticksPerUnit;

  static double _roundedAsAResult(double amount) {
    const scale = 100;
    assert(QuantityFormatter.resultDecimals == 2, 'the scale is 10^decimals');
    return (amount * scale + 0.5).floorToDouble() / scale;
  }

  static const int _centsPerDollar = 100;

  static const int _partsPerCent = 10000;

  @override
  List<Object?> get props => [quantity, rate, isTyped];
}
