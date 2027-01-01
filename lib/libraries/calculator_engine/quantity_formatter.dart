import 'dart:math' as math;

import 'package:construculator/libraries/calculator_engine/cost.dart';
import 'package:construculator/libraries/calculator_engine/decimal_number_formatter.dart';
import 'package:construculator/libraries/calculator_engine/larger_unit_move.dart';
import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/models/dimension.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/rational.dart';
import 'package:construculator/libraries/calculator_engine/models/token.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';
import 'package:construculator/libraries/calculator_engine/trades.dart';
import 'package:equatable/equatable.dart';

/// Turns a quantity into the text on screen, following UX Design Doc
/// Section 6 ("Display settings", "Rounding at display") and the settings
/// that exist (Appendix C). The port of the prototype's `fmt*` functions.
///
/// Nothing is rounded until it is displayed, and a setting changes the text,
/// never the value (rule 4.14): the same [Length] renders as 3-5/16in at
/// 1/16 and 3-1/2in at 1/2, and a bare fraction of an inch reads 1/2in,
/// never 0-1/2in (Section 6; decision tree row 110). Results show a
/// thousands separator; entries and stored sizes do not, so [format] takes
/// a `groupThousands` switch and [formatStoredLength] never groups.
///
/// Every decimal number is written by [DecimalNumberFormatter] with the
/// [DecimalRules] of its kind, so a value is cleaned of float noise first
/// and a tie rounds away from zero in every kind: 1.005yd³ and 1.005ft²
/// both read 1.01 (number display rules of 17 December 2026, rules B1, B4
/// and B5). A bare number below 0.1 keeps two significant digits instead of
/// two decimals, because two decimals there hide up to a third of the value
/// (0.0129 → 0.01) or erase a nonzero answer (rule 4.15: 1 ÷ 78 reads
/// 0.013).
///
/// An inch remainder is rounded to the nearest step of the fractional
/// resolution and reduced (8/16 reads 1/2); a remainder that rounds up to a
/// whole inch carries instead of reading 16/16, and the sign is written once,
/// in front (-8-3/4in). The feet of a compound are never grouped, as the
/// prototype writes them raw ("4368ft 0in"). The feet, the whole inches and
/// the fraction step are split off the exact inches with whole-number
/// arithmetic, never a [Rational] product or quotient, so a fraction
/// whose denominator is near 2⁵³ (3in ÷ SIN 37.1) renders instead of
/// throwing [RationalOverflow]. A volume speaks the unit the
/// question was asked in (500bf ÷ 4 reads 125bf, not 10.42ft³), and tons take
/// a space before the word ("0.04 ton") where lbs and kg do not.
///
/// An angle reads in decimal degrees (27.55°) or, re-spelled, the way a
/// survey sheet writes it (Section 6, "Rounding at display"; scenario
/// S107): the whole seconds nearest the exact angle, degrees unpadded,
/// minutes and seconds always present and padded to two digits, 30°30'00"
/// (owner decision of 18 October 2026, which departs from the prototype's
/// `degToDMS` and its 30°30'). A negative angle takes a hyphen in both
/// spellings, -38.5° and -38°30'00", the sign every other quantity takes,
/// and a value that rounds to zero reads 0°00'00", never -0°00'00".
///
/// A real value smaller than the rounding is written in words, never as
/// zero, because a zero says two lengths match when they do not (owner
/// decision of 4 October 2026): 5ft 1/64in − 5ft reads "Under 1/16in" at the
/// 1/16 resolution, 5ft − 5ft 1/64in "Below zero", and 1/8in ×
/// 1/8in "Under 0.01ft²". The step is the smallest one the value's unit and
/// setting show, so lengths, areas, volumes and weights (owner decision of
/// 27 October 2026: 5lbs − 4.999lbs reads "Under 0.01lbs", in tons "Under
/// 0.01 tons", row 590) in every unit read alike, and so does a pitch
/// ("Under 1/16in/12in", "Under 0.1%"). A length in metres below one
/// millimetre reads "Under 1mm" (10m × 1 − 9.9999999m). A true zero still
/// reads 0ft 0in, 0lbs or 0in/12in, and the exact value stays stored.
///
/// A number the formatter cannot write is refused, never written off: NaN,
/// an infinity, or a value that reaches [largestExactInteger], from which a
/// double no longer tells two whole numbers apart. Every writing path throws
/// a [RangeError] carrying [tooLargeToDisplay] for one, but for a sum of
/// money, whose short form writes one of any size. Every place that makes an
/// answer asks [isTooLarge] first and shows "Too large" instead — the chain
/// ([ChainEvaluator], its first value included), a trig key
/// ([Tape.pressTrigKey]) and the operator that would seal a trig chip's
/// answer into a chain ([Tape.pressOperator]; = reaches the chain's first
/// value check), the Pitch key and the pill that re-spells its answer
/// ([Tape.pressFunctionKey], [Tape.cyclePitchSpelling]), a unit key on a
/// result ([Tape.pressUnit]) and the rules' answers
/// ([DeterministicRules.answersFor]) — so the error marks a caller that
/// skipped the gate.
///
/// The formatter is a value over its preferences: a bloc keeps one per
/// preference state and two formatters with equal preferences render every
/// quantity alike.
class QuantityFormatter extends Equatable {
  /// Decimals a computed result keeps: 410.67ft², 7.33yd, 0.04 ton.
  static const int resultDecimals = 2;

