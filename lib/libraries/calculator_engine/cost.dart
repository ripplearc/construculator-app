import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';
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
