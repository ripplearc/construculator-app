import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/models/chip.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/rational.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';
import 'package:equatable/equatable.dart';

/// What one step of a chain gave.
sealed class ArithmeticOutcome extends Equatable {
  const ArithmeticOutcome();
}

/// The step computed.
final class ArithmeticValue extends ArithmeticOutcome {
  /// The running total after the step.
  final Quantity value;

  const ArithmeticValue(this.value);

  @override
  List<Object?> get props => [value];
}

/// The step could not be computed and the tape gets an error chip.
final class ArithmeticFailed extends ArithmeticOutcome {
  /// Why.
  final CalculationError error;

  const ArithmeticFailed(this.error);

  @override
  List<Object?> get props => [error];
}

/// The dimension table of UX Design Doc Section 7: what the running total
/// becomes when an operator joins two quantities. The port of the
/// prototype's `opCompute`, with the ÷ rows Appendix D corrects (area ÷
/// length is a length, volume ÷ area a length, volume ÷ length an area).
///
/// A length stays exact through a sum, a difference and a scaling by a
/// typed number (UX Design Doc Section 6, "Precision and storage"): 0.1 ft
/// added a thousand times is exactly 100 ft, and 1 mm × 1000 is exactly
/// 1 m. The scaling number is read back from the shortest decimal spelling
/// of its double, which is the decimal that was typed; a number with no
/// finite spelling scales the ticks, the prototype's way. Two lengths
/// multiply as doubles, the way the design note on CA-1190 said: an area
/// is a double, and the exact product of two fractions would outgrow a
/// 64-bit `int` at sides of 2³² in where the double does not. A length made
/// from an area or a volume is kept to whole ticks, the prototype's
/// rounding point, with JavaScript's `Math.round`, so a half tick rounds
/// toward +∞. A length answer beyond [maxTicks] in either
/// direction, an exact fraction that outgrows what a [Rational] holds, or
/// any answer that overflowed to infinity, is refused as
/// [CalculationError.outOfRange] rather than clamped to a wrong number.
///
/// Which unit an answer wears follows the operands. An area, a volume or a
/// weight scaled by a bare number, or summed in one system, keeps the first
/// operand's unit (500bf ÷ 4 reads 125bf; 500bf + 1yd³ = 824bf; 1yd² + 2ft²
/// = 3yd²).
/// A length answer, scaled, summed or made from other quantities, is
/// written as the trade compound, or in the smallest metric unit typed when
/// every length that went in was metric, whatever their order (3yd + 2ft =
/// 11ft 0in; 1m + 1mm = 1,001mm, where metres would hide the millimetre),
/// or in yards when every length that went in was in yards (3yd + 2yd =
/// 5yd, 3yd × 2 = 6yd; product manager decision of 6 November 2026, the
/// yard counterpart of the metric vote); an area or a volume made from
/// lengths answers in feet, or in yards or that metric unit by the same
/// votes (3yd × 2yd = 6yd², 3yd × 2yd × 1yd = 6yd³, 2cm × 3cm = 6cm²;
/// 3yd × 2ft = 18ft²); a typed area in in² times a typed length in inches
/// answers in in³, the unit of the tape, in either order (50in² × 9in =
/// 450in³, 50in² × 9-1/2in = 475in³; decision tree row 589), while a worked-out in² area, a sum or a
/// carried Calc, answers in ft³ as every other area × length does
/// (50in² + 10in² = × 9in reads 0.31ft³), and an area typed in inches
/// scaled by a bare number answers in feet (2in² × 3 = 0.04ft²; row 336).
/// A sum or difference of
/// lengths or of areas that mixes imperial and metric follows the System of
/// units setting, in either order (Section 6; owner decision of 3 October
/// 2026): 12ft + 1m reads 15ft 3-3/8in under Imperial and 4.66m under
/// Metric, and 12ft² + 1m² reads 22.76ft² or 2.11m² the same way. A product
/// or a quotient that mixes them follows the setting too, in either order
/// (Section 6; owner decision of 18 November 2026): 0.55m³ ÷ 22ft reads
/// 0.88ft² under Imperial and 0.08m² under Metric, and 2m × 3ft reads
/// 19.69ft² or 1.83m² whichever side the metre is on. A weight sum or
/// difference that mixes imperial and metric follows the setting the same
/// way, in either order (review of PR #1198): 1kg + 1lbs reads 3.2lbs
/// under Imperial and 1.45kg under Metric, while 1lbs + 1ton keeps lbs. A
/// volume sum keeps its first operand's unit (500bf + 1yd³ = 824bf, 1yd³ +
/// 1m³ = 2.31yd³), since Section 6 decides sums of lengths and areas only.
/// Acres and board
/// feet carry no length system and do not vote, so 1 acre × 1m answers in
/// m³.
/// A bare number scales an area in either order, where the prototype
/// refused 3 × 12ft².
///
/// A pair the table has no row for is a dimension error whatever the
/// numbers: 12lbs ÷ 0ft is refused for its dimensions, and ÷ 0 is its own
/// error only for a pair the table can divide.
class ChainArithmetic extends Equatable {
  /// The largest tick count a length answer may reach: 2⁵³, the last whole
  /// number a double still holds exactly, so every kept length was rounded
  /// from an exact value.
  static const int maxTicks = Length.maxTicks;

