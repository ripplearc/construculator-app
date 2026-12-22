import 'package:construculator/libraries/calculator_engine/models/dimension.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/rational.dart';
import 'package:construculator/libraries/calculator_engine/models/token.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';
import 'package:construculator/libraries/calculator_engine/quantity_parser.dart';
import 'package:construculator/libraries/calculator_engine/quantity_speller.dart';
import 'package:equatable/equatable.dart';

/// Why a unit key was refused on a finished value. The app turns each into
/// the toast of UX Design Doc Section 5.2.
enum UnitKeyRefusal {
  /// The same length key a fourth time: there is no ft⁴ ("Feet stop at
  /// cubic").
  stopsAtCubic,

  /// A second press would make an area or a volume of a value whose key can
  /// only hold a length ("Width keeps 22ft").
  keepsLength,

  /// A weight or board-foot key on a value already in that unit ("Already
  /// in pounds"), or the length key a result is already in on that result
  /// ("Already in square feet", "Already in feet"; decision tree rows 48 and
  /// 653).
  alreadyInUnit,

  /// A unit of one dimension on a value of another ("Can't convert to
  /// kilograms").
  cannotConvert,
}

/// What a unit key did to a finished value.
sealed class UnitKeyOutcome extends Equatable {
  const UnitKeyOutcome();
}

/// The value was re-spelled in the unit pressed; it is the same quantity.
final class UnitKeyConverted extends UnitKeyOutcome {
  /// The value in its new unit.
  final Quantity value;

  /// The tokens the tape now shows for it.
  final List<Token> tokens;

  const UnitKeyConverted(this.value, this.tokens);

  @override
  List<Object?> get props => [value, tokens];
}

/// The same key was pressed again and raised the dimension: 4in → 4in² →
/// 4in³.
final class UnitKeyRaised extends UnitKeyOutcome {
  /// The area or volume the value became.
  final Quantity value;

  /// The one token the tape now shows, with its power raised.
  final List<Token> tokens;

  const UnitKeyRaised(this.value, this.tokens);

  @override
  List<Object?> get props => [value, tokens];
}

/// The key could not apply; the value is untouched and the press explains
/// itself.
final class UnitKeyRefused extends UnitKeyOutcome {
  /// Why the press was refused.
  final UnitKeyRefusal reason;

  /// For [UnitKeyRefusal.stopsAtCubic], and for [UnitKeyRefusal.alreadyInUnit]
  /// on a volume result or on a length result in feet, the reading a
  /// different length key would give (Feet → 2,106ft³), so the toast can
  /// point at it.
  final Quantity? alternative;

  const UnitKeyRefused(this.reason, {this.alternative});

  @override
  List<Object?> get props => [reason, alternative];
}

/// What a unit key does to a value that is already finished (UX Design Doc
/// rule 4.3; Section 6, "Unit keys convert and raise").
///
/// A unit key on a finished value converts it in place: 22ft then [Inch]
/// reads 264in. The same length key pressed again raises the dimension,
/// ft → ft² → ft³, and stops at cubic. It raises the stored value and not the
/// text: 4in then [Feet] reads 0.333ft, and [Feet] again is one third of a
/// ft², since converting a value never changes it (rule 4.15). [Feet] on a
/// value with leftover
/// inches shows the trade compound (224in → 18ft 8in) and on a compound
/// toggles back to decimal feet; a value under a foot converts to decimal
/// feet, never "0ft 4in". A fraction (7/16in then [Inch] reads 0.438in) is
/// re-spelled, not raised, while decimal feet raise as any other number does:
/// 616.5ft then [Feet] is 616.5ft² (decision tree rows 62, 647 and 660), and
/// [Inch] then [Feet] gives its feet and inches. Weight keys convert a weight
/// and never raise.
///
/// A result never raises its dimension (rule 4.15): [pressOnResult] refuses
/// the length key a result is already written in, and [Feet] on a result in
/// feet and inches never toggles it to decimal feet (decision tree row 48).
///
/// The key's effect on a number still being typed — closing it, stepping a
/// compound down — is the entry grammar's (A2), not the ladder's.
class UnitLadder extends Equatable {
  /// How many pounds make a ton, shared by the parser and the speller so
  /// that a value read at 2,240 lb to the ton is never written back at
  /// 2,000.
  final int poundsPerTon;

