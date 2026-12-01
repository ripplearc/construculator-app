import 'dart:math' as math;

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

  /// How many times larger than [value] the numbers were whose rounding
  /// error it carries: 1 for a typed or an exact value and for a zero, and
  /// 10,000 for the 0.1m² that 1,000m² − 999.9m² leaves in double math. A
  /// product or a quotient keeps it, since it shrinks or grows the value and
  /// its error alike: what 1 ÷ 9999999 three times leaves is a real number,
  /// however small it is beside the 1. Where both operands carry more than
  /// their own error, the two add up. The answer of a trig key carries what
  /// its slope makes of the angle's error (`TrigFunction.errorGrowthAt`).
  final double noise;

  const ArithmeticValue(this.value, {this.noise = 1});

  @override
  List<Object?> get props => [value, noise];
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
/// tick. A sum, a difference or a scaling whose exact fraction outgrows
/// what a [Rational] holds is an answer too, not an error: it is taken in
/// double math and kept to 1/512 of a tick, so 10ft × COS 37 × 1.15 is 9ft
/// 2-3/16in. The tick limit is read off the double of the exact inches, so
/// that the check itself never outgrows the store and 19999999ft +
/// 1/9999973in stays exact, with its small part kept for the step that
/// takes the big one away again. While its exact fraction fits, a length is
/// kept exactly however small it is: 1in ÷ 40000 reads Under 1/16in, and
/// 1in ÷ 100000 × 100000 is 1in again. Only a length that left the exact
/// path can be too small to keep ([Length.isTooSmallToKeep]): the next step
/// goes on from its unrounded ticks, and [ChainEvaluator.answerOf] refuses
/// it as an answer (Section 5, "Too small"; 1in ÷ 9999999 three times). A
/// length answer beyond [maxTicks] in either direction, or any answer that
/// overflowed to infinity, is refused as [CalculationError.outOfRange]
/// rather than clamped to a wrong number.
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
///
/// Two bare numbers that are both exact — typed, or computed from typed
/// numbers without outgrowing a [Rational] — add, subtract, multiply and
/// divide exactly, as lengths do (Section 6, "Precision and storage"; owner
/// decision of 27 October 2026), so a typed difference is never rounded
/// away whatever digit it sits in: 3.00000000000001 − 3 is
/// 0.00000000000001, 19999999 + 0.00000001 − 19999999 is 0.00000001, and
/// 0.1 + 0.2 − 0.3 is 0 (rule 4.15). A typed number has at most fifteen
/// digits ([EntryBuffer.maxDigits]; Section 5.1), so it always fits a
/// [Rational]; a step whose exact result outgrows one keeps it as a
/// [WideFraction], so 9.9999999 × 9.9999999 − 99.999998 is
/// 0.00000000000001 and not 0. A ratio of two lengths is exact too (Section 6;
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
/// volumes), or of the size an operand's own rounding error came from
/// ([ArithmeticValue.noise]) when that is larger, since the residue of an
/// earlier step is carried into this one, where the last two operands alone
/// would keep it (rule 4.15). Exact values need no such rounding, and nor
/// does a length, unless a number that came through double math scaled it
/// ([Length.cameThroughDoubleMath], [Length.isKeptToPartOfATick]). Such a
/// length has the same band: 30 SIN × 10m − 5m and 2m × SIN 45 × SIN 45 −
/// 1m read 0m, and 30 SIN × 10m − 4.9999999m keeps its real 0.0000001m.
/// The number that scales it is read to the fifteen digits a double holds,
/// which can move it by five parts in 10¹⁵, so each such reading makes the
/// band six parts wider: 10ft × TAN 1 × TAN 89 − 10ft is 0ft 0in. A trig
/// answer brings the error of its angle too, which a steep angle makes
/// large, so 25kg × TAN 0.001 × TAN 89.999 − 25kg is 0kg. The chain counts
/// every trig answer, and a Calc in double math that opens a new tape, as
/// good to one part in 10¹¹ at best: the tape a Calc came from is gone, and
/// with it the size of the error it holds, so 10m × TAN 1 × TAN 89 = and
/// then − 10m reads 0m, as it does without the = between.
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
  /// [leftNoise] and [rightNoise] are the [ArithmeticValue.noise] of the
  /// steps that made the operands. A sum or difference kept as a double
  /// measures its float-noise band against them too, so the residue an
  /// earlier step left reads as the true zero it is. A difference
  /// [isWrittenInFull] says yes to is one the user can read, so that band
  /// never makes it 0: 30kg × TAN 89.9999 − 17188733.84kg is 0.01kg.
  ///
  /// [bothInInches] says both values were read straight from chips the user
  /// typed in inches alone, neither worked out nor carried; only then does an
  /// in² area times a length answer in in³ (decision tree row 589), 9-1/2in
  /// as well as 9in.
  ArithmeticOutcome combine(
    Quantity left,
    Operator operator,
    Quantity right, {
    double leftNoise = 1,
    double rightNoise = 1,
    bool Function(Quantity difference)? isWrittenInFull,
    bool bothInInches = false,
  }) {
    final noiseSize = math.max(
      _magnitude(left).abs() * leftNoise,
      _magnitude(right).abs() * rightNoise,
    );
    final Quantity? value;
    try {
      value = switch (operator) {
        Operator.multiply => _multiply(left, right, bothInInches: bothInInches),
        Operator.divide => _divide(left, right),
        Operator.add || Operator.subtract => _addOrSubtract(
          left,
          right,
          sign: operator == Operator.add ? 1 : -1,
          noiseSize: noiseSize,
          isWrittenInFull: isWrittenInFull,
        ),
      };
    } on _TicksOutOfRange {
      return const ArithmeticFailed(CalculationError.outOfRange);
    }
    if (value case final value?) {
      if (!_magnitude(value).isFinite) {
        return const ArithmeticFailed(CalculationError.outOfRange);
      }
      return ArithmeticValue(
        value,
        noise: switch (operator) {
          _ when isExact(value) || _magnitude(value) == 0 => 1,
          Operator.multiply || Operator.divide =>
            leftNoise +
                rightNoise -
                1 +
                (_readsToFifteenDigits(left, right) ? _fifteenDigitNoise : 0),
          Operator.add ||
          Operator.subtract => math.max(1, noiseSize / _magnitude(value).abs()),
        },
      );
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
      _magnitude(a) * _magnitude(b),
      unit: _systemUnit([a.unit, b.unit]),
      exactSquareInches: _exactProduct(_exactOf(a), _exactOf(b)),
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
        () => _exactQuotient(area.exactSquareInches, _exactOf(length)),
        area.squareTicks / _magnitude(length),
        _lengthUnit([area.unit, length.unit]),
      ),
      (final Volume volume, final Area area) => _exactOrKeptLength(
        () => _exactQuotient(_exactCubicInches(volume), area.exactSquareInches),
        _cubicTicks(volume) / area.squareTicks,
        _lengthUnit([volume.unit, area.unit]),
      ),
      (final Volume volume, final Length length) => _areaOf(
        _exactQuotient(_exactCubicInches(volume), _exactOf(length)),
        _cubicTicks(volume) / _magnitude(length),
        _systemUnit([volume.unit, length.unit]),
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

  Quantity? _addOrSubtract(
    Quantity left,
    Quantity right, {
    required int sign,
    required double noiseSize,
    required bool Function(Quantity difference)? isWrittenInFull,
  }) {
    if (_exactSumOf(left, right, sign) case final sum?) return sum;
    final size = _magnitude(left).abs() + _magnitude(right).abs();
    if (isWrittenInFull != null && noiseSize > size) {
      final difference = _inexactSum(left, right, sign: sign, noiseSize: size);
      if (difference != null && isWrittenInFull(difference)) return difference;
    }
    return _inexactSum(
      left,
      right,
      sign: sign,
      noiseSize: math.max(size, noiseSize),
    );
  }

  Quantity? _inexactSum(
    Quantity left,
    Quantity right, {
    required int sign,
    required double noiseSize,
  }) {
    final magnitude = _zeroWithinFloatNoise(
      _magnitude(left) + sign * _magnitude(right),
      of: noiseSize,
    );
    if (left.dimension != right.dimension) {
      return switch ((left, right)) {
        (Angle(), Scalar()) || (Scalar(), Angle()) => Angle(magnitude),
        _ => null,
      };
    }
    return switch (left) {
      Length() => _lengthSum(
        left,
        right as Length,
        sign: sign,
        ticks: magnitude,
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
      Scalar() => _number(
        left,
        right as Scalar,
        (a, b) => (a.$1 * b.$2 + BigInt.from(sign) * b.$1 * a.$2, a.$2 * b.$2),
        inDoubleMath: magnitude,
      ),
      Money() => Money(magnitude),
    };
  }

  Length _lengthSum(
    Length left,
    Length right, {
    required int sign,
    required double ticks,
  }) {
    final unit = _lengthUnit([left.unit, right.unit]);
    if (left.isKeptToPartOfATick || right.isKeptToPartOfATick) {
      return _keptLength(ticks, unit);
    }
    Rational inches() =>
        sign > 0 ? left.inches + right.inches : left.inches - right.inches;
    final cameThroughDoubleMath =
        left.cameThroughDoubleMath || right.cameThroughDoubleMath;
    return _exactOrKeptLength(
      () => cameThroughDoubleMath && ticks == 0 ? const Rational(0) : inches(),
      ticks,
      unit,
      cameThroughDoubleMath: cameThroughDoubleMath,
    );
  }

  static AngleSpelling _sumSpelling(Angle left, Angle right) =>
      left.spelling == AngleSpelling.degreesMinutesSeconds &&
          right.spelling == AngleSpelling.degreesMinutesSeconds
      ? AngleSpelling.degreesMinutesSeconds
      : AngleSpelling.degrees;

  static double _zeroWithinFloatNoise(double value, {required double of}) =>
      value.abs() <= of * _floatNoise ? 0 : value;

  static const double _floatNoise = 2e-15;

  /// Whether [quantity] holds the exact number it was typed as or worked
  /// out to, and no rounding error of a double.
  static bool isExact(Quantity quantity) => switch (quantity) {
    Length() => !quantity.cameThroughDoubleMath,
    Area() => quantity.exactSquareInches != null,
    Volume() => quantity.exactCubicFeet != null,
    Weight() => quantity.exactHundredthsOfPound != null,
    Scalar() => quantity.exact != null || quantity.wideExact != null,
    Angle() || Money() => false,
  };

  static Scalar _number(
    Scalar left,
    Scalar right,
    WideFraction Function(WideFraction, WideFraction) compute, {
    required double inDoubleMath,
  }) {
    final (a, b) = (_fractionOf(left), _fractionOf(right));
    if (a == null || b == null) return Scalar(inDoubleMath);
    final (top, bottom) = compute(a, b);
    final shared = top.gcd(bottom) * BigInt.from(bottom.sign);
    final (numerator, denominator) = (top ~/ shared, bottom ~/ shared);
    if (numerator.abs() <= _longestInRational &&
        denominator <= _longestInRational) {
      final exact = Rational(numerator.toInt(), denominator.toInt());
      return Scalar(exact.toDouble(), exact: exact);
    }
    if (math.max(numerator.bitLength, denominator.bitLength) > _widestBits) {
      return Scalar(inDoubleMath);
    }
    return Scalar(numerator / denominator, wideExact: (numerator, denominator));
  }

  static WideFraction? _fractionOf(Scalar number) => switch (number.exact) {
    Rational(:final numerator, :final denominator) => (
      BigInt.from(numerator),
      BigInt.from(denominator),
    ),
    null => number.wideExact,
  };

  static final BigInt _longestInRational = BigInt.from(Rational.maxMagnitude);

  static const int _widestBits = 1000;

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
      unit: _scaledAreaUnit(quantity.unit),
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
    Money() => Money(scale(quantity.cents)),
  };

  Rational? _exactOf(Quantity quantity) => switch (quantity) {
    Length() => quantity.cameThroughDoubleMath ? null : quantity.inches,
    Area() => quantity.exactSquareInches,
    Volume() => quantity.exactCubicFeet,
    Weight() => quantity.exactHundredthsOfPound,
    Angle() || Scalar() || Money() => null,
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
            unit: _weightSumUnit(a.unit, b.unit),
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

  Scalar _timesNumber(Scalar a, Scalar b) => _number(
    a,
    b,
    (a, b) => (a.$1 * b.$1, a.$2 * b.$2),
    inDoubleMath: a.value * b.value,
  );

  Scalar _overNumber(Scalar a, Scalar b) => _number(
    a,
    b,
    (a, b) => (a.$1 * b.$2, a.$2 * b.$1),
    inDoubleMath: a.value / b.value,
  );

  Length _scaledLength(Length length, Scalar factor) {
    final unit = _lengthUnit([length.unit]);
    final ticks = _magnitude(length) * factor.value;
    if (length.isKeptToPartOfATick) return _keptLength(ticks, unit);
    if (factor.exact case final exact?) {
      return _exactOrKeptLength(
        () => length.inches * exact,
        ticks,
        unit,
        cameThroughDoubleMath: length.cameThroughDoubleMath,
      );
    }
    return _exactOrKeptLength(
      () => _exactProduct(length.inches, _withinFloatNoise(factor.value)),
      ticks,
      unit,
      cameThroughDoubleMath: true,
    );
  }

  Length _dividedLength(Length length, Scalar divisor) {
    final unit = _lengthUnit([length.unit]);
    final ticks = _magnitude(length) / divisor.value;
    if (length.isKeptToPartOfATick) return _keptLength(ticks, unit);
    if (divisor.exact case final exact?) {
      return _exactOrKeptLength(
        () => length.inches / exact,
        ticks,
        unit,
        cameThroughDoubleMath: length.cameThroughDoubleMath,
      );
    }
    return _exactOrKeptLength(
      () => _exactQuotient(length.inches, _withinFloatNoise(divisor.value)),
      ticks,
      unit,
      cameThroughDoubleMath: true,
    );
  }

  static Rational? _withinFloatNoise(double number) {
    final spelling = number.toStringAsPrecision(_digitsADoubleHolds);
    if (!spelling.contains('.')) {
      return Rational.tryParse(spelling);
    }
    return Rational.tryParse(spelling.replaceFirst(RegExp(r'\.?0+$'), ''));
  }

  static bool _readsToFifteenDigits(Quantity left, Quantity right) => switch ((
    left,
    right,
  )) {
    (final Length length, Scalar(exact: null)) ||
    (Scalar(exact: null), final Length length) => !length.isKeptToPartOfATick,
    _ => false,
  };

  static const int _digitsADoubleHolds = 15;

  static const double _fifteenDigitNoise = 3;

  Length _exactOrKeptLength(
    Rational? Function() exact,
    double ticks,
    Unit unit, {
    bool cameThroughDoubleMath = false,
  }) {
    try {
      if (exact() case final inches?) {
        return _exactLength(
          inches,
          unit,
          cameThroughDoubleMath: cameThroughDoubleMath,
        );
      }
    } on RationalOverflow {
      return _keptLength(ticks, unit);
    }
    return _keptLength(ticks, unit);
  }

  Length _keptLength(double ticks, Unit unit) {
    _ensureWithinTicks(ticks);
    return Length.computed(ticks, unit: unit);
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

  Volume _volumeOf(Area area, Length length, {required bool bothInInches}) =>
      Volume(
        area.squareFeet * _magnitude(length) / Length.ticksPerFoot,
        unit: _volumeUnit(area.unit, length.unit, bothInInches: bothInInches),
        exactCubicFeet: _exactProduct(
          area.exactSquareInches,
          _exactQuotient(
            _exactOf(length),
            const Rational(_cubicInchesPerCubicFoot),
          ),
        ),
      );

  Unit _volumeUnit(Unit area, Unit length, {required bool bothInInches}) =>
      bothInInches ? Unit.inch : _systemUnit([area, length]);

  Unit _scaledAreaUnit(Unit unit) => unit == Unit.inch ? Unit.foot : unit;

  static const int _cubicInchesPerCubicFoot = 1728;

  double _magnitude(Quantity quantity) => switch (quantity) {
    Length() =>
      quantity.unroundedTicks ??
          quantity.inches.toDouble() * Length.ticksPerInch,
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