  /// A grade is a ratio in hundredths: a rise of 0.07 per unit of run is 7%.
  static const int percent = 100;

  /// Decimals a stored size keeps under Imperial: 47.24in.
  static const int storedInchDecimals = 2;

  /// The largest sum written in full; above it a cost takes the short form
  /// of decision tree row 473, since money has no larger unit to move to.
  static const double moneyLimit = 19999999.99;

  static const int _centsPerDollar = 100;

  static const int _dollarsPerMillion = 1000000;

  static const int _millionsPerBillion = 1000;

  /// Millimetres in one inch, for stored sizes under Metric.
  static const double millimetresPerInch = 25.4;

  /// Seconds of arc in one degree.
  static const int secondsPerDegree = 3600;

  /// Seconds of arc in one minute.
  static const int secondsPerMinute = 60;

  /// The words before the smallest step a real value smaller than the
  /// rounding reads as: "Under 1/16in".
  static const String under = 'Under';

  /// The words a real negative value smaller than the rounding reads as, in
  /// place of a number (Section 6: never 0ft 0in and never -0ft 0in).
  /// A sum of money below zero that rounds to no cent reads it too, never
  /// \$0.00 and never "-<\$0.01" (decision tree row 678).
  static const String belowZero = 'Below zero';

  /// The first whole number a double no longer holds exactly, 2⁵³. A number
  /// that reaches it is refused rather than written; [Length.maxTicks] is the
  /// same bound on a length's ticks.
  static const double largestExactInteger = 9007199254740992;

  /// The message of the [RangeError] a value the formatter cannot write
  /// carries: NaN, an infinity, or a number at or above
  /// [largestExactInteger].
  static const String tooLargeToDisplay = 'too large to display';

  /// The settings this formatter renders by.
  final CalculatorPreferences preferences;

  static const DecimalNumberFormatter _numbers = _GuardedNumberFormatter();

  static const DecimalNumberFormatter _sums = DecimalNumberFormatter();

  const QuantityFormatter({this.preferences = CalculatorPreferences.defaults});

  /// The text of a computed or converted value.
  ///
  /// [groupThousands] is on for results (16,000ft²) and off where the tape
  /// echoes an entry.
  ///
  /// [typedDecimals] is the largest count of decimals typed in the chain the
  /// value comes from, and [homeUnit] the unit the value first appeared in.
  /// The text shows at least that many decimals while the value is read in
  /// its home unit, and none of them in another: 3.375yd³ typed as such
  /// reads 3.375yd³, 91.13ft³ after the Feet key, and 3.375yd³ again after
  /// Yards. A bare number and an angle have no unit, so [homeUnit] stays
  /// out for them. A fraction of an inch, a D:M:S angle and a [Scalar] with
  /// decimals of its own never take typed decimals.
  String format(
    Quantity value, {
    bool groupThousands = true,
    int typedDecimals = 0,
    Unit? homeUnit,
  }) {
    final typed = _unitOf(value) == homeUnit ? typedDecimals : 0;
    return switch (value) {
      Length() => _length(value, groupThousands, typed),
      Area() => _area(value, groupThousands, typed),
      Volume() => _volume(value, groupThousands, typed),
      Weight() => _weight(value, groupThousands, typed),
      Angle() => _angle(value, groupThousands, typed),
      Scalar(:final decimals, :final padsDecimals) => _numbers.write(
        value.value,
        decimals == null
            ? DecimalRules.plain
            : DecimalRules.fixed(
                decimals,
                keptZeros: padsDecimals ? decimals : 0,
              ),
        typedDecimals: typed,
        groupThousands: groupThousands,
      ),
      Money() => _money(value, groupThousands),
    };
  }

  Unit? _unitOf(Quantity value) => switch (value) {
    Length(:final unit) ||
    Area(:final unit) ||
    Volume(:final unit) ||
    Weight(:final unit) => unit,
    Angle() || Scalar() || Money() => null,
  };

