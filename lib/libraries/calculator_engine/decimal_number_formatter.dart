import 'dart:math' as math;

import 'package:equatable/equatable.dart';

/// How many decimals the numbers of one kind are written with: one row of
/// the settings table of the number display rules (17 December 2026,
/// part N2). The constants are the table; a kind that is written with a
/// count of decimals of its own takes [DecimalRules.fixed].
class DecimalRules extends Equatable {
  /// Lengths in feet, yards and centimetres: 6.22yd.
  static const DecimalRules length = DecimalRules(decimals: 2);

  /// Lengths in millimetres: 1,001mm.
  static const DecimalRules millimetres = DecimalRules(decimals: 0);

  /// Areas in square units: 410.67ft².
  static const DecimalRules area = DecimalRules(decimals: 2);

  /// Areas in acres: 0.3673 acre.
  static const DecimalRules acres = DecimalRules(decimals: 4);

  /// Volumes in cubic units and in board feet: 16.67yd³.
  static const DecimalRules volume = DecimalRules(decimals: 2);

  /// Weights: 22.28 ton.
  static const DecimalRules weight = DecimalRules(decimals: 2);

  /// Angles in decimal degrees: 53.13°.
  static const DecimalRules degrees = DecimalRules(decimals: 2);

  /// Pitches written as a percent of slope: 133.3%. The decimals of an angle
  /// typed in degrees say nothing about its percent, so they do not count.
  /// A grade typed as a percent will keep its typed decimals (CA-1640).
  static const DecimalRules grade = DecimalRules.fixed(1);

  /// Numbers with no unit: 14.29, and 0.013 for 1 ÷ 78.
  static const DecimalRules plain = DecimalRules(
    decimals: 2,
    smallDecimals: 20,
  );

  /// Sums of money, which always keep their two decimals: \$196,800.00.
  static const DecimalRules money = DecimalRules.fixed(2, keptZeros: 2);

  /// Sums of money above the limit, in millions and billions: \$24.6M.
  static const DecimalRules shortMoney = DecimalRules.fixed(1, keptZeros: 1);

  /// Prices, which keep two decimals and every other one they were typed
  /// with: \$6.50/ft², \$0.004/ft² and \$0.12345/ft² (decision tree row
  /// 593).
  static const DecimalRules rate = DecimalRules.asTyped(keptZeros: 2);

  /// Wastes, and the number an editor opens on: every decimal that was
  /// typed, 2.555, and no zeros at the end.
  static const DecimalRules typed = DecimalRules.asTyped();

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

  /// Whether the number itself was typed, so that it is written with every
  /// decimal it has and is never rounded.
  final bool keepsEveryDecimal;

  /// The rules of a kind of result.
  const DecimalRules({
    required this.decimals,
    this.keptZeros = 0,
    int? smallDecimals,
    this.usesTypedDecimals = true,
  }) : smallDecimals = smallDecimals ?? decimals,
       keepsEveryDecimal = false;

  /// A number always written to [decimals] places, whatever was typed: a
  /// count, a ratio, a stored size, a density.
  const DecimalRules.fixed(this.decimals, {this.keptZeros = 0})
    : smallDecimals = decimals,
      usesTypedDecimals = false,
      keepsEveryDecimal = false;

  /// A number the user typed, written with every decimal it was typed with
  /// and at least [keptZeros].
  const DecimalRules.asTyped({this.keptZeros = 0})
    : decimals = keptZeros,
      smallDecimals = keptZeros,
      usesTypedDecimals = false,
      keepsEveryDecimal = true;

  @override
  List<Object?> get props => [
    keepsEveryDecimal,
    decimals,
    keptZeros,
    smallDecimals,
    usesTypedDecimals,
  ];
}

/// Writes every decimal number of the calculator, so that the same value in
/// the same unit reads the same wherever it is shown (number display rules
/// of 17 December 2026, rule B1). The steps, in their order:
///
/// 1. The value is cleaned of float noise ([clean], rule B4). A number that
///    was typed carries none and is taken as it is.
/// 2. The decimals are chosen: those of the kind, more for a number below 1
///    so that two significant digits show, and never fewer than were typed
///    (parts N2 and N3); a typed number keeps all its own.
/// 3. The value is rounded, a tie away from zero (rule B5), on its decimal
///    spelling: 1.005 to two decimals is 1.01 and -1.005 is -1.01.
/// 4. Zeros at the end go, down to the count the kind keeps.
/// 5. The thousands separator and the minus sign are added. A number that
///    rounds to zero carries no sign, and no number is ever written in the
///    scientific form (rule B11).
class DecimalNumberFormatter {
  /// The significant digits a value keeps when it is cleaned.
  static const int cleanDigits = 12;

  /// The most decimals a typed number asks of its result.
  static const int mostTypedDecimals = 6;

  /// Writes numbers; it holds no state.
  const DecimalNumberFormatter();

  /// [value] without the noise float math leaves on it: rounded to
  /// [cleanDigits] significant digits, so 89.999999999999986 is 90.
  static double clean(double value) =>
      double.parse(value.toStringAsPrecision(cleanDigits));

  /// The text of [value] by the [rules] of its kind.
  ///
  /// [typedDecimals] is the largest count of decimals typed on the way to
  /// the value, 0 where none counts. [groupThousands] is on for results and
  /// off for entries and stored sizes.
  String write(
    double value,
    DecimalRules rules, {
    int typedDecimals = 0,
    bool groupThousands = false,
  }) {
    final cleaned = rules.keepsEveryDecimal ? value : clean(value);
    final spelled = _spelled(cleaned.abs());
    final decimals = _decimalsOf(spelled, rules, typedDecimals);
    final rounded = _rounded(spelled, decimals);
    final isZero = !rounded.contains(RegExp('[1-9]'));
    final shown = _withoutEndZeros(rounded, rules.keptZeros);
    final text = groupThousands ? _grouped(shown) : shown;
    return cleaned < 0 && !isZero ? '-$text' : text;
  }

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
    if (rules.keepsEveryDecimal) {
      return math.max(rules.decimals, spelled.fraction.length);
    }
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

  String _withoutEndZeros(String text, int keptZeros) {
    final [whole, ...rest] = text.split('.');
    var fraction = rest.join();
    while (fraction.length > keptZeros && fraction.endsWith('0')) {
      fraction = fraction.substring(0, fraction.length - 1);
    }
    return _joined(whole, fraction);
  }

  String _grouped(String text) {
    final [whole, ...rest] = text.split('.');
    final buffer = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) buffer.write(',');
      buffer.write(whole[i]);
    }
    return _joined(buffer.toString(), rest.join());
  }
}
