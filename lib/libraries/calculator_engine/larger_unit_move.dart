import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';

/// The next larger unit of a quantity's kind, which an answer above
/// [Quantity.largestShown] moves up to so that it still reads as a number
/// (UX Design Doc Section 5.3, "Too large"; decision tree rows 130, 379, 380
/// and 424): 19999999ft + 1ft is 6,666,666.67yd, never "Too large".
///
/// The steps are in → ft → yd, cm and mm → m, lbs → ton, kg → m tons, and for
/// areas and volumes the squares and cubes of the same units, with ft² and
/// yd² moving to acre. A unit of one measuring system never moves to the
/// other, so metres, m² and m³ are the largest of theirs, as yards, acres,
/// yd³ and tons are. Board feet, an angle and a plain number have no larger
/// unit, and neither has money, which takes its short form instead ($24.6M,
/// row 473).
///
/// Only an answer moves (`QuantityFormatter.asOffered`). A typed number, and
/// a unit key that would carry a value past the limit, are refused instead
/// (Section 5.1; decision tree rows 70 and 74).
extension LargerUnitMove on Quantity {
  /// This quantity re-spelled one step up, so that later math keeps its
  /// exact value (rule 4.15); `null` in the largest unit of its kind.
  Quantity? get inTheNextLargerUnit => switch (this) {
    final Length length => switch (_largerLengthUnits[length.unit]) {
      final larger? => length.spelledIn(larger),
      null => null,
    },
    final Area area => switch (_largerAreaUnits[area.unit]) {
      final larger? => area.spelledIn(larger),
      null => null,
    },
    final Volume volume => switch (_largerVolumeUnits[volume.unit]) {
      final larger? => volume.spelledIn(larger),
      null => null,
    },
    final Weight weight => switch (_largerWeightUnits[weight.unit]) {
      final larger? => weight.spelledIn(larger),
      null => null,
    },
    Angle() || Scalar() || Money() => null,
  };

  static const Map<Unit, Unit> _largerLengthUnits = {
    Unit.inch: Unit.footInch,
    Unit.foot: Unit.yard,
    Unit.footInch: Unit.yard,
    Unit.millimetre: Unit.metre,
    Unit.centimetre: Unit.metre,
  };

  static const Map<Unit, Unit> _largerAreaUnits = {
    Unit.inch: Unit.foot,
    Unit.foot: Unit.acre,
    Unit.yard: Unit.acre,
    Unit.millimetre: Unit.metre,
    Unit.centimetre: Unit.metre,
  };

  static const Map<Unit, Unit> _largerVolumeUnits = {
    Unit.inch: Unit.foot,
    Unit.foot: Unit.yard,
    Unit.millimetre: Unit.metre,
    Unit.centimetre: Unit.metre,
  };

  static const Map<Unit, Unit> _largerWeightUnits = {
    Unit.pound: Unit.ton,
    Unit.kilogram: Unit.metricTon,
  };
}