  /// The length [format] writes, as a length: [value] rounded to the last
  /// step the screen shows in its own unit — the fractional resolution in
  /// inches and in feet and inches, the metre decimals of the setting,
  /// whole millimetres, and two decimals in feet, yards and centimetres.
  /// At 1/16, 80ft 0-1/64in is 80ft 0in; at 0.00, 24.0001m is 24m. A rule
  /// that counts over a length counts this one, so the count follows what
  /// the user reads (Section 9, "Fence": counts use the length on screen).
  /// A length kept too finely to divide into steps exactly is returned as
  /// it is.
  Length lengthAsWritten(Length value) {
    final unit = value.unit;
    final step = switch (unit) {
      Unit.inch ||
      Unit.footInch => Rational(1, preferences.fractionResolution.denominator),
      Unit.metre => _decimalStep(unit, preferences.metreDisplay.decimals),
      Unit.millimetre => unit.inchesPer,
      _ => _decimalStep(unit, resultDecimals),
    };
    try {
      final steps = value.inches / step;
      final negative = steps.numerator < 0;
      final nearest = (negative ? -steps : steps).round();
      return Length.exact(
        step * Rational(negative ? -nearest : nearest),
        unit: unit,
      );
    } on RationalOverflow {
      return value;
    }
  }

  Rational _decimalStep(Unit unit, int decimals) =>
      unit.inchesPer / Rational(math.pow(10, decimals).toInt());

  /// [value] in the unit an answer lands in: under Imperial a volume in feet
  /// written as [Volume.cubicFeetPerCubicYard] or more is in cubic yards
  /// (decision tree rows 589 Case 4 and 647), and any other value keeps its
  /// unit, unless it would show a number above [Quantity.largestShown] there:
  /// it then moves up to the first larger unit that shows it, so 19999999ft +
  /// 1ft lands as 6,666,666.67yd ([LargerUnitMove]; rows 130, 379 and 424).
  /// The limit of
  /// an answer is judged on it ([isTooLarge]), so 1000ft × 1000ft × 27ft,
  /// which = shows as 1,000,000yd³, is an answer and not Too large; only a
  /// value above the limit in the largest unit of its kind is.
  Quantity asLanded(Quantity value) => _inAUnitThatShowsIt(switch (value) {
    final Volume volume => volume.shownAsAnswerUnder(
      preferences.system,
      writtenCubicFeet: _writtenCubicFeet(volume),
    ),
    _ => value,
  });

  Quantity _inAUnitThatShowsIt(Quantity value) {
    if (!isTooLarge(value)) return value;
    return switch (value.inTheNextLargerUnit) {
      final larger? => _inAUnitThatShowsIt(larger),
      null => value,
    };
  }

  /// [answer] in the unit it had before it moved to a larger one because it is
  /// above the limit there ([asLanded]); an answer that did not move stays as
  /// it is, and so does 1,000,000yd³ made from feet. The user did not pick the
  /// acre of 7000ft × 7000ft, so the next step goes on in ft²: ÷ 10 = reads
  /// 4,900,000ft² (decision tree row 810), and 30,000 m tons made in kg goes
  /// on in kg. A unit the user [picked] is the unit before the move instead:
  /// an area read in yd² that an edit moved to acres goes on in yd².
  Quantity beforeTheMove(Quantity answer, {Unit? picked}) {
    final own = picked == null ? null : _unitFor(answer, picked);
    final before = switch (answer) {
      Length(:final firstMadeIn) => answer.spelledIn(own ?? firstMadeIn),
      Area(:final firstMadeIn) => answer.spelledIn(own ?? firstMadeIn),
      Volume(:final firstShownIn) => answer.spelledIn(own ?? firstShownIn),
      Weight(:final firstMadeIn) => answer.spelledIn(own ?? firstMadeIn),
      Angle() || Scalar() || Money() => answer,
    };
    return isTooLarge(before) ? before : answer;
  }

  double _writtenCubicFeet(Volume volume) =>
      volume.cubicFeet.abs() < _firstWholeNumberPastTheLimit
      ? double.parse(_volumeNumber(volume.spelledIn(Unit.foot), false))
      : volume.cubicFeet;

  static Unit? _unitFor(Quantity answer, Unit picked) =>
      switch ((answer, picked.dimension)) {
        (Length(), Dimension.length) => picked,
        (Area() || Volume(), Dimension.length) =>
          picked == Unit.footInch ? Unit.foot : picked,
        (Area(), Dimension.area) => picked,
        (Volume(), Dimension.volume) => picked,
        (Weight(), Dimension.weight) => picked,
        _ => null,
      };

  /// [value], an answer that has not landed yet, in the unit the page writes
  /// it in: the one it lands in ([asLanded]) once its own would show a
  /// number above [Quantity.largestShown], else its own. The strip reads
  /// 1,000,000yd³ over 1000ft × 1000ft × 27ft, never 27,000,000ft³, and
  /// 480ft³ over 30ft × 4ft × 4ft.
  Quantity asOffered(Quantity value) =>
      isTooLarge(value) ? asLanded(value) : value;