  /// The System of units setting, which decides the unit of a length or
  /// area sum, a product or a quotient whose operands mix imperial and
  /// metric.
  final MeasurementSystem system;

  const ChainArithmetic({this.system = MeasurementSystem.imperial});

  /// [left] `operator` [right], or why it cannot be computed.
  ///
  /// [bothInInches] says both values were read straight from chips the user
  /// typed in inches alone, neither worked out nor carried; only then does an
  /// in² area times a length answer in in³ (decision tree row 589), 9-1/2in
  /// as well as 9in.
  ArithmeticOutcome combine(
    Quantity left,
    Operator operator,
    Quantity right, {
    bool bothInInches = false,
  }) {
    final Quantity? value;
    try {
      value = switch (operator) {
        Operator.multiply => _multiply(left, right, bothInInches: bothInInches),
        Operator.divide => _divide(left, right),
        Operator.add || Operator.subtract => _addOrSubtract(
          left,
          right,
          sign: operator == Operator.add ? 1 : -1,
        ),
      };
    } on _TicksOutOfRange {
      return const ArithmeticFailed(CalculationError.outOfRange);
    } on RationalOverflow {
      return const ArithmeticFailed(CalculationError.outOfRange);
    }
    if (value case final value?) {
      if (!_magnitude(value).isFinite) {
        return const ArithmeticFailed(CalculationError.outOfRange);
      }
      return ArithmeticValue(value);
    }
    if (operator == Operator.divide &&
        _magnitude(right) == 0 &&
        _canDivide(left, right)) {
      return const ArithmeticFailed(CalculationError.divisionByZero);
    }
    return const ArithmeticFailed(CalculationError.dimensionError);
  }

  Quantity? _multiply(
    Quantity left,
    Quantity right, {
    required bool bothInInches,
  }) => switch ((left, right)) {
    (final Length a, final Length b) => Area(
      a.inches.toDouble() * b.inches.toDouble() * Area.squareTicksPerSquareInch,
      unit: _systemUnit([a.unit, b.unit]),
    ),
    (final Area area, final Length length) => _volumeOf(
      area,
      length,
      bothInInches: bothInInches,
    ),
    (final Length length, final Area area) => _volumeOf(
      area,
      length,
      bothInInches: bothInInches,
    ),
    (final Scalar factor, _) => _scaled(
      right,
      (value) => value * factor.value,
      (length) => _scaledLength(length, factor.value),
    ),
    (_, final Scalar factor) => _scaled(
      left,
      (value) => value * factor.value,
      (length) => _scaledLength(length, factor.value),
    ),
    _ => null,
  };

