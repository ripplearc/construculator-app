import 'package:construculator/libraries/calculator_engine/models/dimension.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/rational.dart';
import 'package:construculator/libraries/calculator_engine/models/token.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';
import 'package:equatable/equatable.dart';

/// Reads the tokens of a finished value as a [Quantity].
///
/// This is where a typed number becomes a value, and it stays exactly what
/// was typed (UX Design Doc Section 6, "Precision and storage"): each
/// length token is an exact [Rational] of inches — 17.32 ft is 5196/25 in,
/// 1/16 in is 1/16 in, 1 mm is 5/127 in — and a compound is their exact
/// sum, so 18ft 8in is 224 in and 1ft 1/16in is 193/16 in whatever the
/// floating-point value of 1/16 was. Nothing here rounds to a tick; the
/// tick count is a view the [Length] computes.
///
/// The parser is a value, not a service: two parsers with the same ton
/// definition read every token list the same way.
class QuantityParser extends Equatable {
  /// Pounds in a ton when the "Pounds per ton" setting has not been changed.
  static const int defaultPoundsPerTon = 2000;

  /// How many pounds a [Unit.ton] token stands for. A setting rather than a
  /// constant because the long ton (2,240 lb) is a display-time choice that
  /// also decides what a typed "78 ton" weighs.
  final int poundsPerTon;

  const QuantityParser({this.poundsPerTon = defaultPoundsPerTon});

  /// The exact inches one length token stands for. A token whose number
  /// cannot be kept exactly — a fraction over zero, or more digits than a
  /// [Rational] holds — is a programming error here; [parse] answers `null`
  /// for the first, as it does for an open token, and keeps the second to
  /// 1/512 of a tick. A number whose inches outgrow a [Rational]
  /// (1,844,674,407,370,955 ft) is a [RationalOverflow], which [parse]
  /// answers `null` for too.
  Rational inchesOf(Token token) {
    final exact = exactValueOf(token);
    if (exact == null) {
      throw ArgumentError.value(token, 'token', 'has no exact value');
    }
    if (token.unit case final unit? when unit.dimension == Dimension.length) {
      return exact * unit.inchesPer;
    }
    throw ArgumentError.value(token, 'token', 'is not a length');
  }

  /// The quantity the tokens spell, or `null` while any token is still open
  /// or the tokens cannot be one value (a length beside a weight, a raised
  /// unit inside a compound, a fraction over zero, a length past the tick
  /// limit or below the 1/512 of a tick a kept length holds), so that the
  /// caller shows the error it already has. A length is kept exactly while
  /// its number fits a [Rational]: a decimal or a fraction with more digits
  /// than that (1.123456789012345678 ft) is kept to 1/512 of a tick, as a
  /// computed length is, so that it is still a value. A weight, an area and
  /// a volume carry their exact value beside the double
  /// ([Weight.exactHundredthsOfPound], [Area.exactSquareInches],
  /// [Volume.exactCubicFeet]) when it fits a [Rational], and stay a value
  /// without it when it does not, so a number too long for a [Rational] is
  /// still a weight.
  ///
  /// A single token pressed twice or three times is an area or a volume in
  /// that unit; a single board-foot token is a volume; weight tokens add up
  /// in hundredths of a pound; length tokens add up in ticks and a compound
  /// of imperial tokens is spelled as the trade's ft-in, while a metric
  /// compound (1m 20cm) has no trade spelling of its own and keeps the unit
  /// it was typed in.
  Quantity? parse(List<Token> tokens) {
    if (tokens.isEmpty ||
        tokens.any((token) => !token.isComplete || !token.value.isFinite)) {
      return null;
    }
    final first = tokens.first;
    final unit = first.unit;
    if (unit == null) return null;
    if (tokens.length == 1 && first.power > 1) return _raised(first, unit);
    if (tokens.length == 1 && unit == Unit.boardFoot) {
      return Volume(
        first.value / Volume.boardFeetPerCubicFoot,
        unit: Unit.boardFoot,
        exactCubicFeet: _exactProduct(
          exactValueOf(first),
          const Rational(1, Volume.boardFeetPerCubicFoot),
        ),
      );
    }
    if (unit.dimension != Dimension.length &&
        unit.dimension != Dimension.weight) {
      return null;
    }
    var inches = Rational.zero;
    var hundredthsOfPound = 0.0;
    Rational? exactHundredthsOfPound = Rational.zero;
    try {
      for (final token in tokens) {
        final tokenUnit = token.unit;
        if (tokenUnit == null ||
            tokenUnit.dimension != unit.dimension ||
            token.power > 1) {
          return null;
        }
        if (unit.dimension == Dimension.length) {
          final tokenInches = _keptInchesOf(token, tokenUnit);
          if (tokenInches == null) return null;
          inches += tokenInches;
        } else {
          final perUnit = tokenUnit.hundredthsOfPoundPer(
            poundsPerTon: poundsPerTon,
          );
          hundredthsOfPound += token.value * perUnit;
          exactHundredthsOfPound = _exactSum(
            exactHundredthsOfPound,
            _exactProduct(exactValueOf(token), Rational.tryParse('$perUnit')),
          );
        }
      }
    } on RationalOverflow {
      return null;
    }
    if (unit.dimension == Dimension.weight) {
      return Weight(
        hundredthsOfPound,
        unit: unit,
        exactHundredthsOfPound: exactHundredthsOfPound,
      );
    }
    return Length.exact(
      inches,
      unit: _footInchForImperialCompound(tokens, unit),
    );
  }

