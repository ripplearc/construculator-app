import 'dart:math' as math;

import 'package:construculator/libraries/calculator_engine/models/rational.dart';
import 'package:equatable/equatable.dart';

/// How many decimals the numbers of one kind are written with: one row of
/// the settings table of the number display rules (17 December 2026,
/// part N2). The constants are the table; a kind that is written with a
/// count of decimals of its own takes [DecimalRules.fixed].
class DecimalRules extends Equatable {
  /// The most decimals a small length, area, volume, weight or count gets.
  static const int mostSmallDecimals = 4;

  /// The most decimals an angle in degrees gets, near 0° and near 90°.
  static const int mostDegreeDecimals = 6;

  /// Lengths in feet, yards, centimetres and millimetres: 6.22yd, 1.67mm,
  /// and 0.083ft for 1in.
  static const DecimalRules length = DecimalRules(
    decimals: 2,
    smallDecimals: mostSmallDecimals,
  );

  /// Inches written as a decimal number, which the Inch key makes of a
  /// fraction of an inch: 0.438in for 7/16in, 0.016in for 1/64in.
  static const DecimalRules decimalInches = DecimalRules(
    decimals: 3,
    smallDecimals: mostSmallDecimals,
  );

  /// Areas in square units: 410.67ft², and 0.042ft² for 6in².
  static const DecimalRules area = DecimalRules(
    decimals: 2,
    smallDecimals: mostSmallDecimals,
  );

  /// Areas in acres: 0.3673 acre.
  static const DecimalRules acres = DecimalRules(decimals: 4);

  /// Volumes in cubic units and in board feet: 16.67yd³, and 0.074yd³ for
  /// 2ft³.
  static const DecimalRules volume = DecimalRules(
    decimals: 2,
    smallDecimals: mostSmallDecimals,
  );

  /// Weights: 22.28 ton, and 0.039 ton for 78lbs.
  static const DecimalRules weight = DecimalRules(
    decimals: 2,
    smallDecimals: mostSmallDecimals,
  );

  /// Counts of sheets and pieces, which keep their zeros and never take
  /// typed decimals: 572.00, and 0.031 below a tenth.
  static const DecimalRules count = DecimalRules(
    // TODO: [CA-1639] Say a count below the smallest step in words, "Under
    // 0.0001 sheets" or "Below zero", where it reads 0.00 now.
    // https://ripplearc.youtrack.cloud/issue/CA-1639
    decimals: 2,
    keptZeros: 2,
    smallDecimals: mostSmallDecimals,
    usesTypedDecimals: false,
  );

  /// Angles in decimal degrees, which keep the zeros of their two decimals:
  /// 53.13°, 90.00°, and 0.0057° for the angle whose sine is 0.0001.
  static const DecimalRules degrees = DecimalRules(
    decimals: 2,
    keptZeros: 2,
    smallDecimals: mostDegreeDecimals,
  );

  /// Pitches written as a percent of slope: 8.33%, 7%, and 0.052% below 1%.
  static const DecimalRules grade = DecimalRules(
    decimals: 2,
    smallDecimals: mostSmallDecimals,
  );

  /// Numbers with no unit whose decimals do not end soon enough to be shown
  /// in full ([DecimalNumberFormatter.writeInFull]): 14.29, and 0.013 for
  /// 1 ÷ 78.
  static const DecimalRules plain = DecimalRules(
    decimals: 2,
    smallDecimals: mostSmallDecimals,
  );

  /// Sums of money, which always keep their two decimals: \$196,800.00.
  static const DecimalRules money = DecimalRules.fixed(2, keptZeros: 2);

  /// Sums of money above the limit, in millions and billions: \$24.6M.
  static const DecimalRules shortMoney = DecimalRules.fixed(1, keptZeros: 1);

  /// Prices, which keep two decimals and every decimal they were typed with:
  /// \$6.50/ft², \$0.085/in² (number display rules of 17 December 2026, part
  /// N10) and \$0.004/ft² as saved (decision tree rows 593 and 679).
  static const DecimalRules rate = DecimalRules.fixed(
    _mostDecimalsOfASetting,
    keptZeros: 2,
  );

  /// Waste factors, which show as typed: 7%, 12.345% (part N10).
  static const DecimalRules waste = DecimalRules.fixed(_mostDecimalsOfASetting);

  static const int _mostDecimalsOfASetting = 20;

  /// Whole numbers: the inches of a compound, the degrees of a D:M:S angle.
  static const DecimalRules whole = DecimalRules.fixed(0);

  /// The decimals of a number of 1 or more.
  final int decimals;

  /// The decimals that stay when zeros at the end are taken off; 0 takes
  /// them all, and the point with them.
  final int keptZeros;

  /// The most decimals a number below 1 may get to show two significant
  /// digits. The same as [decimals] for a kind that gives it none.
  final int smallDecimals;

  /// Whether a result of this kind keeps the decimals that were typed.
  final bool usesTypedDecimals;

