import 'package:construculator/libraries/calculator_engine/decimal_number_formatter.dart';
import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/models/dimension.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/rational.dart';
import 'package:construculator/libraries/calculator_engine/models/token.dart';
import 'package:construculator/libraries/calculator_engine/models/typed_decimals.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';
import 'package:construculator/libraries/calculator_engine/quantity_formatter.dart';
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
  /// in pounds").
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

  /// The tokens the tape now shows for it; none for a number too large to
  /// write, which the tape refuses.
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

  /// For [UnitKeyRefusal.stopsAtCubic], the reading a different length key
  /// would give (Feet → 2,106ft³), so the toast can point at it.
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
/// ft → ft² → ft³, and stops at cubic. [Feet] on a value of a foot or more
/// shows the trade compound (224in → 18ft 8in, 24in → 2ft 0in, part N5;
/// decision tree row 201) and on a compound toggles back to decimal feet; a
/// value under a foot converts to decimal feet, never "0ft 4in". A fraction
/// (7/16in then [Inch] reads 0.438in) and decimal feet ([Feet] on 18.67ft shows
/// the compound) are re-spelled, not raised. Weight keys convert a weight and
/// never raise.
///
/// A converted value is written as the conversion chip on the strip writes
/// it ([QuantityFormatter.tokens]), so the key and the chip land the same
/// text: 18ft 8in reads 6.22yd after [Yards], 1m reads 39-3/8in after [Inch]
/// (number display rules of 17 December 2026).
///
/// A raise takes the number the value holds, never the digits it is written
/// with (number display rules of 17 December 2026, rule B3): 12ft² reads
/// 1.33yd² after [Yards] and 36ft³ is what the next [Yards] makes of it. A ⌫
/// that takes the power off again takes the same step back ([lowered]).
/// Typed digits stay as typed (1.375ft²); digits that were rounded are
/// written anew by the rule of an area or a volume.
///
/// The key's effect on a number still being typed — closing it, stepping a
/// compound down — is the entry grammar's (A2), not the ladder's.
class UnitLadder extends Equatable {
  static const DecimalNumberFormatter _numbers = DecimalNumberFormatter();

  /// The settings a converted value is written by: the fractional resolution,
  /// the decimals of a metre and the pounds in a ton, the same ones the chips
  /// on the strip are written by.
  final CalculatorPreferences preferences;

  /// The ladder that writes converted values by [preferences].
  const UnitLadder({this.preferences = CalculatorPreferences.defaults});

  /// Writes a converted value as the strip writes its conversion chips.
  QuantityFormatter get formatter =>
      QuantityFormatter(preferences: preferences);

  /// The tokens a finished [value] is read by before a key is pressed on it:
  /// inches as one decimal number (39.37in), everything else as the strip
  /// writes it.
  List<Token> spell(Quantity value) => switch (value) {
    Length(unit: Unit.inch) => _decimalInches(value, TypedDecimals.none),
    _ => formatter.tokens(value),
  };

  /// Applies [key] to the finished [value] whose tape spelling is [tokens].
  ///
  /// [holdsLengthOnly] is true under a function key that can only hold a
  /// length (Width, Length, Height, Pitch…), which refuses the raise rather
  /// than silently making Width 22ft².
  ///
  /// [typed] is what was typed on the way to [value], so that a value put
  /// back in its first unit reads its first text: 12.345m after [Feet] and
  /// [Metre] is 12.345m, not 12.35m (number display rules of 17 December
  /// 2026, part N3).
  ///
  /// A volume converts to the three cubed units the strip offers and to
  /// board feet; a raised token (2106ft³) converts with its power to any
  /// length key instead, as the prototype does.
  UnitKeyOutcome press({
    required List<Token> tokens,
    required Quantity value,
    required Unit key,
    bool holdsLengthOnly = false,
    TypedDecimals typed = TypedDecimals.none,
  }) {
    if (tokens.isEmpty) {
      return const UnitKeyRefused(UnitKeyRefusal.cannotConvert);
    }
    final isLengthKey = key.dimension == Dimension.length;
    final single = tokens.length == 1 ? tokens.first : null;
    if (single != null &&
        isLengthKey &&
        _raisesRatherThanRespells(single, value, key)) {
      return _raise(single, value, key, holdsLengthOnly: holdsLengthOnly);
    }
    if (single != null && single.power > 1 && isLengthKey) {
      if (value is Area) return _convert(value.spelledIn(key), typed);
      if (value is Volume) return _convert(value.spelledIn(key), typed);
    }
    if (value is Area &&
        key != value.unit &&
        (isLengthKey || key == Unit.acre)) {
      return _convert(value.spelledIn(key), typed);
    }
    if (isLengthKey && value is Length) {
      final converted = value.spelledIn(_footInchOrKey(value, key, tokens));
      return _readsInDecimalInches(converted, tokens)
          ? UnitKeyConverted(converted, _decimalInches(converted, typed))
          : _convert(converted, typed);
    }
    if (value is Volume && _isCubedOrBoardFootKey(key) && key != value.unit) {
      return _convert(value.spelledIn(key), typed);
    }
    if (value is Weight &&
        key.dimension == Dimension.weight &&
        key != value.unit) {
      return _convert(value.spelledIn(key), typed);
    }
    if (key == tokens.last.unit) {
      return const UnitKeyRefused(UnitKeyRefusal.alreadyInUnit);
    }
    return const UnitKeyRefused(UnitKeyRefusal.cannotConvert);
  }