  const UnitLadder({this.poundsPerTon = QuantityParser.defaultPoundsPerTon});

  /// Reads the raised token back as a quantity.
  QuantityParser get parser => QuantityParser(poundsPerTon: poundsPerTon);

  /// Writes a converted quantity as the tape's tokens.
  QuantitySpeller get speller => QuantitySpeller(poundsPerTon: poundsPerTon);

  /// Applies [key] to the finished [value] whose tape spelling is [tokens].
  ///
  /// [holdsLengthOnly] is true under a function key that can only hold a
  /// length (Width, Length, Height, Pitch…), which refuses the raise rather
  /// than silently making Width 22ft².
  ///
  /// A volume converts to the three cubed units the strip offers and to
  /// board feet; a raised token (2106ft³) converts with its power to any
  /// length key instead, as the prototype does.
  UnitKeyOutcome press({
    required List<Token> tokens,
    required Quantity value,
    required Unit key,
    bool holdsLengthOnly = false,
  }) {
    if (tokens.isEmpty) {
      return const UnitKeyRefused(UnitKeyRefusal.cannotConvert);
    }
    final isLengthKey = key.dimension == Dimension.length;
    final single = tokens.length == 1 ? tokens.first : null;
    if (single != null &&
        isLengthKey &&
        _raisesRatherThanRespells(single, key)) {
      return _raise(single, value, key, holdsLengthOnly: holdsLengthOnly);
    }
    if (single != null && single.power > 1 && isLengthKey) {
      if (value is Area) return _convert(value.spelledIn(key));
      if (value is Volume) return _convert(value.spelledIn(key));
    }
    if (value is Area &&
        key != value.unit &&
        (isLengthKey || key == Unit.acre)) {
      return _convert(value.spelledIn(key));
    }
    if (isLengthKey && value is Length) {
      return _convert(value.spelledIn(_footInchOrKey(value, key, tokens)));
    }
    if (value is Volume && _isCubedOrBoardFootKey(key) && key != value.unit) {
      return _convert(value.spelledIn(key));
    }
    if (value is Weight &&
        key.dimension == Dimension.weight &&
        key != value.unit) {
      return _convert(value.spelledIn(key));
    }
    if (key == tokens.last.unit) {
      return const UnitKeyRefused(UnitKeyRefusal.alreadyInUnit);
    }
    return const UnitKeyRefused(UnitKeyRefusal.cannotConvert);
  }

  /// Applies [key] to the [value] of a result, which converts as a finished
  /// value does and never raises (UX Design Doc rule 4.15).
  ///
  /// The length key an area or a volume is already written in is refused:
  /// 10ft × 12ft = then [Feet] stays 120ft² and never reads 120ft³, 2m × 3m =
  /// then [m] stays 6m², and 450ft³ then [Feet] stays as it is, with the
  /// reading another key gives as the [UnitKeyRefused.alternative]
  /// (decision tree row 653).
  ///
  /// So is the key a length is already in: 12ft + 6in = then [Feet] stays
  /// 12ft 6in, never 12.5ft, and 0.17ft then [Feet] stays 0.17ft, both with
  /// the inches as the alternative (rows 48, 59 and 141); 6m then [m] stays
  /// 6m and names no other key.
  UnitKeyOutcome pressOnResult(Quantity value, Unit key) {
    if (key.dimension == Dimension.length) {
      if (value case Length(:final unit) when _isReadIn(unit, key)) {
        return UnitKeyRefused(
          UnitKeyRefusal.alreadyInUnit,
          alternative: key == Unit.foot ? value.spelledIn(Unit.inch) : null,
        );
      }
      if (value case Area(:final unit) when unit == key) {
        return const UnitKeyRefused(UnitKeyRefusal.alreadyInUnit);
      }
      if (value case Volume(:final unit) when unit == key) {
        return UnitKeyRefused(
          UnitKeyRefusal.alreadyInUnit,
          alternative: value.spelledIn(_otherCubedUnit(key)),
        );
      }
    }
    return press(tokens: speller.spell(value), value: value, key: key);
  }