  /// Whether [value] is written as a number other than 0, so the user can
  /// read it: 0.04m and -5/16in are, and a true zero, "Under 1mm" and
  /// "Below zero" are not. A bare number has no smallest step on screen, so
  /// it counts from the last of the six decimals a trig ratio shows. A value
  /// above the limit is far from 0, also where it is too large to write.
  bool isWrittenInFull(Quantity value) {
    if (value case Scalar(value: final number)) {
      return number.abs() >= _lastDecimalOfARatio;
    }
    if (isTooLarge(value)) return true;
    final text = format(value);
    return !text.startsWith(under) &&
        text != underACent &&
        _nonZeroDigit.hasMatch(text);
  }

  static const double _lastDecimalOfARatio = 0.000001;

  static final RegExp _nonZeroDigit = RegExp('[1-9]');

  /// Whether [value] shows a number above [Quantity.largestShown] in the unit
  /// it is written in, so that the chain refuses it as "Too large" (Section
  /// 5): 9,999,999 × 9,999,999 is, and so is 20,000,000ft, where
  /// 19,999,999.99ft is not. An answer moves to a larger unit first
  /// ([asLanded]).
  ///
  /// The number decided on is the one this formatter writes, as the
  /// prototype's `shownMagnitude` reads it: 19,999,999.6mm writes
  /// 20,000,000mm and is too large, 19,999,999ft 11.95in writes
  /// 19999999ft 11-15/16in and is not, and 19,999,999.98 + 0.01, a hair
  /// above the limit in binary, writes 19,999,999.99. A value of
  /// 20,000,000 or more in its unit is too large before it is written, and
  /// so is one that is not a number. A value whose written number is past
  /// [largestExactInteger] though the value itself is not, a pitch a hair
  /// under 90° whose rise in 12in or grade is, is too large by the same
  /// token: the refusal the writing path raises answers true here.
  ///
  /// A sum of money is never too large: above [moneyLimit] it takes the short
  /// form instead, "\$24.6M" (decision tree row 473).
  bool isTooLarge(Quantity value) {
    if (!(_amountShown(value).abs() < _firstWholeNumberPastTheLimit)) {
      return true;
    }
    try {
      return _leadingNumber(format(value)) > Quantity.largestShown;
    } on RangeError {
      return true;
    }
  }

  static const double _firstWholeNumberPastTheLimit = 20000000;

  static final RegExp _shownNumber = RegExp(r'^[−-]?([\d,]+(?:\.\d+)?)');

  static double _leadingNumber(String text) {
    final digits = _shownNumber.firstMatch(text)?.group(1);
    if (digits == null) return 0;
    return double.parse(digits.replaceAll(',', ''));
  }

  double _amountShown(Quantity value) => switch (value) {
    Length(unit: Unit.footInch) => value.amountIn(Unit.foot),
    Length() => value.amountIn(value.unit),
    Area() => _areaInUnit(value),
    Volume() => _volumeInUnit(value),
    Weight() => _weightInUnit(value),
    Angle() => value.degrees,
    Scalar() => value.value,
    Money() => 0,
  };

  /// A stored size (a sheet, a masonry piece, a footing cross-section) the
  /// way the trade quotes it: inches under Imperial (48 × 96) and whole
  /// millimetres under Metric (1200 × 2400), never grouped.
  String formatStoredLength(Length value) {
    final inches = value.inches.toDouble();
    return switch (preferences.system) {
      MeasurementSystem.imperial =>
        '${_numbers.write(inches, const DecimalRules.fixed(storedInchDecimals))}'
            '${Unit.inch.suffix}',
      MeasurementSystem.metric =>
        '${_numbers.write(inches * millimetresPerInch, DecimalRules.whole)}'
            '${Unit.millimetre.suffix}',
    };
  }

  /// A stored piece as the strip and the pill quote it, width first: 48in x
  /// 96in under Imperial, 1200mm x 2400mm under Metric (Section 9, "with
  /// its sheet size"; decision tree row 214), each side as
  /// [formatStoredLength] writes it.
  String formatPieceSize(PieceSize size) =>
      '${formatStoredLength(size.width)} x ${formatStoredLength(size.height)}';

  /// A rate as the Rate pill and the rates list write it: the dollars with
  /// two decimals, or up to four for a price under a cent
  /// ([DecimalRules.rate]), a slash, and what they are per — "$12.30/ft²",
  /// "$14.50/sheet", "$412.00/1,000bf", "$0.004/ft²" (Section 9, "Cost";
  /// decision tree rows 233, 590, 593 and 679). The cost of a price under a
  /// cent is still kept in cents.
  String formatRate(CostRate rate) =>
      '\$${_numbers.write(rate.dollars, DecimalRules.rate, groupThousands: true)}'
      '/${rate.unit.basis}';

  /// A waste factor as the Waste pill writes it: the percent as a plain
  /// number and the sign, "0%", "7%", "12.5%" (rows 233 and 235).
  String formatWaste(double percent) =>
      '${_numbers.write(percent, DecimalRules.plain)}%';