  /// The smallest number of this kind that is written: 0.0001, which the
  /// words for a smaller one name ("Under 0.0001yd³", rule B8).
  String get smallestStep =>
      smallDecimals == 0 ? '1' : '0.${'0' * (smallDecimals - 1)}1';

  /// The rules of a kind of result.
  const DecimalRules({
    required this.decimals,
    this.keptZeros = 0,
    int? smallDecimals,
    this.usesTypedDecimals = true,
  }) : smallDecimals = smallDecimals ?? decimals;

  /// A number always written to [decimals] places, whatever was typed: a
  /// ratio, a stored size, a density.
  const DecimalRules.fixed(this.decimals, {this.keptZeros = 0})
    : smallDecimals = decimals,
      usesTypedDecimals = false;

  @override
  List<Object?> get props => [
    decimals,
    keptZeros,
    smallDecimals,
    usesTypedDecimals,
  ];
}

/// The marks a language writes a number with. A language changes only these
/// and never the digits or their count (rule B12): 1,234.5 in English is
/// 1.234,5 in German.
class NumberMarks extends Equatable {
  /// The marks of English, which the calculator writes: -1,234.5.
  static const NumberMarks english = NumberMarks(
    decimal: '.',
    group: ',',
    minus: '-',
  );

  /// The mark between the whole part and the decimals.
  final String decimal;

  /// The mark between the thousands of the whole part.
  final String group;

  /// The sign of a number below zero.
  final String minus;

  /// The marks of one language.
  const NumberMarks({
    required this.decimal,
    required this.group,
    required this.minus,
  });

  @override
  List<Object?> get props => [decimal, group, minus];
}

/// Writes every decimal number of the calculator, so that the same value in
/// the same unit reads the same wherever it is shown (number display rules
/// of 17 December 2026, rule B1). The steps, in their order:
///
/// 1. The value is cleaned of float noise ([clean], rule B4).
/// 2. The decimals are chosen: those of the kind, more for a number below 1
///    so that two significant digits show, and never fewer than were typed
///    (parts N2 and N3).
/// 3. The value is rounded, a tie away from zero (rule B5), on its decimal
///    spelling: 1.005 to two decimals is 1.01 and -1.005 is -1.01.
/// 4. Zeros at the end go, down to the count the kind keeps.
/// 5. The thousands separator and the minus sign are added. A number that
///    rounds to zero carries no sign, and no number is ever written in the
///    scientific form (rule B11).
class DecimalNumberFormatter {
  /// The significant digits a value keeps when it is cleaned.
  static const int cleanDigits = 12;

  /// The most decimals an exact plain number shows in full: six, so that
  /// every 64th of an inch does (1/64 is 0.015625).
  static const int mostExactDecimals = 6;

  /// The most decimals a typed number asks of its result.
  static const int mostTypedDecimals = 6;

  /// Writes numbers; it holds no state.
  const DecimalNumberFormatter();

  /// [value] without the noise float math leaves on it: rounded to
  /// [cleanDigits] significant digits, so 89.999999999999986 is 90.
  static double clean(double value) =>
      double.parse(value.toStringAsPrecision(cleanDigits));

  /// [number], plain digits with an optional minus and decimals, with the
  /// thousands separator [write] adds: 61728.39 is 61,728.39.
  static String withThousands(String number) {
    const marks = NumberMarks.english;
    final sign = number.startsWith(marks.minus) ? marks.minus : '';
    final [whole, ...rest] = number.substring(sign.length).split(marks.decimal);
    return '$sign${[_grouped(whole, marks.group), ...rest].join(marks.decimal)}';
  }

  /// The text of [value], a finite number, by the [rules] of its kind.
  ///
  /// [typedDecimals] is the largest count of decimals typed on the way to
  /// the value, 0 where none counts. [groupThousands] is on for results and
  /// off for entries and stored sizes. [marks] are those of the language the
  /// number is read in.
  String write(
    double value,
    DecimalRules rules, {
    int typedDecimals = 0,
    bool groupThousands = false,
    NumberMarks marks = NumberMarks.english,
  }) {
    final digits = _roundedDigits(value, rules, typedDecimals);
    return _written(
      digits,
      keptZeros: rules.keptZeros,
      isNegative: value < 0 && !_isZero(digits),
      groupThousands: groupThousands,
      marks: marks,
    );
  }

  /// The text of an exact [value] with all its decimals, or `null` when they
  /// do not end within [mostExactDecimals]: 0.015625 for 1/64, and `null` for
  /// 1/3 and for 1/128, which has seven (number display rules of 17 December
  /// 2026, part N4). Every digit is the value's own, 12345678.123456 too.
  String? writeInFull(
    Rational value, {
    bool groupThousands = false,
    NumberMarks marks = NumberMarks.english,
  }) {
    final Rational(:numerator, :denominator) = value.reduced;
    if (_exactSteps % denominator != 0) return null;
    final steps =
        BigInt.from(numerator.abs()) * BigInt.from(_exactSteps ~/ denominator);
    final digits = steps.toString().padLeft(mostExactDecimals + 1, '0');
    final point = digits.length - mostExactDecimals;
    return _written(
      _joined(digits.substring(0, point), digits.substring(point)),
      keptZeros: 0,
      isNegative: numerator < 0,
      groupThousands: groupThousands,
      marks: marks,
    );
  }