  /// Spells the [value] an edit made a result again with in the unit [key]
  /// once gave that result (rule 4.8), without pressing [key] a second time:
  /// a press toggles, raises or refuses, and the user pressed nothing.
  ///
  /// [Unit.foot] writes feet and inches as it does on a result in another
  /// unit, so 12ft 6in stays 12ft 6in and never reads 12.5ft (decision tree
  /// row 48), and a volume takes every cubed unit from board feet too. A
  /// value the edit gave another dimension, which [key] cannot write, comes
  /// back as it is.
  Quantity spelledAsPicked(Quantity value, Unit key) {
    final isLengthKey = key.dimension == Dimension.length;
    final hasAPower = isLengthKey && key != Unit.footInch;
    return switch (value) {
      Length() when isLengthKey => value.spelledIn(
        _footInchOrKey(value, key, const []),
      ),
      Area() when hasAPower || key == Unit.acre => value.spelledIn(key),
      Volume() when hasAPower || key == Unit.boardFoot => value.spelledIn(key),
      Weight() when key.dimension == Dimension.weight => value.spelledIn(key),
      _ => value,
    };
  }

  static bool _isReadIn(Unit unit, Unit key) =>
      unit == key || (unit == Unit.footInch && key == Unit.foot);

  static Unit _otherCubedUnit(Unit key) =>
      key == Unit.foot ? Unit.yard : Unit.foot;

  bool _raisesRatherThanRespells(Token token, Unit key) =>
      token.unit == key && token.denominator == null;

  UnitKeyOutcome _raise(
    Token token,
    Quantity value,
    Unit key, {
    required bool holdsLengthOnly,
  }) {
    if (token.power == 3) {
      return UnitKeyRefused(
        UnitKeyRefusal.stopsAtCubic,
        alternative: value is Volume
            ? value.spelledIn(_otherCubedUnit(key))
            : null,
      );
    }
    if (holdsLengthOnly) {
      return const UnitKeyRefused(UnitKeyRefusal.keepsLength);
    }
    final quantity = _raisedFrom(value, key);
    if (quantity == null) {
      return const UnitKeyRefused(UnitKeyRefusal.cannotConvert);
    }
    return UnitKeyRaised(quantity, [token.copyWith(power: token.power + 1)]);
  }

  Quantity? _raisedFrom(Quantity value, Unit key) {
    final ticksPerUnit = key.ticksPerUnit;
    switch (value) {
      case Length():
        return Area(
          value.amountIn(key) * ticksPerUnit * ticksPerUnit,
          unit: key,
          exactSquareInches: value.cameThroughDoubleMath
              ? null
              : _exactProduct(value.inches, key.inchesPer),
        );
      case Area(:final squareTicks, :final exactSquareInches):
        final feetPerUnit = ticksPerUnit / Length.ticksPerFoot;
        return Volume(
          squareTicks /
              ticksPerUnit /
              ticksPerUnit *
              feetPerUnit *
              feetPerUnit *
              feetPerUnit,
          unit: key,
          exactCubicFeet: _exactProduct(
            exactSquareInches,
            key.inchesPer * const Rational(1, _cubicInchesPerCubicFoot),
          ),
        );
      case Volume() || Weight() || Angle() || Scalar() || Money():
        return null;
    }
  }

  static const int _cubicInchesPerCubicFoot =
      _inchesPerFoot * _inchesPerFoot * _inchesPerFoot;

  static Rational? _exactProduct(Rational? value, Rational factor) {
    if (value == null) return null;
    try {
      return value * factor;
    } on RationalOverflow {
      return null;
    }
  }

  static const int _inchesPerFoot = Length.ticksPerFoot ~/ Length.ticksPerInch;

  Unit _footInchOrKey(Length value, Unit key, List<Token> tokens) {
    final wasCompound = tokens.length > 1;
    final wholeInches = value.inches.floor();
    final isAFootOrMore = wholeInches >= _inchesPerFoot;
    final hasLeftoverInches =
        !value.inches.isWhole || wholeInches % _inchesPerFoot != 0;
    if (key == Unit.foot &&
        !wasCompound &&
        isAFootOrMore &&
        hasLeftoverInches) {
      return Unit.footInch;
    }
    return key;
  }

  bool _isCubedOrBoardFootKey(Unit key) =>
      key == Unit.foot ||
      key == Unit.yard ||
      key == Unit.metre ||
      key == Unit.boardFoot;

  UnitKeyConverted _convert(Quantity value) =>
      UnitKeyConverted(value, speller.spell(value));

  @override
  List<Object?> get props => [poundsPerTon];
}
