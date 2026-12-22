import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';

/// Chooses the other spellings a value is offered in, per dimension (UX
/// Design Doc Section 6, "Conversions offered"; Appendix A).
///
/// A conversion never changes a value, only its unit, so every offer is the
/// same quantity re-spelled through `spelledIn`. Which spellings are offered
/// depends on the one the value already wears: from feet the trade wants
/// inches, yards and metres; from inches the ft-in compound and millimetres.
/// An angle answer offers its other spelling, degrees ⇄ D:M:S (the
/// prototype's `angleConversions` chip; scenario S108), and a scalar
/// nothing: a pitch result is a ratio with its own three-way cycle on the
/// Pitch key, not a conversion.
class UnitConverter {
  /// The smallest area, in acres, for which an acre reading is offered: a
  /// wall of 180ft² would read 0.0041acre, which is noise, not information.
  ///
  /// The area is compared as the number it is worth, so an area a chain
  /// worked out is offered what the same area typed is: 1ft × 217.8ft adds up
  /// to 217.79999999999998ft² as a double and is 0.005 acre all the same,
  /// while 217.79ft² is under it (decision tree row 660).
  static const double smallestAcreOffer = 0.005;

  static const double _acreRoundingError = 1e-12;

  const UnitConverter();

  /// The value re-spelled in each unit the strip should offer, in the order
  /// the strip lists them. Empty when nothing is offered.
  ///
  /// The typed unit is always left out. A length offers at most three
  /// readings; from inches the compound leads because 264in is easier to
  /// picture as 22ft 0in. A length in centimetres or millimetres offers
  /// nothing (Appendix A). Both length rules stop at lengths: an area or a
  /// volume is offered the same square or cubic units whatever unit it was
  /// raised in, as the prototype's `areaConversions` does, so 100cm² still
  /// reads as 0.11ft² on the strip.
  ///
  /// Under the Imperial [system] an area in m², cm² or mm² offers ft², yd²
  /// and m², with no in² (CA-1073, product decision of 6 December 2026,
  /// item 3: "Row U lists ft², yd², m², with m² checked and no in²"), and
  /// acres once the lot is acre-sized, as every area does; under Metric it
  /// keeps the list above.
  List<Quantity> offersFor(
    Quantity value, {
    required MeasurementSystem system,
  }) => switch (value) {
    Length() =>
      (_lengthOffersByTypedUnit[value.unit] ?? const [])
          .map(value.spelledIn)
          .toList(growable: false),
    Area(unit: Unit.metre || Unit.centimetre || Unit.millimetre)
        when system == MeasurementSystem.imperial =>
      [
        for (final unit in const [Unit.foot, Unit.yard, Unit.metre])
          if (unit != value.unit) value.spelledIn(unit),
        if (_isAcreSized(value)) value.spelledIn(Unit.acre),
      ],
    Area() => [
      for (final unit in const [Unit.foot, Unit.yard, Unit.inch, Unit.metre])
        if (unit != value.unit) value.spelledIn(unit),
      if (_isAcreSized(value) && value.unit != Unit.acre)
        value.spelledIn(Unit.acre),
    ],
    Volume() => [
      for (final unit in const [
        Unit.foot,
        Unit.yard,
        Unit.metre,
        Unit.boardFoot,
      ])
        if (unit != value.unit) value.spelledIn(unit),
    ],
    Weight() =>
      (_weightOffersByTypedUnit[value.unit] ?? const [])
          .map(value.spelledIn)
          .toList(growable: false),
    Angle() => switch (value.spelling) {
      AngleSpelling.degrees => [
        value.spelledAs(AngleSpelling.degreesMinutesSeconds),
      ],
      AngleSpelling.degreesMinutesSeconds => [
        value.spelledAs(AngleSpelling.degrees),
      ],
      AngleSpelling.risePerFoot || AngleSpelling.grade => const [],
    },
    Scalar() || Money() => const [],
  };

  static bool _isAcreSized(Area area) =>
      area.squareFeet / Area.squareFeetPerAcre >=
      smallestAcreOffer - _acreRoundingError;

  static const Map<Unit, List<Unit>> _lengthOffersByTypedUnit = {
    Unit.foot: [Unit.inch, Unit.yard, Unit.metre],
    Unit.footInch: [Unit.inch, Unit.metre],
    Unit.inch: [Unit.footInch, Unit.millimetre],
    Unit.yard: [Unit.footInch, Unit.metre],
    Unit.metre: [Unit.footInch, Unit.inch],
  };

  static const Map<Unit, List<Unit>> _weightOffersByTypedUnit = {
    Unit.pound: [Unit.kilogram, Unit.ton],
    Unit.kilogram: [Unit.pound, Unit.metricTon],
    Unit.ton: [Unit.pound, Unit.kilogram, Unit.metricTon],
    Unit.metricTon: [Unit.ton, Unit.kilogram, Unit.pound],
  };
}