  /// A density stored in lbs/yd³ in the unit the setting chooses.
  String formatDensity(double poundsPerCubicYard) {
    final (factor, decimals, suffix) = switch (preferences.densityUnit) {
      DensityUnit.poundsPerCubicYard => (1.0, 0, 'lbs/yd³'),
      DensityUnit.poundsPerCubicFoot => (1 / 27, 1, 'lbs/ft³'),
      DensityUnit.tonsPerCubicYard => (
        1 / preferences.poundsPerTon,
        2,
        'tons/yd³',
      ),
      DensityUnit.kilogramsPerCubicMetre => (0.593276421, 0, 'kg/m³'),
    };
    final text = _numbers.write(
      poundsPerCubicYard * factor,
      DecimalRules.fixed(decimals),
      groupThousands: true,
    );
    return '$text$suffix';
  }

  String _length(Length value, bool group, int typed) => switch (value.unit) {
    Unit.inch => _wholeInchesAndFraction(value.inches, group),
    Unit.footInch => _feetAndInches(value.inches),
    _ => _decimalLength(value, group, typed),
  };

  String _decimalLength(Length value, bool group, int typed) {
    final amount = value.amountIn(value.unit);
    final number = _decimalLengthNumber(value, group, typed);
    if (value.unit == Unit.metre &&
        number == '0' &&
        amount > 0 &&
        amount < _metresPerMillimetre) {
      return _under('1${Unit.millimetre.suffix}', negative: false);
    }
    return _numberOrUnder(
      number,
      amount,
      _lengthRules(value.unit).decimals,
      value.unit.suffix,
    );
  }

  static const double _metresPerMillimetre = 0.001;

  String _decimalLengthNumber(Length value, bool group, [int typed = 0]) =>
      _numbers.write(
        value.amountIn(value.unit),
        _lengthRules(value.unit),
        typedDecimals: typed,
        groupThousands: group,
      );

  DecimalRules _lengthRules(Unit unit) => switch (unit) {
    Unit.metre => DecimalRules(decimals: preferences.metreDisplay.decimals),
    Unit.millimetre => DecimalRules.millimetres,
    _ => DecimalRules.length,
  };

  String _wholeInchesAndFraction(Rational inches, bool group) {
    final negative = inches.numerator < 0;
    final (:whole, :fraction) = _inchParts(negative ? -inches : inches);
    if (whole == 0 && fraction.text.isEmpty && inches.numerator != 0) {
      return _underOneStep(negative: negative);
    }
    final text = whole == 0 && fraction.text.isNotEmpty
        ? '${fraction.text.substring(1)}${Unit.inch.suffix}'
        : '${_wholeNumber(whole.toDouble(), group)}'
              '${fraction.text}${Unit.inch.suffix}';
    return negative ? '-$text' : text;
  }

  ({int whole, _InchFraction fraction}) _inchParts(Rational magnitude) {
    final whole = magnitude.floor();
    final fraction = _fractionOfInch(magnitude - Rational(whole));
    return (whole: whole + fraction.carry, fraction: fraction);
  }

  String _feetAndInches(Rational inches) {
    final negative = inches.numerator < 0;
    final magnitude = negative ? -inches : inches;
    final (:feet, :wholeInches, :fraction) = _feetInchParts(magnitude);
    if (feet == 0 &&
        wholeInches == 0 &&
        fraction.text.isEmpty &&
        magnitude.numerator != 0) {
      return _underOneStep(negative: negative);
    }
    final text = '${feet}ft $wholeInches${fraction.text}in';
    return negative ? '-$text' : text;
  }

  ({int feet, int wholeInches, _InchFraction fraction}) _feetInchParts(
    Rational magnitude,
  ) {
    final (:whole, :fraction) = _inchParts(magnitude);
    return (
      feet: whole ~/ _inchesPerFoot,
      wholeInches: whole % _inchesPerFoot,
      fraction: fraction,
    );
  }

  String _underOneStep({required bool negative}) => _under(
    '1/${preferences.fractionResolution.denominator}${Unit.inch.suffix}',
    negative: negative,
  );

  String _under(String step, {required bool negative}) =>
      negative ? belowZero : '$under $step';

  String _numberOrUnder(
    String number,
    double amount,
    int decimals,
    String suffix, {
    String? stepSuffix,
  }) {
    if (number != '0' || amount == 0) return '$number$suffix';
    final step = decimals == 0 ? '1' : '0.${'0' * (decimals - 1)}1';
    return _under('$step${stepSuffix ?? suffix}', negative: amount < 0);
  }

  static const int _inchesPerFoot = Length.ticksPerFoot ~/ Length.ticksPerInch;

  _InchFraction _fractionOfInch(Rational remainderInches) {
    final steps = preferences.fractionResolution.denominator;
    // Whole numbers only: a Rational product or quotient reduces and checks
    // its size, and a denominator near 2⁵³ would overflow it where the number
    // itself is small.
    final Rational(numerator: top, denominator: bottom) = remainderInches;
    var numerator = (2 * top * steps + bottom) ~/ (2 * bottom);
    if (numerator == 0) {
      return (text: '', carry: 0, numerator: 0, denominator: 0);
    }
    if (numerator == steps) {
      return (text: '', carry: 1, numerator: 0, denominator: 0);
    }
    var denominator = steps;
    while (numerator.isEven) {
      numerator ~/= 2;
      denominator ~/= 2;
    }
    return (
      text: '-$numerator/$denominator',
      carry: 0,
      numerator: numerator,
      denominator: denominator,
    );
  }

