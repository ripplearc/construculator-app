import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/rational.dart';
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

/// The quantity a cost on the tape was priced from, kept with the cost so
/// that a new rate or waste prices the same number again: 98.43ft² stays
/// 98.43ft² when a new System of units writes the result before the cost as
/// 9.14m².
final class PricedQuantity extends Equatable {
  /// The quantity as the cost read it, in the unit it was priced in.
  final Quantity quantity;

  /// Whether [quantity] is a value the user typed ([MaterialCost.isTyped]).
  final bool isTyped;

  /// [quantity] as a cost priced it, typed when [isTyped].
  const PricedQuantity(this.quantity, {this.isTyped = false});

  @override
  List<Object?> get props => [quantity, isTyped];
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
/// stored count"): a result at two decimals in the unit it was first shown
/// in, and a typed value as it was typed, so 0.0741yd³ typed costs 0.0741 ×
/// the yd³ rate. A value in cm² or mm³ is rounded there and then counted in
/// m² or m³, so 50cm² at \$132.00/m² costs 0.005 × \$132.00 = \$0.66. An
/// area or a volume is priced as it was first shown, before any unit tap, at
/// the rate of that unit (rule 4.15: "A unit tap never changes the cost"):
/// 2ft³ keeps its cost once the Yards key writes it as 0.07yd³ (row 624,
/// Case 4), and 450ft³ that lands as 16.67yd³ is priced in yd³. A count that
/// shows 0.00 costs \$0.00 (row 467: "0.00 is a number, not words").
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
  /// through [of], which picks the rate by the quantity's unit; a rate of
  /// another kind (a volume at a ft² rate) gives a wrong cost and no error.
  const MaterialCost({
    required this.quantity,
    required this.rate,
    this.isTyped = false,
  });

  /// The quantity this cost was priced from, which the tape keeps with an
  /// accepted cost ([PricedQuantity]).
  PricedQuantity get pricedFrom => PricedQuantity(quantity, isTyped: isTyped);