  bool _raisesRatherThanRespells(Token token, Quantity value, Unit key) {
    if (token.unit != key || token.denominator != null) return false;
    if (key == Unit.foot && token.power == 1) {
      return !token.digits.contains('.') && _isWholeFeet(value);
    }
    return true;
  }

  bool _isWholeFeet(Quantity value) =>
      value is! Length || (value.inches / Unit.foot.inchesPer).isWhole;

  UnitKeyOutcome _raise(
    Token token,
    Quantity value,
    Unit key, {
    required bool holdsLengthOnly,
  }) {
    if (token.power == 3) {
      final alternative = key == Unit.foot ? Unit.yard : Unit.foot;
      return UnitKeyRefused(
        UnitKeyRefusal.stopsAtCubic,
        alternative: value is Volume ? value.spelledIn(alternative) : null,
      );
    }
    if (holdsLengthOnly) {
      return const UnitKeyRefused(UnitKeyRefusal.keepsLength);
    }
    final quantity = _raisedFrom(value, key);
    if (quantity == null) {
      return const UnitKeyRefused(UnitKeyRefusal.cannotConvert);
    }
    return UnitKeyRaised(quantity, [
      if (_readsExactly(token, value, key))
        token.copyWith(power: token.power + 1)
      else
        ...formatter.tokens(quantity),
    ]);
  }

  bool _readsExactly(Token token, Quantity value, Unit key) {
    final amount = switch (value) {
      Length() => value.amountIn(key),
      Area(:final squareTicks) =>
        squareTicks / key.ticksPerUnit / key.ticksPerUnit,
      _ => token.value,
    };
    return DecimalNumberFormatter.clean(amount) ==
        DecimalNumberFormatter.clean(token.value);
  }

  static const int _inchesPerFoot = Length.ticksPerFoot ~/ Length.ticksPerInch;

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

  Unit _footInchOrKey(Length value, Unit key, List<Token> tokens) {
    final wasCompound =
        tokens.length > 1 && tokens.any((token) => token.unit == Unit.foot);
    final magnitude = value.inches.numerator < 0 ? -value.inches : value.inches;
    final isAFootOrMore = magnitude.floor() >= _inchesPerFoot;
    if (key == Unit.foot && !wasCompound && isAFootOrMore) {
      return Unit.footInch;
    }
    return key;
  }

  bool _isCubedOrBoardFootKey(Unit key) =>
      key == Unit.foot ||
      key == Unit.yard ||
      key == Unit.metre ||
      key == Unit.boardFoot;

  bool _readsInDecimalInches(Length converted, List<Token> tokens) {
    if (converted.unit != Unit.inch) return false;
    final wasInInches = tokens.every((token) => token.unit == Unit.inch);
    return wasInInches ||
        formatter.lengthAsWritten(converted).inches.numerator == 0;
  }

  List<Token> _decimalInches(Length value, TypedDecimals typed) {
    final inches = value.amountIn(Unit.inch);
    final decimals = typed.countIn(Unit.inch);
    if (_numbers.round(
          inches,
          DecimalRules.decimalInches,
          typedDecimals: decimals,
        ) ==
        0) {
      return formatter.tokens(value);
    }
    return [
      Token.converted(
        digits: _numbers.write(
          inches,
          DecimalRules.decimalInches,
          typedDecimals: decimals,
        ),
        unit: Unit.inch,
      ),
    ];
  }

  UnitKeyConverted _convert(Quantity value, TypedDecimals typed) =>
      UnitKeyConverted(value, _writtenTokens(value, typed));

  List<Token> _writtenTokens(Quantity value, TypedDecimals typed) {
    try {
      return formatter.tokens(value, typed: typed);
    } on RangeError {
      return const [];
    }
  }

  /// The step a raise took, taken back: [value], an area or a volume in a
  /// length unit, with one power less and as many of its unit as before. So
  /// 36ft³ written as 1.333yd³ is 12ft² written as 1.333yd² again. `null`
  /// for a value no unit key raises, and for an area whose length would pass
  /// [Length.maxTicks].
  Quantity? lowered(Quantity value) {
    switch (value) {
      case Volume(:final cubicFeet, :final unit, :final exactCubicFeet):
        final ticksPerUnit = unit.ticksPerUnit;
        final feetPerUnit = ticksPerUnit / Length.ticksPerFoot;
        return Area(
          cubicFeet /
              feetPerUnit /
              feetPerUnit /
              feetPerUnit *
              ticksPerUnit *
              ticksPerUnit,
          unit: unit,
          exactSquareInches: _exactProduct(
            exactCubicFeet,
            const Rational(_cubicInchesPerCubicFoot) / unit.inchesPer,
          ),
        );
      case Area(:final squareTicks, :final unit, :final exactSquareInches):
        final ticks = squareTicks / unit.ticksPerUnit;
        if (ticks.abs() > Length.maxTicks) return null;
        final exactInches = _exactProduct(
          exactSquareInches,
          const Rational(1) / unit.inchesPer,
        );
        return exactInches == null
            ? Length.computed(ticks, unit: unit, isWorkedOut: false)
            : Length.exact(exactInches, unit: unit);
      case Length() || Weight() || Angle() || Scalar() || Money():
        return null;
    }
  }

  @override
  List<Object?> get props => [preferences];
}