  /// The tokens a conversion chip's value is read by on the tape, written
  /// the way [format] writes the chip, ungrouped: a ft-in reading as
  /// [footInchTokens], inches as whole inches and the fraction of an inch
  /// at the Fractional resolution setting (39-3/8in), every other unit as
  /// the number [format] writes under it, with the unit's power (0.83ft³,
  /// 1777.78yd², 0.91m, 0.03 ton). So a chip accepted from the strip reads
  /// on the tape as it read on the strip, never a respelling of the same
  /// value (Section 1.2; decision tree row 201), where the unit key alone
  /// would read 39.37in or 0.8333ft³ ([QuantitySpeller]). The tokens are
  /// only how the value is read; the caller keeps the exact quantity beside
  /// them (rule 4.15). An angle or a scalar is never offered as a
  /// conversion and has no tokens here.
  List<Token> tokens(Quantity value) => switch (value) {
    Length(unit: Unit.footInch) => footInchTokens(value),
    Length(unit: Unit.inch) => _inchTokens(value.inches),
    Length(:final unit) => [
      Token(digits: _decimalLengthNumber(value, false), unit: unit),
    ],
    Area(:final unit) => [
      Token(
        digits: _areaNumber(value, false),
        unit: unit,
        power: unit == Unit.acre ? 1 : 2,
      ),
    ],
    Volume(:final unit) => [
      Token(
        digits: _volumeNumber(value, false),
        unit: unit,
        power: unit == Unit.boardFoot ? 1 : 3,
      ),
    ],
    Weight(:final unit) => [
      Token(
        digits: _weightNumber(value, false),
        unit: unit,
        unitAfterSpace: unit == Unit.ton,
      ),
    ],
    Angle() || Scalar() || Money() => const [],
  };

  List<Token> _inchTokens(Rational inches) {
    final (:whole, :fraction) = _inchParts(
      inches.numerator < 0 ? -inches : inches,
    );
    return [
      Token(digits: '$whole', unit: Unit.inch),
      if (fraction.denominator != 0)
        Token(
          digits: '${fraction.numerator}',
          denominator: '${fraction.denominator}',
          unit: Unit.inch,
        ),
    ];
  }

  /// The tokens a ft-in reading is typed as, written the way [format] writes
  /// it: whole feet, whole inches and the fraction of an inch at the
  /// Fractional resolution setting, so 1m accepted from the strip reads
  /// 3ft 3-3/8in on its chip as on the strip chip (Section 2.1, "the chip
  /// keeps what was typed"). The tokens are only how the value is read;
  /// the caller keeps the exact quantity beside them (rule 4.15).
  List<Token> footInchTokens(Length value) {
    final magnitude = value.inches.numerator < 0 ? -value.inches : value.inches;
    final (:feet, :wholeInches, :fraction) = _feetInchParts(magnitude);
    return [
      Token(digits: '$feet', unit: Unit.foot),
      Token(digits: '$wholeInches', unit: Unit.inch),
      if (fraction.denominator != 0)
        Token(
          digits: '${fraction.numerator}',
          denominator: '${fraction.denominator}',
          unit: Unit.inch,
        ),
    ];
  }

  String _area(Area value, bool group, int typed) => _numberOrUnder(
    _areaNumber(value, group, typed),
    _areaInUnit(value),
    _areaRules(value.unit).decimals,
    value.unit == Unit.acre ? Unit.acre.suffix : '${value.unit.suffix}²',
  );

  String _areaNumber(Area value, bool group, [int typed = 0]) => _numbers.write(
    _areaInUnit(value),
    _areaRules(value.unit),
    typedDecimals: typed,
    groupThousands: group,
  );

  DecimalRules _areaRules(Unit unit) =>
      unit == Unit.acre ? DecimalRules.acres : DecimalRules.area;

  double _areaInUnit(Area value) {
    if (value.unit == Unit.acre) {
      return value.squareFeet / Area.squareFeetPerAcre;
    }
    final ticksPerUnit = value.unit.ticksPerUnit;
    return value.squareTicks / ticksPerUnit / ticksPerUnit;
  }

  String _volume(Volume value, bool group, int typed) => _numberOrUnder(
    _volumeNumber(value, group, typed),
    _volumeInUnit(value),
    DecimalRules.volume.decimals,
    value.unit == Unit.boardFoot
        ? Unit.boardFoot.suffix
        : '${value.unit.suffix}³',
  );