  /// [value] priced at the rate of its unit among [rates], or `null` when
  /// no rate is quoted per that unit, or the rate cannot price anything.
  /// A bare number is priced per sheet only when [isSheetCount] says it is
  /// a drywall count (the number on the display under "Number of sheets").
  /// An area or a volume is priced in the unit it was first shown in, so
  /// neither a unit tap nor a new System of units changes its cost (row 624:
  /// "Cost keeps the amount as it was first shown"): an area in
  /// [Area.firstMadeIn], a volume in [Volume.firstShownIn], so 450ft³ that
  /// lands as 16.67yd³ is priced in yd³, ( 50ft³ ) = that lands as 50ft³ in
  /// ft³, and 2ft³ that a tap writes as 0.07yd³ in ft³. [isTyped] says
  /// [value] is shown as it was typed.
  static MaterialCost? of(
    Quantity value,
    List<CostRate> rates, {
    bool isSheetCount = false,
    bool isTyped = false,
  }) {
    final priced = _asFirstShown(value);
    final unit = unitFor(value, isSheetCount: isSheetCount);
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

  /// The unit [of] prices [value] per, whether or not a rate is saved for it,
  /// so a caller knows which value on the display a rate could price; `null`
  /// for a value with no cost. A bare number is priced per sheet only when
  /// [isSheetCount] says it is a drywall count.
  static RateUnit? unitFor(Quantity value, {bool isSheetCount = false}) =>
      switch (value) {
        Scalar() => isSheetCount ? RateUnit.sheet : null,
        _ => RateUnit.of(_asFirstShown(value)),
      };

  static Quantity _asFirstShown(Quantity value) => switch (value) {
    Area(:final firstMadeIn) => value.spelledIn(firstMadeIn),
    Volume(:final firstShownIn) => value.spelledIn(firstShownIn),
    _ => value,
  };

  /// [value] priced at [rate] by the number on screen, or `null` when [rate]
  /// prices another kind of quantity (lumber is priced per thousand board
  /// feet only, and nothing else is) or can price nothing. An accepted cost
  /// is made again this way after an edit (rule 4.7), so it keeps the rate
  /// its pills state when the edit writes the value in another unit: 36ft³
  /// that lands as 1.33yd³ costs 1.33 × 27 × \$6.50, and 0.2548acre at a
  /// rate per ft² costs 0.2548 × 43,560 × the rate. A bare number is priced
  /// per sheet only when [isSheetCount] says so, and [isTyped] says [value]
  /// is shown as it was typed.
  static MaterialCost? at(
    CostRate rate,
    Quantity value, {
    bool isSheetCount = false,
    bool isTyped = false,
  }) {
    final isPricedByRate = switch (value) {
      Area() => rate.unit.power == 2,
      Volume(isMadeInBoardFeet: true) => rate.unit.power == 1,
      Volume() => rate.unit.power == 3,
      Scalar() => isSheetCount && rate.unit.power == 0,
      _ => false,
    };
    if (!isPricedByRate || !rate.isUsable) return null;
    return MaterialCost(quantity: value, rate: rate, isTyped: isTyped);
  }

  /// The quantity as the display shows it, counted in the rate's unit: 50cm²
  /// at a rate per m² is 0.005. The number is a typed value as typed, and a
  /// result as the formatter writes it in the unit it was first shown in
  /// ([QuantityFormatter.roundedAsWritten] for an area,
  /// [QuantityFormatter.acresAsWritten] for one in acres,
  /// [QuantityFormatter.volumeOrCountAsWritten] for the rest). An amount that
  /// rounds to 0.00 is shown in words, not as a number, so it is priced as
  /// stored — except a count, which shows 0.00 and costs \$0.00.
  double get shownAmount {
    final conversion = _rateUnitsPerUnitOnScreen;
    return _amountOnScreen * conversion.numerator / conversion.denominator;
  }

  /// The cost in cents: the shown quantity times the rate, plus the waste,
  /// per [RateUnit.quantityPer], worked out in exact decimals, each number
  /// read at fifteen significant digits, and not rounded here: the cents are
  /// the nearest double to the exact product. The screen rounds it to the
  /// cent, the one time it is rounded (rule 4.15; decision tree rows 545 and
  /// 722): 2.81 sheets at \$14.50 is 4,074.5 cents and reads \$40.75, and
  /// 60,905.49996 cents read \$609.05.
  Money get cost {
    final conversion = _rateUnitsPerUnitOnScreen;
    var numerator = BigInt.from(conversion.numerator);
    var denominator =
        BigInt.from(conversion.denominator) *
        BigInt.from(rate.unit.quantityPer);
    for (final factor in [
      _amountOnScreen,
      rate.dollars,
      QuantityFormatter.percent + rate.wastePercent,
    ]) {
      final (:digits, :scale) = _decimalOf(factor);
      numerator *= digits;
      denominator *= scale;
    }
    final divisor = numerator.gcd(denominator);
    return Money((numerator ~/ divisor) / (denominator ~/ divisor));
  }

  /// The same quantity at another rate or waste, as the pills recompute
  /// it, or `null` for a rate that can price nothing
  /// ([CostRate.isUsable]) or one quoted per another unit, which are
  /// refused so that the caller keeps the last good one.
  MaterialCost? recount(CostRate rate) {
    if (!rate.isUsable || rate.unit != this.rate.unit) return null;
    return MaterialCost(quantity: quantity, rate: rate, isTyped: isTyped);
  }

  double get _amountOnScreen {
    final stored = switch (quantity) {
      Scalar(:final value) => value,
      final Volume volume when volume.unit == Unit.boardFoot =>
        volume.boardFeet,
      Volume(:final cubicFeet, :final unit) =>
        cubicFeet * _feetPer(unit) * _feetPer(unit) * _feetPer(unit),
      final Area area when area.unit == Unit.acre =>
        area.squareFeet / Area.squareFeetPerAcre,
      Area(:final squareTicks, :final unit) =>
        squareTicks / unit.ticksPerUnit / unit.ticksPerUnit,
      _ => 0.0,
    };
    if (isTyped) return stored;
    final shown = switch (quantity) {
      Area(unit: Unit.acre) => QuantityFormatter.acresAsWritten(stored),
      Area() => QuantityFormatter.roundedAsWritten(stored),
      _ => QuantityFormatter.volumeOrCountAsWritten(stored),
    };
    return shown == 0 && quantity is! Scalar ? stored : shown;
  }

  Rational get _rateUnitsPerUnitOnScreen {
    final (onScreen, power) = switch (quantity) {
      Area(:final unit) => (unit, 2),
      Volume(:final unit) => (unit, 3),
      _ => (null, 0),
    };
    final priced = rate.unit.unit;
    if (onScreen == null || priced == null) return const Rational(1);
    return _inchesIn(onScreen, power) / _inchesIn(priced, power);
  }

  static Rational _inchesIn(Unit unit, int power) => switch (unit) {
    Unit.acre => const Rational(
      Area.squareFeetPerAcre * Area.squareInchesPerSquareFoot,
    ),
    Unit.boardFoot =>
      _inchesIn(Unit.foot, power) /
          const Rational(Volume.boardFeetPerCubicFoot),
    _ => Iterable.generate(
      power,
      (_) => unit.inchesPer,
    ).reduce((inches, side) => inches * side),
  };

  static ({BigInt digits, BigInt scale}) _decimalOf(double number) {
    final [mantissa, exponent] = number
        .toStringAsExponential(_significantDigits - 1)
        .split('e');
    final digits = BigInt.parse(mantissa.replaceFirst('.', ''));
    final power = int.parse(exponent) - (_significantDigits - 1);
    final scale = BigInt.from(10).pow(power.abs());
    return power < 0
        ? (digits: digits, scale: scale)
        : (digits: digits * scale, scale: BigInt.one);
  }

  static double _feetPer(Unit unit) => Length.ticksPerFoot / unit.ticksPerUnit;

  static const int _significantDigits = 15;

  @override
  List<Object?> get props => [quantity, rate, isTyped];
}