  Quantity? _divide(Quantity left, Quantity right) {
    if (_magnitude(right) == 0) return null;
    return switch ((left, right)) {
      (_, final Scalar divisor) => _scaled(
        left,
        (value) => value / divisor.value,
        (length) => _dividedLength(length, divisor.value),
      ),
      (final Area area, final Length length) => _keptLength(
        area.squareTicks / _magnitude(length),
        _lengthUnit([area.unit, length.unit]),
      ),
      (final Volume volume, final Area area) => _keptLength(
        _cubicTicks(volume) / area.squareTicks,
        _lengthUnit([volume.unit, area.unit]),
      ),
      (final Volume volume, final Length length) => Area(
        _cubicTicks(volume) / _magnitude(length),
        unit: _systemUnit([volume.unit, length.unit]),
      ),
      _ when left.dimension == right.dimension => Scalar(
        _magnitude(left) / _magnitude(right),
      ),
      _ => null,
    };
  }

  Quantity? _addOrSubtract(Quantity left, Quantity right, {required int sign}) {
    if (left.dimension != right.dimension) {
      return switch ((left, right)) {
        (final Angle angle, final Scalar degrees) => Angle(
          angle.degrees + sign * degrees.value,
        ),
        (final Scalar degrees, final Angle angle) => Angle(
          degrees.value + sign * angle.degrees,
        ),
        _ => null,
      };
    }
    final magnitude = _magnitude(left) + sign * _magnitude(right);
    return switch (left) {
      Length() => _exactLength(
        sign > 0
            ? left.inches + (right as Length).inches
            : left.inches - (right as Length).inches,
        _lengthUnit([left.unit, right.unit]),
      ),
      Area() => Area(
        magnitude,
        unit: _areaSumUnit(left.unit, (right as Area).unit),
      ),
      Volume() => Volume(magnitude, unit: left.unit),
      Weight() => Weight(
        magnitude,
        unit: _weightSumUnit(left.unit, (right as Weight).unit),
      ),
      Angle() => Angle(magnitude, spelling: _sumSpelling(left, right as Angle)),
      Scalar() => Scalar(magnitude),
      Money() => Money(magnitude),
    };
  }

  static AngleSpelling _sumSpelling(Angle left, Angle right) =>
      left.spelling == AngleSpelling.degreesMinutesSeconds &&
          right.spelling == AngleSpelling.degreesMinutesSeconds
      ? AngleSpelling.degreesMinutesSeconds
      : AngleSpelling.degrees;

  bool _canDivide(Quantity left, Quantity right) => switch ((left, right)) {
    (_, Scalar()) ||
    (Area(), Length()) ||
    (Volume(), Area()) ||
    (Volume(), Length()) => true,
    _ => left.dimension == right.dimension,
  };

  Quantity _scaled(
    Quantity quantity,
    double Function(double) scale,
    Length Function(Length) scaleLength,
  ) => switch (quantity) {
    final Length length => scaleLength(length),
    Area() => Area(
      scale(quantity.squareTicks),
      unit: _scaledAreaUnit(quantity.unit),
    ),
    Volume() => Volume(scale(quantity.cubicFeet), unit: quantity.unit),
    Weight() => Weight(scale(quantity.hundredthsOfPound), unit: quantity.unit),
    Angle() => Angle(scale(quantity.degrees)),
    Scalar() => Scalar(scale(quantity.value)),
    Money() => Money(scale(quantity.cents)),
  };

  Length _scaledLength(Length length, double factor) {
    final exact = Rational.tryParse(factor.toString());
    if (exact == null) {
      return _roundedLength(length.ticks * factor, length.unit);
    }
    return _exactLength(length.inches * exact, _lengthUnit([length.unit]));
  }

  Length _dividedLength(Length length, double divisor) {
    final exact = Rational.tryParse(divisor.toString());
    if (exact == null) {
      return _roundedLength(length.ticks / divisor, length.unit);
    }
    return _exactLength(length.inches / exact, _lengthUnit([length.unit]));
  }