  String _volumeNumber(Volume value, bool group, [int typed = 0]) =>
      _numbers.write(
        _volumeInUnit(value),
        DecimalRules.volume,
        typedDecimals: typed,
        groupThousands: group,
      );

  double _volumeInUnit(Volume value) {
    if (value.unit == Unit.boardFoot) return value.boardFeet;
    final feetPerUnit = Length.ticksPerFoot / value.unit.ticksPerUnit;
    return value.cubicFeet * feetPerUnit * feetPerUnit * feetPerUnit;
  }

  String _weight(Weight value, bool group, int typed) => _numberOrUnder(
    _weightNumber(value, group, typed),
    _weightInUnit(value),
    DecimalRules.weight.decimals,
    value.unit == Unit.ton ? ' ${Unit.ton.suffix}' : value.unit.suffix,
    stepSuffix: value.unit == Unit.ton ? ' ${Unit.ton.suffix}s' : null,
  );

  String _weightNumber(Weight value, bool group, [int typed = 0]) =>
      _numbers.write(
        _weightInUnit(value),
        DecimalRules.weight,
        typedDecimals: typed,
        groupThousands: group,
      );

  double _weightInUnit(Weight value) =>
      value.hundredthsOfPound /
      value.unit.hundredthsOfPoundPer(poundsPerTon: preferences.poundsPerTon);

  String _money(Money value, bool group) {
    // Money has two decimals always, "$196,800.00" (decision tree row 590),
    // and above the limit the short form of row 473: millions with one
    // decimal, "$24.6M", and from 1,000M billions, "$1.2B", rounded half up.
    // A sum above zero that rounds to no cent reads "<$0.01" (rule 4.15),
    // and one below zero "Below zero" (row 678). The limit and the billions
    // are judged on the rounded amount, so a sum shown as $19,999,999.99
    // stays in full and 999.99M reads $1.0B.
    final dollars = value.cents / _centsPerDollar;
    if (!isShortForm(value)) {
      final text = _dollars(dollars, group);
      if (text != _dollars(0, group)) return text;
      return value.cents > 0
          ? underACent
          : value.cents < 0
          ? belowZero
          : text;
    }
    final millions = dollars / _dollarsPerMillion;
    return _shown(millions.abs(), DecimalRules.shortMoney) < _millionsPerBillion
        ? '${_dollars(millions, group, DecimalRules.shortMoney)}M'
        : '${_dollars(millions / _millionsPerBillion, group, DecimalRules.shortMoney)}B';
  }

  /// What a sum above zero and under half a cent reads: "<\$0.01", never
  /// \$0.00 (rule 4.15; decision tree row 340).
  static const String underACent = '<\$0.01';

  /// Whether [value], rounded to the cent, is above [moneyLimit] and so
  /// takes the short form of decision tree row 473 ("\$24.6M"): a chip
  /// with no rate that cannot be tapped or accepted.
  static bool isShortForm(Money value) =>
      _shown((value.cents / _centsPerDollar).abs(), DecimalRules.money) >
      moneyLimit;

  /// [amount], zero or more, as an area or a weight is written at
  /// [resultDecimals], and read back: 1.015 reads 1.02 though its double is
  /// a hair under.
  static double roundedAsWritten(double amount) =>
      _shown(amount, DecimalRules.area);

  /// [amount], zero or more, as a volume, board feet or a count is written
  /// at [resultDecimals], and read back: the number the screen gives, which
  /// a cost and a weight are made from (rule 4.15).
  static double volumeOrCountAsWritten(double amount) =>
      _shown(amount, DecimalRules.volume);

  /// [amount], zero or more, as an area in acres is written, at the four
  /// decimals of [DecimalRules.acres], and read back.
  static double acresAsWritten(double amount) =>
      _shown(amount, DecimalRules.acres);

  static double _shown(double value, DecimalRules rules) =>
      double.parse(_sums.write(value, rules));

  String _dollars(
    double dollars,
    bool group, [
    DecimalRules rules = DecimalRules.money,
  ]) {
    final text = _sums.write(dollars, rules, groupThousands: group);
    return text.startsWith('-') ? '-\$${text.substring(1)}' : '\$$text';
  }

  String _angle(Angle value, bool group, int typed) => switch (value.spelling) {
    AngleSpelling.degrees =>
      '${_numbers.write(value.degrees, DecimalRules.degrees, typedDecimals: typed, groupThousands: group)}°',
    AngleSpelling.degreesMinutesSeconds => _degreesMinutesSeconds(
      value.degrees,
      group,
    ),
    AngleSpelling.risePerFoot => _risePerFoot(
      _rise(value) * Angle.inchesPerFootOfRun,
      group,
    ),
    AngleSpelling.grade => _grade(_rise(value) * percent, group, typed),
  };

  String _risePerFoot(double inches, bool group) {
    final rise = _riseInInches(inches, group);
    if (!_roundsToZero.hasMatch(rise) || inches == 0) {
      return '${rise}in/$_perFootOfRun';
    }
    final words = _underOneStep(negative: inches < 0);
    return inches < 0 ? words : '$words/$_perFootOfRun';
  }