  Rational? _keptInchesOf(Token token, Unit unit) {
    final exact = exactValueOf(token);
    if (exact != null) return exact * unit.inchesPer;
    final ticks = token.value * unit.ticksPerUnit;
    final partsOfATick = (ticks * Length.partsPerTick).round();
    if (ticks.abs() > Length.maxTicks || (ticks != 0 && partsOfATick == 0)) {
      return null;
    }
    return Length.computed(ticks, unit: unit).inches;
  }

  /// The number [token] spells, exactly: its digits over the fraction's
  /// bottom number when [/] was pressed, so "0.1" is 1/10 and "7/8" is 7/8.
  /// `null` when it cannot be kept exactly: a fraction over zero, a fraction
  /// still open, or more digits than a [Rational] holds, which a typed
  /// number never has ([EntryBuffer.maxDigits]). This is what a
  /// bare number carries as [Scalar.exact], and what a length token is made
  /// of.
  Rational? exactValueOf(Token token) {
    final numerator = Rational.tryParse(token.digits);
    if (numerator == null) return null;
    final denominator = token.denominator;
    if (denominator == null) return numerator;
    final divisor = Rational.tryParse(denominator);
    if (divisor == null || divisor.isZero) return null;
    return numerator / divisor;
  }

  Quantity? _raised(Token token, Unit unit) {
    if (unit.dimension != Dimension.length) return null;
    final ticksPerUnit = unit.ticksPerUnit;
    final inchesPer = unit.inchesPer;
    if (token.power == 2) {
      return Area(
        token.value * ticksPerUnit * ticksPerUnit,
        unit: unit,
        exactSquareInches: _exactProduct(
          exactValueOf(token),
          inchesPer * inchesPer,
        ),
      );
    }
    final feetPerUnit = ticksPerUnit / Length.ticksPerFoot;
    final exactFeetPerUnit = inchesPer / Unit.foot.inchesPer;
    return Volume(
      token.value * feetPerUnit * feetPerUnit * feetPerUnit,
      unit: unit,
      exactCubicFeet: _exactProduct(
        exactValueOf(token),
        exactFeetPerUnit * exactFeetPerUnit * exactFeetPerUnit,
      ),
    );
  }

  static Rational? _exactProduct(Rational? value, Rational? factor) {
    if (value == null || factor == null) return null;
    try {
      return value * factor;
    } on RationalOverflow {
      return null;
    }
  }

  static Rational? _exactSum(Rational? sum, Rational? part) {
    if (sum == null || part == null) return null;
    try {
      return sum + part;
    } on RationalOverflow {
      return null;
    }
  }

  Unit _footInchForImperialCompound(List<Token> tokens, Unit first) {
    if (tokens.length == 1 || first.isMetric) return first;
    return Unit.footInch;
  }

  @override
  List<Object?> get props => [poundsPerTon];
}