  static const int _exactSteps = 1000000;

  String _written(
    String digits, {
    required int keptZeros,
    required bool isNegative,
    required bool groupThousands,
    required NumberMarks marks,
  }) {
    final [whole, ...rest] = digits.split('.');
    final text = [
      groupThousands ? _grouped(whole, marks.group) : whole,
      ..._withoutEndZeros(rest, keptZeros),
    ].join(marks.decimal);
    return isNegative ? '${marks.minus}$text' : text;
  }

  /// The number [write] writes for [value], for what follows the shown
  /// number and not the stored one: the singular of a word (1.004 sheets
  /// reads 1 sheet) and the step from millions to billions. It is rounded from
  /// [value] by the same steps and never read from a text on the screen (rule
  /// B3).
  double round(double value, DecimalRules rules, {int typedDecimals = 0}) {
    final digits = _roundedDigits(value, rules, typedDecimals);
    final magnitude = double.parse(digits);
    return value < 0 && !_isZero(digits) ? -magnitude : magnitude;
  }

  /// The number [round] gives, as the exact fraction its digits name: 80.005
  /// to two decimals is 8001/100. It throws a [RationalOverflow] for a number
  /// with more digits than a [Rational] keeps.
  Rational roundExactly(double value, DecimalRules rules) {
    final magnitude = Rational.tryParse(_roundedDigits(value, rules, 0));
    if (magnitude == null) throw const RationalOverflow();
    return value < 0 ? -magnitude : magnitude;
  }

  String _roundedDigits(double value, DecimalRules rules, int typedDecimals) {
    assert(value.isFinite, 'only a finite number can be written');
    final spelled = _spelled(clean(value).abs());
    return _rounded(spelled, _decimalsOf(spelled, rules, typedDecimals));
  }

  bool _isZero(String digits) => !digits.contains(RegExp('[1-9]'));

  ({String whole, String fraction}) _spelled(double magnitude) {
    final text = magnitude.toString();
    if (text.contains('e+')) return (whole: _wholeDigits(text), fraction: '');
    final exponentAt = text.indexOf('e-');
    if (exponentAt != -1) {
      final digits = text.substring(0, exponentAt).replaceFirst('.', '');
      final zeros = int.parse(text.substring(exponentAt + 2)) - 1;
      return (whole: '0', fraction: '${'0' * zeros}$digits');
    }
    final [whole, ...rest] = text.split('.');
    return (whole: whole, fraction: rest.join());
  }

  String _wholeDigits(String scientific) {
    // From 1e21 Dart writes a double only in scientific form, so its shortest
    // digits are moved past the point with zeros: 1.5e+23 is
    // 150000000000000000000000, never the digits of its binary form.
    final [mantissa, exponent] = scientific.split('e+');
    final [whole, ...rest] = mantissa.split('.');
    final digits = '$whole${rest.join()}';
    return digits.padRight(int.parse(exponent) + 1, '0');
  }

  int _decimalsOf(
    ({String whole, String fraction}) spelled,
    DecimalRules rules,
    int typedDecimals,
  ) {
    var decimals = rules.decimals;
    if (spelled.whole == '0') {
      final leadingZeros = spelled.fraction.indexOf(RegExp('[1-9]'));
      decimals = math.max(
        decimals,
        math.min(leadingZeros + 2, rules.smallDecimals),
      );
    }
    if (!rules.usesTypedDecimals) return decimals;
    return math.max(decimals, math.min(typedDecimals, mostTypedDecimals));
  }

  String _rounded(({String whole, String fraction}) spelled, int decimals) {
    final (:whole, :fraction) = spelled;
    if (fraction.length <= decimals) {
      return _joined(whole, fraction.padRight(decimals, '0'));
    }
    final kept = BigInt.parse('$whole${fraction.substring(0, decimals)}');
    final isTieOrMore = fraction.codeUnitAt(decimals) >= '5'.codeUnitAt(0);
    final digits = (isTieOrMore ? kept + BigInt.one : kept).toString().padLeft(
      decimals + 1,
      '0',
    );
    final point = digits.length - decimals;
    return _joined(digits.substring(0, point), digits.substring(point));
  }

  String _joined(String whole, String fraction) =>
      fraction.isEmpty ? whole : '$whole.$fraction';

  List<String> _withoutEndZeros(List<String> fractions, int keptZeros) {
    var fraction = fractions.join();
    while (fraction.length > keptZeros && fraction.endsWith('0')) {
      fraction = fraction.substring(0, fraction.length - 1);
    }
    return [if (fraction.isNotEmpty) fraction];
  }

  static String _grouped(String whole, String mark) {
    final buffer = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) buffer.write(mark);
      buffer.write(whole[i]);
    }
    return buffer.toString();
  }
}