  static const String _perFootOfRun = '12in';

  static final RegExp _roundsToZero = RegExp(r'^-?0$');

  String _grade(double grade, bool group, int typed) => _numberOrUnder(
    _numbers.write(
      grade,
      DecimalRules.grade,
      typedDecimals: typed,
      groupThousands: group,
    ),
    grade,
    DecimalRules.grade.decimals,
    '%',
  );

  double _rise(Angle value) => math.tan(value.degrees * math.pi / 180);

  String _riseInInches(double inches, bool group) {
    final ticks =
        _GuardedNumberFormatter.writable(inches.abs()) * Length.ticksPerInch;
    var whole = ticks ~/ Length.ticksPerInch;
    final fraction = _fractionOfInch(
      Length.computed(ticks % Length.ticksPerInch, unit: Unit.inch).inches,
    );
    whole += fraction.carry;
    final sign = inches < 0 ? '-' : '';
    if (whole == 0 && fraction.text.isNotEmpty) {
      return '$sign${fraction.text.substring(1)}';
    }
    return '$sign${_wholeNumber(whole.toDouble(), group)}${fraction.text}';
  }

  /// An angle in decimal degrees to [decimals] places, ungrouped, for the
  /// angle drawer (rule 4.16): 0.000573° to 3 decimals is 0.001°, and
  /// 89.99993° to 4 is 89.9999°. The display keeps [DecimalRules.degrees].
  String formatDegrees(Angle angle, {required int decimals}) =>
      '${_numbers.write(angle.degrees, DecimalRules.fixed(decimals))}°';

  /// An angle as degrees, minutes and seconds with the seconds to
  /// [secondsDecimals] places, ungrouped, for the angle drawer (rule 4.16):
  /// 0.00001° to 2 is 0°00'00.04", and 89.99999° to 2 is 89°59'59.96". A
  /// rounding that reaches 60 seconds carries, so 89.99999° to 1 reads
  /// 90°00'00.0".
  String formatDegreesMinutesSeconds(
    Angle angle, {
    required int secondsDecimals,
  }) => _degreesMinutesSeconds(
    angle.degrees,
    false,
    secondsDecimals: secondsDecimals,
  );

  String _degreesMinutesSeconds(
    double degrees,
    bool group, {
    int secondsDecimals = 0,
  }) {
    // The seconds are counted in units of the last decimal, so that a
    // rounding that reaches 60 carries into the minutes.
    final scale = math.pow(10, secondsDecimals).toDouble();
    final cleanUnits = DecimalNumberFormatter.clean(
      _GuardedNumberFormatter.writable(
        degrees.abs() * secondsPerDegree * scale,
      ),
    );
    final totalUnits = (cleanUnits + 0.5).floorToDouble();
    final unitsPerDegree = secondsPerDegree * scale;
    final rest = totalUnits % unitsPerDegree;
    final wholeDegrees = (totalUnits - rest) / unitsPerDegree;
    final unitsPerMinute = secondsPerMinute * scale;
    final secondUnits = rest % unitsPerMinute;
    final minutes = ((rest - secondUnits) / unitsPerMinute).round();
    final seconds = _secondsText(secondUnits, scale, secondsDecimals);
    final sign = degrees < 0 && totalUnits > 0 ? '-' : '';
    return '$sign${_wholeNumber(wholeDegrees, group)}°'
        "${_twoDigits(minutes)}'$seconds\"";
  }

  String _secondsText(double units, double scale, int decimals) {
    final whole = (units / scale).floor();
    if (decimals == 0) return _twoDigits(whole);
    final fraction = (units - whole * scale).round().toString();
    return '${_twoDigits(whole)}.${fraction.padLeft(decimals, '0')}';
  }

  String _twoDigits(int value) => value.toString().padLeft(2, '0');

  String _wholeNumber(double value, bool group) =>
      _numbers.write(value, DecimalRules.whole, groupThousands: group);

  @override
  List<Object?> get props => [preferences];
}

class _GuardedNumberFormatter extends DecimalNumberFormatter {
  const _GuardedNumberFormatter();

  static double writable(double value) {
    if (_isNaNOrPastTheLastExactInteger(value)) {
      throw RangeError.value(
        value,
        'value',
        QuantityFormatter.tooLargeToDisplay,
      );
    }
    return value;
  }

  static bool _isNaNOrPastTheLastExactInteger(double value) =>
      !(value.abs() < QuantityFormatter.largestExactInteger);

  @override
  String write(
    double value,
    DecimalRules rules, {
    int typedDecimals = 0,
    bool groupThousands = false,
  }) => super.write(
    writable(value),
    rules,
    typedDecimals: typedDecimals,
    groupThousands: groupThousands,
  );
}

typedef _InchFraction = ({
  String text,
  int carry,
  int numerator,
  int denominator,
});