  Length _roundedLength(double ticks, Unit unit) =>
      Length(_wholeTicks(ticks), unit: _lengthUnit([unit]));

  Length _keptLength(double ticks, Unit unit) {
    _wholeTicks(ticks);
    return Length.computed(ticks, unit: unit);
  }

  Length _exactLength(Rational inches, Unit unit) {
    final ticks = (inches * const Rational(Length.ticksPerInch)).toDouble();
    if (!ticks.isFinite || ticks.abs() > maxTicks) {
      throw const _TicksOutOfRange();
    }
    return Length.exact(inches, unit: unit);
  }

  Volume _volumeOf(Area area, Length length, {required bool bothInInches}) =>
      Volume(
        area.squareFeet *
            length.inches.toDouble() /
            Unit.foot.inchesPer.toDouble(),
        unit: _volumeUnit(area.unit, length.unit, bothInInches: bothInInches),
      );

  Unit _volumeUnit(Unit area, Unit length, {required bool bothInInches}) =>
      bothInInches ? Unit.inch : _systemUnit([area, length]);

  Unit _scaledAreaUnit(Unit unit) => unit == Unit.inch ? Unit.foot : unit;

  double _magnitude(Quantity quantity) => switch (quantity) {
    Length() => quantity.inches.toDouble() * Length.ticksPerInch,
    Area() => quantity.squareTicks,
    Volume() => quantity.cubicFeet,
    Weight() => quantity.hundredthsOfPound,
    Angle() => quantity.degrees,
    Scalar() => quantity.value,
    Money() => quantity.cents,
  };

  double _cubicTicks(Volume volume) =>
      volume.cubicFeet *
      Length.ticksPerFoot *
      Length.ticksPerFoot *
      Length.ticksPerFoot;

  Unit _lengthUnit(List<Unit> units) =>
      _yardUnitOf(units) ?? _votedUnit(units, Unit.footInch);

  Unit _systemUnit(List<Unit> units) =>
      _yardUnitOf(units) ?? _votedUnit(units, Unit.foot);

  Unit _votedUnit(List<Unit> units, Unit imperial) {
    final lengths = units.where((unit) => unit.compoundRank > 0);
    if (lengths.isEmpty || !lengths.any((unit) => unit.isMetric)) {
      return imperial;
    }
    if (!lengths.every((unit) => unit.isMetric)) {
      return _settingUnit(imperial);
    }
    return lengths.reduce(_smallerUnit);
  }

  Unit? _yardUnitOf(List<Unit> units) {
    final lengths = units.where((unit) => unit.compoundRank > 0);
    if (lengths.isEmpty || !lengths.every((unit) => unit == Unit.yard)) {
      return null;
    }
    return Unit.yard;
  }

  Unit _areaSumUnit(Unit first, Unit second) =>
      _mixesSystems(first, second) ? _settingUnit(Unit.foot) : first;

  Unit _weightSumUnit(Unit first, Unit second) =>
      first.isMetric != second.isMetric
      ? (system == MeasurementSystem.metric ? Unit.kilogram : Unit.pound)
      : first;

  bool _mixesSystems(Unit first, Unit second) =>
      first.compoundRank > 0 &&
      second.compoundRank > 0 &&
      first.isMetric != second.isMetric;

  Unit _settingUnit(Unit imperial) =>
      system == MeasurementSystem.metric ? Unit.metre : imperial;

  Unit _smallerUnit(Unit a, Unit b) => b.ticksPerUnit < a.ticksPerUnit ? b : a;

  int _wholeTicks(double ticks) {
    final rounded = (ticks + 0.5).floorToDouble();
    if (!rounded.isFinite || rounded.abs() > maxTicks) {
      throw const _TicksOutOfRange();
    }
    return rounded.toInt();
  }

  @override
  List<Object?> get props => [system];
}

class _TicksOutOfRange implements Exception {
  const _TicksOutOfRange();
}
