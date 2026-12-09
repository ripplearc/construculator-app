import 'dart:math' as math;

import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/rational.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';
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
/// Rounding follows the prototype, so a value on a boundary lands where the
/// prototype lands: volumes, angles, scalars at or above 0.1, acres and
/// stored sizes are first pre-rounded with JavaScript's
/// `Math.round(v * 10^d) / 10^d` for their d decimals, whose half rounds
/// toward +∞ (-2.5 is -2); every number is then written as en-US
/// `toLocaleString` writes it: at most the allowed decimals, no trailing
/// zeros, rounded half away from zero on the shortest decimal spelling of
/// the double (which is what ICU rounds, and why 1.005 reads 1.01 there
/// while `toStringAsFixed` would say 1.00). A scalar below
/// 0.1 keeps two significant digits instead of two decimals, because two
/// decimals there hide up to a third of the value (0.0129 → 0.01) or erase a
/// nonzero answer (rule 4.15: 1 ÷ 78 reads 0.013).
///
/// An inch remainder is rounded to the nearest step of the fractional
/// resolution and reduced (8/16 reads 1/2); a remainder that rounds up to a
/// whole inch carries instead of reading 16/16, and the sign is written once,
/// in front (-8-3/4in). The feet of a compound are never grouped, as the
/// prototype writes them raw ("4368ft 0in"). The feet, the whole inches and
/// the fraction step are split off the exact inches with whole-number and
/// double arithmetic, never a [Rational] product or quotient, so a fraction
/// whose denominator is near 2⁵³ (65085/555951ft + 81712/3171mm ÷ 48011)
/// renders instead of throwing [RationalOverflow]. A volume speaks the unit the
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
/// ("Under 1/16in/12in", "Under 0.1%"); a true zero still reads 0ft 0in,
/// 0lbs or 0in/12in, and the exact value stays stored.
///
/// A number the formatter cannot write is refused, never written off: NaN,
/// an infinity, or a value whose digits, once scaled to the decimals it
/// keeps, reach [largestExactInteger], past which a double no longer tells
/// two whole numbers apart (99,999,999,999 × 99,999,999,999 used to read
/// 92,233,720,368,547,760, the int a clamped floor lands on). Every writing
/// path throws a [RangeError] carrying [tooLargeToDisplay] for one. Every
/// place that makes an answer asks [isTooLarge] first and shows "Too large"
/// instead — the chain ([ChainEvaluator], its first value included), a trig
/// key ([Tape.pressTrigKey]) and the operator that would seal a trig chip's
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

  /// Decimals of a pitch written as a grade (Section 8: 133.3%); the rise
  /// per 12in of run is a fraction of an inch instead.
  static const int pitchDecimals = 1;

  /// A grade is a ratio in hundredths: a rise of 0.07 per unit of run is 7%.
  static const int percent = 100;

  /// Decimals an area in acres keeps: 0.3673acre.
  static const int acreDecimals = 4;

  /// Decimals a stored size keeps under Imperial: 47.24in.
  static const int storedInchDecimals = 2;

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
  static const String belowZero = 'Below zero';

  /// The first whole number a double no longer holds exactly, 2⁵³. A number
  /// whose written digits would reach it is refused rather than written off
  /// by one; [Length.maxTicks] is the same bound on a length's ticks.
  static const double largestExactInteger = 9007199254740992;

  /// The message of the [RangeError] a value the formatter cannot write
  /// carries: NaN, an infinity, or a number at or above [largestExactInteger]
  /// once scaled to its decimals.
  static const String tooLargeToDisplay = 'too large to display';

  /// The settings this formatter renders by.
  final CalculatorPreferences preferences;

  const QuantityFormatter({this.preferences = CalculatorPreferences.defaults});

  /// The text of a computed or converted value.
  ///
  /// [groupThousands] is on for results (16,000ft²) and off where the tape
  /// echoes an entry.
  String format(Quantity value, {bool groupThousands = true}) =>
      switch (value) {
        Length() => _length(value, groupThousands),
        Area() => _area(value, groupThousands),
        Volume() => _volume(value, groupThousands),
        Weight() => _weight(value, groupThousands),
        Angle() => _angle(value, groupThousands),
        Scalar(:final decimals?, padsDecimals: true) => _paddedNumber(
          value.value,
          decimals,
          groupThousands,
        ),
        Scalar(:final decimals?) => _jsRoundedNumber(
          value.value,
          decimals,
          groupThousands,
        ),
        Scalar() => _scalar(value.value, groupThousands),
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

  /// Whether [value] shows a number above [Quantity.largestShown] in the unit
  /// it is written in, so that the chain refuses it as "Too large" (Section
  /// 5): 9,999,999 × 9,999,999 is, and so is 20,000,000ft, where
  /// 19,999,999.99ft is not. The unit never changes by itself to make room.
  ///
  /// The number decided on is the one this formatter writes, as the
  /// prototype's `shownMagnitude` reads it: 19,999,999.6mm writes
  /// 20,000,000mm and is too large, 19,999,999ft 11.95in writes
  /// 19999999ft 11-15/16in and is not, and 19,999,999.98 + 0.01, a hair
  /// above the limit in binary, writes 19,999,999.99. A value of
  /// 20,000,000 or more in its unit is too large before it is written. A
  /// value whose written number is past [largestExactInteger] though the
  /// value itself is not, a pitch a hair under 90° whose rise in 12in or
  /// grade is, is too large by the same token: the refusal the writing
  /// path raises answers true here.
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
  };

  /// A stored size (a sheet, a masonry piece, a footing cross-section) the
  /// way the trade quotes it: inches under Imperial (48 × 96), whole
  /// millimetres under Metric (1200 × 2400), never grouped, and pre-rounded
  /// with `Math.round` as the prototype's `fmtSizeLen` does.
  String formatStoredLength(Length value) {
    final inches = value.inches.toDouble();
    return switch (preferences.system) {
      MeasurementSystem.imperial =>
        '${_jsRoundedNumber(inches, storedInchDecimals, false)}${Unit.inch.suffix}',
      MeasurementSystem.metric =>
        '${_jsRoundedNumber(inches * millimetresPerInch, 0, false)}'
            '${Unit.millimetre.suffix}',
    };
  }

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
    return '${_localeNumber(poundsPerCubicYard * factor, decimals, true)}$suffix';
  }

  String _length(Length value, bool group) => switch (value.unit) {
    Unit.inch => _wholeInchesAndFraction(value.inches, group),
    Unit.footInch => _feetAndInches(value.inches),
    Unit.metre => _decimalLength(
      value,
      preferences.metreDisplay.decimals,
      group,
    ),
    Unit.millimetre => _decimalLength(value, 0, group),
    _ => _decimalLength(value, resultDecimals, group),
  };

  String _decimalLength(Length value, int decimals, bool group) {
    final amount = value.amountIn(value.unit);
    return _numberOrUnder(
      _localeNumber(amount, decimals, group),
      amount,
      decimals,
      value.unit.suffix,
    );
  }

  String _wholeInchesAndFraction(Rational inches, bool group) {
    final negative = inches.numerator < 0;
    final magnitude = negative ? -inches : inches;
    var whole = magnitude.floor();
    final fraction = _fractionOfInch(magnitude - Rational(whole));
    whole += fraction.carry;
    if (whole == 0 && fraction.text.isEmpty && magnitude.numerator != 0) {
      return _underOneStep(negative: negative);
    }
    final text = whole == 0 && fraction.text.isNotEmpty
        ? '${fraction.text.substring(1)}${Unit.inch.suffix}'
        : '${_localeNumber(whole.toDouble(), 0, group)}'
              '${fraction.text}${Unit.inch.suffix}';
    return negative ? '-$text' : text;
  }

  String _feetAndInches(Rational inches) {
    final negative = inches.numerator < 0;
    final magnitude = negative ? -inches : inches;
    var feet = magnitude.floor() ~/ _inchesPerFoot;
    final remainder = magnitude - Rational(feet * _inchesPerFoot);
    var wholeInches = remainder.floor();
    final fraction = _fractionOfInch(remainder - Rational(wholeInches));
    wholeInches += fraction.carry;
    if (wholeInches == 12) {
      feet += 1;
      wholeInches = 0;
    }
    if (feet == 0 &&
        wholeInches == 0 &&
        fraction.text.isEmpty &&
        magnitude.numerator != 0) {
      return _underOneStep(negative: negative);
    }
    final text = '${feet}ft $wholeInches${fraction.text}in';
    return negative ? '-$text' : text;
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

  ({String text, int carry}) _fractionOfInch(Rational remainderInches) {
    final steps = preferences.fractionResolution.denominator;
    // Whole-number and double steps only: a Rational product or quotient
    // reduces and checks its size, and a denominator near 2⁵³ would
    // overflow it where the number itself is small.
    var numerator = _jsMathRound(
      remainderInches.numerator * steps / remainderInches.denominator,
    );
    if (numerator == 0) return (text: '', carry: 0);
    if (numerator == steps) return (text: '', carry: 1);
    var denominator = steps;
    while (numerator.isEven) {
      numerator ~/= 2;
      denominator ~/= 2;
    }
    return (text: '-$numerator/$denominator', carry: 0);
  }

  String _area(Area value, bool group) {
    final inUnit = _areaInUnit(value);
    if (value.unit == Unit.acre) {
      return _numberOrUnder(
        _jsRoundedNumber(inUnit, acreDecimals, group),
        inUnit,
        acreDecimals,
        Unit.acre.suffix,
      );
    }
    return _numberOrUnder(
      _localeNumber(inUnit, resultDecimals, group),
      inUnit,
      resultDecimals,
      '${value.unit.suffix}²',
    );
  }

  double _areaInUnit(Area value) {
    if (value.unit == Unit.acre) {
      return value.squareFeet / Area.squareFeetPerAcre;
    }
    final ticksPerUnit = value.unit.ticksPerUnit;
    return value.squareTicks / ticksPerUnit / ticksPerUnit;
  }

  String _volume(Volume value, bool group) {
    final inUnit = _volumeInUnit(value);
    return _numberOrUnder(
      _jsRoundedNumber(inUnit, resultDecimals, group),
      inUnit,
      resultDecimals,
      value.unit == Unit.boardFoot
          ? Unit.boardFoot.suffix
          : '${value.unit.suffix}³',
    );
  }

  double _volumeInUnit(Volume value) {
    if (value.unit == Unit.boardFoot) return value.boardFeet;
    final feetPerUnit = Length.ticksPerFoot / value.unit.ticksPerUnit;
    return value.cubicFeet * feetPerUnit * feetPerUnit * feetPerUnit;
  }

  double _weightInUnit(Weight value) =>
      value.hundredthsOfPound /
      value.unit.hundredthsOfPoundPer(poundsPerTon: preferences.poundsPerTon);

  String _weight(Weight value, bool group) {
    final inUnit = _weightInUnit(value);
    return _numberOrUnder(
      _localeNumber(inUnit, resultDecimals, group),
      inUnit,
      resultDecimals,
      switch (value.unit) {
        Unit.ton => ' ${Unit.ton.suffix}',
        _ => value.unit.suffix,
      },
      stepSuffix: value.unit == Unit.ton ? ' ${Unit.ton.suffix}s' : null,
    );
  }

  String _angle(Angle value, bool group) => switch (value.spelling) {
    AngleSpelling.degrees =>
      '${_jsRoundedNumber(value.degrees, resultDecimals, group)}°',
    AngleSpelling.degreesMinutesSeconds => _degreesMinutesSeconds(
      value.degrees,
      group,
    ),
    AngleSpelling.risePerFoot => _risePerFoot(
      _rise(value) * Angle.inchesPerFootOfRun,
      group,
    ),
    AngleSpelling.grade => _grade(_rise(value) * percent, group),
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

  String _grade(double grade, bool group) => _numberOrUnder(
    _jsRoundedNumber(grade, pitchDecimals, group),
    grade,
    pitchDecimals,
    '%',
  );

  double _rise(Angle value) => math.tan(value.degrees * math.pi / 180);

  String _riseInInches(double inches, bool group) {
    final ticks = _writable(inches.abs()) * Length.ticksPerInch;
    var whole = ticks ~/ Length.ticksPerInch;
    final fraction = _fractionOfInch(
      Length.computed(ticks % Length.ticksPerInch, unit: Unit.inch).inches,
    );
    whole += fraction.carry;
    final sign = inches < 0 ? '-' : '';
    if (whole == 0 && fraction.text.isNotEmpty) {
      return '$sign${fraction.text.substring(1)}';
    }
    return '$sign${_localeNumber(whole.toDouble(), 0, group)}${fraction.text}';
  }

  /// An angle in decimal degrees to [decimals] places, ungrouped, for the
  /// angle drawer (rule 4.16): 0.000573° to 3 decimals is 0.001°, and
  /// 89.99993° to 4 is 89.9999°. The display keeps [resultDecimals].
  String formatDegrees(Angle angle, {required int decimals}) =>
      '${_jsRoundedNumber(angle.degrees, decimals, false)}°';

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
    final totalUnits = _writable(
      (degrees.abs() * secondsPerDegree * scale + 0.5).floorToDouble(),
    );
    final unitsPerDegree = secondsPerDegree * scale;
    final rest = totalUnits % unitsPerDegree;
    final wholeDegrees = (totalUnits - rest) / unitsPerDegree;
    final unitsPerMinute = secondsPerMinute * scale;
    final secondUnits = rest % unitsPerMinute;
    final minutes = ((rest - secondUnits) / unitsPerMinute).round();
    final seconds = _secondsText(secondUnits, scale, secondsDecimals);
    final sign = degrees < 0 && totalUnits > 0 ? '-' : '';
    return '$sign${_localeNumber(wholeDegrees, 0, group)}°'
        "${_twoDigits(minutes)}'$seconds\"";
  }

  String _secondsText(double units, double scale, int decimals) {
    final whole = (units / scale).floor();
    if (decimals == 0) return _twoDigits(whole);
    final fraction = (units - whole * scale).round().toString();
    return '${_twoDigits(whole)}.${fraction.padLeft(decimals, '0')}';
  }

  String _twoDigits(int value) => value.toString().padLeft(2, '0');

  String _scalar(double value, bool group) {
    if (value == 0) return '0';
    if (_writable(value).abs() >= 0.1) {
      return _jsRoundedNumber(value, resultDecimals, group);
    }
    return double.parse(value.toStringAsPrecision(2)).toString();
  }

  String _paddedNumber(double value, int decimals, bool group) {
    final text = _jsRoundedNumber(value, decimals, group);
    final point = text.indexOf('.');
    final shown = point == -1 ? 0 : text.length - point - 1;
    return '${point == -1 ? '$text.' : text}${'0' * (decimals - shown)}';
  }

  String _jsRoundedNumber(double value, int decimals, bool group) {
    final scale = math.pow(10, decimals).toDouble();
    return _localeNumber(_jsMathRound(value * scale) / scale, decimals, group);
  }

  String _localeNumber(double value, int decimals, bool group) {
    final negative = value < 0;
    var text = _roundDecimalText(_writable(value).abs(), decimals);
    if (group) text = _grouped(text);
    return negative && text != '0' ? '-$text' : text;
  }

  String _roundDecimalText(double value, int decimals) {
    var text = value.toString();
    if (text.contains('e')) text = value.toStringAsFixed(decimals);
    final point = text.indexOf('.');
    if (point == -1) return text;
    final whole = text.substring(0, point);
    final fraction = text.substring(point + 1);
    if (fraction.length <= decimals) {
      return _trimFraction('$whole.$fraction');
    }
    final kept = '$whole${fraction.substring(0, decimals)}';
    final roundUp = fraction.codeUnitAt(decimals) >= '5'.codeUnitAt(0);
    final digits = roundUp ? _incrementDigits(kept) : kept;
    if (decimals == 0) return digits;
    final split = digits.length - decimals;
    return _trimFraction(
      '${digits.substring(0, split)}.${digits.substring(split)}',
    );
  }

  String _incrementDigits(String digits) {
    final units = digits.codeUnits.toList();
    var index = units.length - 1;
    while (index >= 0) {
      if (units[index] == '9'.codeUnitAt(0)) {
        units[index] = '0'.codeUnitAt(0);
        index -= 1;
      } else {
        units[index] += 1;
        return String.fromCharCodes(units);
      }
    }
    return '1${String.fromCharCodes(units)}';
  }

  String _trimFraction(String text) =>
      text.contains('.') ? text.replaceFirst(RegExp(r'\.?0+$'), '') : text;

  String _grouped(String text) {
    final point = text.indexOf('.');
    final whole = point == -1 ? text : text.substring(0, point);
    final rest = point == -1 ? '' : text.substring(point);
    final buffer = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) buffer.write(',');
      buffer.write(whole[i]);
    }
    return '$buffer$rest';
  }

  int _jsMathRound(double value) {
    final exact = _writable(value);
    if (_isAlreadyWhole(exact)) return exact.toInt();
    return (exact + 0.5).floor();
  }

  static bool _isAlreadyWhole(double value) =>
      value.abs() >= _firstWholeOnlyDouble;

  static const double _firstWholeOnlyDouble = 4503599627370496;

  double _writable(double value) {
    if (_isNaNOrPastTheLastExactInteger(value)) {
      throw RangeError.value(value, 'value', tooLargeToDisplay);
    }
    return value;
  }

  static bool _isNaNOrPastTheLastExactInteger(double value) =>
      !(value.abs() < largestExactInteger);

  @override
  List<Object?> get props => [preferences];
}
