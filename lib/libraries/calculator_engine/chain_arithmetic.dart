import 'dart:math' as math;

import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/models/chip.dart';
import 'package:construculator/libraries/calculator_engine/models/dimension.dart';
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
/// 1 m. The scaling number is the exact decimal the bare number carries
/// ([Scalar.exact]), or, for a number that came through double math such
/// as a trig ratio, is read to the fifteen significant digits a double
/// holds faithfully, the digits past them being its float noise: SIN 30
/// is the double 0.49999999999999994, read as 0.5, so 30 SIN × 10m is
/// exactly 5m. When that product outgrows a [Rational], or the number has
/// no plain fifteen-digit spelling, the length is scaled from its precise
/// ticks and kept to 1/512 of a tick (Section 6, "Precision and
/// storage"), never from its whole ticks, so 89 TAN × 1000mm reads
/// 57,290mm. Two lengths multiply as doubles, the way the design note on
/// CA-1190 said: an area is a double, and the exact product of two
/// fractions would outgrow a 64-bit `int` at sides of 2³² in where the
/// double does not. A length or an area made from an area or a volume
/// divides their exact values when both have one (3m × 4m ÷ 4m is exactly
/// 3m), and is otherwise taken in double math, a length kept to 1/512 of a
/// tick. A length whose exact fraction outgrows what a [Rational] holds
/// (65085/555951ft + 81712/3171mm ÷ 48011) is kept in double math to
/// 1/512 of a tick instead, as a rule's answer is; the tick limit is read
/// off the double of the exact inches, so that the check itself never
/// outgrows the store and 19999999ft + 1/9999973in stays exact, with its
/// small part kept for the step that takes the big one away again. While
/// its exact fraction fits, a length is kept exactly however small it is:
/// 1in ÷ 40000 reads Under 1/16in, and 1in ÷ 100000 × 100000 is 1in again.
/// Only a length that left the exact path can be too small to keep: a real
/// one below 1/512 of a tick, that is 1/32768 of an inch, is refused as
/// [CalculationError.tooSmall] (Section 5, "Too small"; 1in ÷ 9999999
/// three times; 1in × 1e-7): on no path is a zero written that says two
/// lengths match when they do not (Section 6). A length answer beyond
/// [maxTicks] in either direction, or any answer that overflowed to
/// infinity, is refused as [CalculationError.outOfRange] rather than
/// clamped to a wrong number.
///
/// Which unit an answer wears follows the operands. An area, a volume or a
/// weight scaled by a bare number, or summed, keeps the first operand's
/// unit (500bf ÷ 4 reads 125bf; 500bf + 1yd³ = 824bf; 1yd² + 2ft² = 3yd²).
/// A length answer, scaled, summed or made from other quantities, is
/// written as the trade compound, or in the smallest metric unit typed when
/// every length that went in was metric, whatever their order (3yd × 2 =
/// 18ft 0in; 1m + 1mm = 1,001mm, where metres would hide the millimetre);
/// an area or a volume made from lengths answers in feet, or in that
/// metric unit by the same vote (2cm × 3cm = 6cm²). A sum or difference of
/// lengths or of areas that mixes imperial and metric follows the System of
/// units setting, in either order (Section 6; owner decision of 3 October
/// 2026): 12ft + 1m reads 15ft 3-3/8in under Imperial and 4.66m under
/// Metric, and 12ft² + 1m² reads 22.76ft² or 2.11m² the same way. A product
/// or a quotient that mixes them follows the setting too, in either order
/// (Section 6; owner decision of 18 November 2026): 0.55m³ ÷ 22ft reads
/// 0.88ft² under Imperial and 0.08m² under Metric, and 2m × 3ft reads
/// 19.69ft² or 1.83m² whichever side the metre is on. A volume sum keeps
/// its first operand's unit (500bf + 1yd³ = 824bf, 1yd³ + 1m³ = 2.31yd³),
/// since Section 6 decides sums of lengths and areas only. Acres and board
/// feet carry no length system and do not vote, so 1 acre × 1m answers in
/// m³.
/// A bare number scales an area in either order, where the prototype
/// refused 3 × 12ft².
///
/// A pair the table has no row for is a dimension error whatever the
/// numbers: 12lbs ÷ 0ft is refused for its dimensions, and ÷ 0 is its own
/// error only for a pair the table can divide.
///
/// Two bare numbers that are both exact — typed, or computed from typed
/// numbers without outgrowing a [Rational] — add, subtract, multiply and
/// divide exactly, as lengths do (Section 6, "Precision and storage"; owner
/// decision of 27 October 2026), so a typed difference is never rounded
/// away whatever digit it sits in: 3.00000000000001 − 3 is
/// 0.00000000000001, 19999999 + 0.00000001 − 19999999 is 0.00000001, and
/// 0.1 + 0.2 − 0.3 is 0 (rule 4.15). A typed number has at most fifteen
/// digits ([EntryBuffer.maxDigits]; Section 5.1), so it always fits a
/// [Rational]; only a step whose exact result outgrows one is taken in
/// double math instead. A ratio of two lengths is exact too (Section 6;
/// owner decision of 28 October 2026): 36ft ÷ 12ft is exactly 3, so 36ft ÷
/// 12ft = − 3.00000000000001 = is −0.00000000000001 and 10ft ÷ 3ft × 3ft =
/// is exactly 10ft, with the same fallback to doubles when the fraction
/// outgrows a [Rational].
///
/// An area, a volume or a weight that was typed, or made from typed values
/// and exact lengths, carries its exact value too ([Area.exactSquareInches],
/// [Volume.exactCubicFeet], [Weight.exactHundredthsOfPound]). A sum or
/// difference of two exact ones is exact, and so is a ratio of two of one
/// kind, a product of two lengths or of an exact area and a length, and a
/// scaling by an exact number (Section 6, "Every typed length is stored
/// exactly as typed"): 100m² − 99.9m² − 0.1m² is exactly 0, (100m² −
/// 99.9m²) ÷ 0.1m² is exactly 1, and 19999999m² − 19999999m² + 0.00000001m²
/// is the 0.00000001m² that reads "Under 0.01m²" (rows 340 and 353).
///
/// A sum or difference with an operand kept as a double only (an angle, a
/// rule's answer, a bare number that came through double math such as a
/// trig ratio, or a step whose exact value outgrew a [Rational]) that is
/// zero within the floating-point error of its operands is zero: a residue
/// of a few ulps would otherwise read "Under 0.01m²" for a true zero
/// (Section 6, "A true zero still reads 0"). The band is two parts in 10¹⁵
/// of the operands' size, about seven times the residue a product and a
/// difference leave (under 3 × 10⁻¹⁶ across metric and imperial areas and
/// volumes), or of the largest value of the same kind the chain held
/// before the step when that is larger, since the residue of an earlier
/// step is carried into this one, where the last two operands alone would
/// keep it (rule 4.15). Exact values need no such rounding, and nor does a
/// length, unless a number that came through double math scaled it
/// ([Length.cameThroughDoubleMath]): such a length is a true zero within
/// the same band or within one kept 1/512 of a tick, the step it was kept
/// to, so 2m × SIN 45 × SIN 45 − 1m reads 0m.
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
  /// [earlier] holds the values the chain reached before this step; a sum
  /// or difference kept as a double measures its float-noise band against
  /// the largest of them of [left]'s kind too, so the residue an earlier
  /// step left reads as the true zero it is.
  ArithmeticOutcome combine(
    Quantity left,
    Operator operator,
    Quantity right, {
    Iterable<Quantity> earlier = const [],
  }) {
    final Quantity? value;
    try {
      value = switch (operator) {
        Operator.multiply => _multiply(left, right),
        Operator.divide => _divide(left, right),
        Operator.add || Operator.subtract => _addOrSubtract(
          left,
          right,
          sign: operator == Operator.add ? 1 : -1,
          earlier: earlier,
        ),
      };
    } on _TicksOutOfRange {
      return const ArithmeticFailed(CalculationError.outOfRange);
    } on _TooSmall {
      return const ArithmeticFailed(CalculationError.tooSmall);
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

  Quantity? _multiply(Quantity left, Quantity right) => switch ((left, right)) {
    (final Length a, final Length b) => Area(
      a.inches.toDouble() * b.inches.toDouble() * Area.squareTicksPerSquareInch,
      unit: _systemUnit([a.unit, b.unit]),
      exactSquareInches: _exactProduct(a.inches, b.inches),
    ),
    (final Area area, final Length length) => _volumeOf(area, length),
    (final Length length, final Area area) => _volumeOf(area, length),
    (final Scalar factor, final other) ||
    (final other, final Scalar factor) => _scaled(
      other,
      (number) => _timesNumber(factor, number),
      (value) => value * factor.value,
      (exact) => _exactProduct(exact, factor.exact),
      (length) => _scaledLength(length, factor),
    ),
    _ => null,
  };

  Quantity? _divide(Quantity left, Quantity right) {
    if (_magnitude(right) == 0) return null;
    return switch ((left, right)) {
      (_, final Scalar divisor) => _scaled(
        left,
        (number) => _overNumber(number, divisor),
        (value) => value / divisor.value,
        (exact) => _exactQuotient(exact, divisor.exact),
        (length) => _dividedLength(length, divisor),
      ),
      (final Area area, final Length length) => _exactOrKeptLength(
        () => _exactQuotient(area.exactSquareInches, length.inches),
        () => area.squareTicks / _magnitude(length),
        _lengthUnit([area.unit, length.unit]),
      ),
      (final Volume volume, final Area area) => _exactOrKeptLength(
        () => _exactQuotient(_exactCubicInches(volume), area.exactSquareInches),
        () => _cubicTicks(volume) / area.squareTicks,
        _lengthUnit([volume.unit, area.unit]),
      ),
      (final Volume volume, final Length length) => _areaOf(
        _exactQuotient(_exactCubicInches(volume), length.inches),
        _cubicTicks(volume) / _magnitude(length),
        _systemUnit([volume.unit, length.unit]),
      ),
      (final Length dividend, final Length divisor) => _ratioOfLengths(
        dividend,
        divisor,
      ),
      _ when left.dimension == right.dimension => switch (_exactQuotient(
        _exactOf(left),
        _exactOf(right),
      )) {
        final exact? => Scalar(exact.toDouble(), exact: exact),
        null => Scalar(_magnitude(left) / _magnitude(right)),
      },
      _ => null,
    };
  }

  Scalar _ratioOfLengths(Length dividend, Length divisor) {
    try {
      final exact = dividend.inches / divisor.inches;
      return Scalar(exact.toDouble(), exact: exact);
    } on RationalOverflow {
      return Scalar(_magnitude(dividend) / _magnitude(divisor));
    }
  }

  Quantity? _addOrSubtract(
    Quantity left,
    Quantity right, {
    required int sign,
    required Iterable<Quantity> earlier,
  }) {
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
    if (_exactSumOf(left, right, sign) case final sum?) return sum;
    final magnitude = _zeroWithinFloatNoise(
      _magnitude(left) + sign * _magnitude(right),
      of: math.max(
        _magnitude(left).abs() + _magnitude(right).abs(),
        _largestOfKind(earlier, left.dimension),
      ),
    );
    return switch (left) {
      Length() => _lengthSum(
        left,
        right as Length,
        sign: sign,
        ticks: magnitude,
        withinFloatNoise: magnitude.abs() <= _oneKeptPartOfATick,
      ),
      Area() => Area(
        magnitude,
        unit: _areaSumUnit(left.unit, (right as Area).unit),
      ),
      Volume() => Volume(magnitude, unit: left.unit),
      Weight() => Weight(magnitude, unit: left.unit),
      Angle() => Angle(magnitude, spelling: _sumSpelling(left, right as Angle)),
      Scalar() =>
        _exactScalar(
              left,
              right as Scalar,
              (x, y) => sign > 0 ? x + y : x - y,
            ) ??
            Scalar(magnitude),
    };
  }

  Length _lengthSum(
    Length left,
    Length right, {
    required int sign,
    required double ticks,
    required bool withinFloatNoise,
  }) {
    final unit = _lengthUnit([left.unit, right.unit]);
    Rational inches() =>
        sign > 0 ? left.inches + right.inches : left.inches - right.inches;
    if (!left.cameThroughDoubleMath && !right.cameThroughDoubleMath) {
      return _exactOrKeptLength(inches, () => ticks, unit);
    }
    return _exactOrKeptLength(
      () => withinFloatNoise ? const Rational(0) : inches(),
      () => withinFloatNoise ? 0 : ticks,
      unit,
      cameThroughDoubleMath: true,
    );
  }

  static const double _oneKeptPartOfATick = 1 / Length.partsPerTick;

  static AngleSpelling _sumSpelling(Angle left, Angle right) =>
      left.spelling == AngleSpelling.degreesMinutesSeconds &&
          right.spelling == AngleSpelling.degreesMinutesSeconds
      ? AngleSpelling.degreesMinutesSeconds
      : AngleSpelling.degrees;

  static double _zeroWithinFloatNoise(double value, {required double of}) =>
      value.abs() <= of * _floatNoise ? 0 : value;

  static const double _floatNoise = 2e-15;

  double _largestOfKind(Iterable<Quantity> values, Dimension dimension) =>
      values
          .where((value) => value.dimension == dimension)
          .map((value) => _magnitude(value).abs())
          .fold(0, math.max);

  Scalar? _exactScalar(
    Scalar left,
    Scalar right,
    Rational Function(Rational, Rational) compute,
  ) {
    if ((left.exact, right.exact) case (final a?, final b?)) {
      try {
        final exact = compute(a, b);
        return Scalar(exact.toDouble(), exact: exact);
      } on RationalOverflow {
        return null;
      }
    }
    return null;
  }

  bool _canDivide(Quantity left, Quantity right) => switch ((left, right)) {
    (_, Scalar()) ||
    (Area(), Length()) ||
    (Volume(), Area()) ||
    (Volume(), Length()) => true,
    _ => left.dimension == right.dimension,
  };

  Quantity _scaled(
    Quantity quantity,
    Scalar Function(Scalar) scaleNumber,
    double Function(double) scale,
    Rational? Function(Rational?) scaleExact,
    Length Function(Length) scaleLength,
  ) => switch (quantity) {
    final Length length => scaleLength(length),
    Area() => Area(
      scale(quantity.squareTicks),
      unit: quantity.unit,
      exactSquareInches: scaleExact(quantity.exactSquareInches),
    ),
    Volume() => Volume(
      scale(quantity.cubicFeet),
      unit: quantity.unit,
      exactCubicFeet: scaleExact(quantity.exactCubicFeet),
    ),
    Weight() => Weight(
      scale(quantity.hundredthsOfPound),
      unit: quantity.unit,
      exactHundredthsOfPound: scaleExact(quantity.exactHundredthsOfPound),
    ),
    Angle() => Angle(scale(quantity.degrees)),
    final Scalar number => scaleNumber(number),
  };

  Rational? _exactOf(Quantity quantity) => switch (quantity) {
    Area() => quantity.exactSquareInches,
    Volume() => quantity.exactCubicFeet,
    Weight() => quantity.exactHundredthsOfPound,
    Length() || Angle() || Scalar() => null,
  };

  Quantity? _exactSumOf(Quantity left, Quantity right, int sign) =>
      switch ((left, right)) {
        (final Area a, final Area b) => switch (_exactSum(
          a.exactSquareInches,
          b.exactSquareInches,
          sign,
        )) {
          final exact? => Area(
            exact.toDouble() * Area.squareTicksPerSquareInch,
            unit: _areaSumUnit(a.unit, b.unit),
            exactSquareInches: exact,
          ),
          null => null,
        },
        (final Volume a, final Volume b) => switch (_exactSum(
          a.exactCubicFeet,
          b.exactCubicFeet,
          sign,
        )) {
          final exact? => Volume(
            exact.toDouble(),
            unit: a.unit,
            exactCubicFeet: exact,
          ),
          null => null,
        },
        (final Weight a, final Weight b) => switch (_exactSum(
          a.exactHundredthsOfPound,
          b.exactHundredthsOfPound,
          sign,
        )) {
          final exact? => Weight(
            exact.toDouble(),
            unit: a.unit,
            exactHundredthsOfPound: exact,
          ),
          null => null,
        },
        _ => null,
      };

  static Rational? _exactSum(Rational? left, Rational? right, int sign) {
    if (left == null || right == null) return null;
    try {
      return sign > 0 ? left + right : left - right;
    } on RationalOverflow {
      return null;
    }
  }

  static Rational? _exactProduct(Rational? left, Rational? right) {
    if (left == null || right == null) return null;
    try {
      return left * right;
    } on RationalOverflow {
      return null;
    }
  }

  static Rational? _exactQuotient(Rational? dividend, Rational? divisor) {
    if (dividend == null || divisor == null) return null;
    try {
      return dividend / divisor;
    } on RationalOverflow {
      return null;
    }
  }

  Scalar _timesNumber(Scalar a, Scalar b) =>
      _exactScalar(a, b, (x, y) => x * y) ?? Scalar(a.value * b.value);

  Scalar _overNumber(Scalar a, Scalar b) =>
      _exactScalar(a, b, (x, y) => x / y) ?? Scalar(a.value / b.value);

  Length _scaledLength(Length length, Scalar factor) {
    final unit = _lengthUnit([length.unit]);
    if (factor.exact case final exact?) {
      return _exactOrKeptLength(
        () => length.inches * exact,
        () => length.preciseTicks * factor.value,
        unit,
        cameThroughDoubleMath: length.cameThroughDoubleMath,
      );
    }
    return _exactOrKeptLength(
      () => _exactProduct(length.inches, _withinFloatNoise(factor.value)),
      () => length.preciseTicks * factor.value,
      unit,
      cameThroughDoubleMath: true,
    );
  }

  Length _dividedLength(Length length, Scalar divisor) {
    final unit = _lengthUnit([length.unit]);
    if (divisor.exact case final exact?) {
      return _exactOrKeptLength(
        () => length.inches / exact,
        () => length.preciseTicks / divisor.value,
        unit,
        cameThroughDoubleMath: length.cameThroughDoubleMath,
      );
    }
    return _exactOrKeptLength(
      () => _exactQuotient(length.inches, _withinFloatNoise(divisor.value)),
      () => length.preciseTicks / divisor.value,
      unit,
      cameThroughDoubleMath: true,
    );
  }

  static Rational? _withinFloatNoise(double number) {
    final spelling = number.toStringAsPrecision(_digitsADoubleHolds);
    if (!spelling.contains('.') || spelling.contains('e')) {
      return Rational.tryParse(spelling);
    }
    return Rational.tryParse(spelling.replaceFirst(RegExp(r'\.?0+$'), ''));
  }

  static const int _digitsADoubleHolds = 15;

  Length _exactOrKeptLength(
    Rational? Function() exact,
    double Function() approximateTicks,
    Unit unit, {
    bool cameThroughDoubleMath = false,
  }) {
    Length kept() => _keptLength(
      approximateTicks(),
      unit,
      cameThroughDoubleMath: cameThroughDoubleMath,
    );
    try {
      if (exact() case final inches?) {
        return _exactLength(
          inches,
          unit,
          cameThroughDoubleMath: cameThroughDoubleMath,
        );
      }
    } on RationalOverflow {
      return kept();
    }
    return kept();
  }

  Length _keptLength(
    double ticks,
    Unit unit, {
    bool cameThroughDoubleMath = false,
  }) {
    _ensureWithinTicks(ticks);
    if (ticks != 0 && (ticks * Length.partsPerTick).abs() < 1) {
      throw const _TooSmall();
    }
    return Length.computed(
      ticks,
      unit: unit,
      cameThroughDoubleMath: cameThroughDoubleMath,
    );
  }

  Area _areaOf(Rational? exactSquareInches, double squareTicks, Unit unit) =>
      Area(
        exactSquareInches == null
            ? squareTicks
            : exactSquareInches.toDouble() * Area.squareTicksPerSquareInch,
        unit: unit,
        exactSquareInches: exactSquareInches,
      );

  static Rational? _exactCubicInches(Volume volume) => _exactProduct(
    volume.exactCubicFeet,
    const Rational(_cubicInchesPerCubicFoot),
  );

  Length _exactLength(
    Rational inches,
    Unit unit, {
    bool cameThroughDoubleMath = false,
  }) {
    final ticks = inches.toDouble() * Length.ticksPerInch;
    _ensureWithinTicks(ticks);
    return Length.exact(
      inches,
      unit: unit,
      cameThroughDoubleMath: cameThroughDoubleMath,
    );
  }

  Volume _volumeOf(Area area, Length length) => Volume(
    area.squareFeet * length.inches.toDouble() / Unit.foot.inchesPer.toDouble(),
    unit: _systemUnit([area.unit, length.unit]),
    exactCubicFeet: _exactProduct(
      area.exactSquareInches,
      _exactQuotient(length.inches, const Rational(_cubicInchesPerCubicFoot)),
    ),
  );

  static const int _cubicInchesPerCubicFoot = 1728;

  double _magnitude(Quantity quantity) => switch (quantity) {
    Length() => quantity.inches.toDouble() * Length.ticksPerInch,
    Area() => quantity.squareTicks,
    Volume() => quantity.cubicFeet,
    Weight() => quantity.hundredthsOfPound,
    Angle() => quantity.degrees,
    Scalar() => quantity.value,
  };

  double _cubicTicks(Volume volume) =>
      volume.cubicFeet *
      Length.ticksPerFoot *
      Length.ticksPerFoot *
      Length.ticksPerFoot;

  Unit _lengthUnit(List<Unit> units) => _votedUnit(units, Unit.footInch);

  Unit _systemUnit(List<Unit> units) => _votedUnit(units, Unit.foot);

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

  Unit _areaSumUnit(Unit first, Unit second) =>
      _mixesSystems(first, second) ? _settingUnit(Unit.foot) : first;

  bool _mixesSystems(Unit first, Unit second) =>
      first.compoundRank > 0 &&
      second.compoundRank > 0 &&
      first.isMetric != second.isMetric;

  Unit _settingUnit(Unit imperial) =>
      system == MeasurementSystem.metric ? Unit.metre : imperial;

  Unit _smallerUnit(Unit a, Unit b) => b.ticksPerUnit < a.ticksPerUnit ? b : a;

  static void _ensureWithinTicks(double ticks) {
    if (!ticks.isFinite || ticks.abs() > maxTicks) {
      throw const _TicksOutOfRange();
    }
  }

  @override
  List<Object?> get props => [system];
}

class _TicksOutOfRange implements Exception {
  const _TicksOutOfRange();
}

class _TooSmall implements Exception {
  const _TooSmall();
}
