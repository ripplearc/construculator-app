import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  Tape press(Tape tape, String keys) {
    var current = tape;
    for (final key in keys.split(' ')) {
      if (key.isEmpty) continue;
      current = changed(switch (key) {
        'ft' => current.pressUnit(Unit.foot),
        'in' => current.pressUnit(Unit.inch),
        'yd' => current.pressUnit(Unit.yard),
        'lbs' => current.pressUnit(Unit.pound),
        'kg' => current.pressUnit(Unit.kilogram),
        'm' => current.pressUnit(Unit.metre),
        'cm' => current.pressUnit(Unit.centimetre),
        'mm' => current.pressUnit(Unit.millimetre),
        'ton' => current.pressUnit(Unit.ton),
        'bf' => current.pressUnit(Unit.boardFoot),
        '×' => current.pressOperator(Operator.multiply),
        '÷' => current.pressOperator(Operator.divide),
        '/' => current.typeFraction(),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '=' => current.pressEquals(),
        '(' => current.pressBracket(),
        '⌫' => current.backspace(),
        'SIN' => current.pressTrigKey(TrigFunction.sine),
        'ATAN' => current.pressTrigKey(TrigFunction.arctangent),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
        ),
        _ => current.typeDigit(key),
      });
    }
    return current;
  }

  String lastResult(Tape tape) {
    if (tape.chips.last case ResultChip(:final key, :final value)) {
      return '$key ${formatter.format(value)}';
    }
    throw StateError('the tape does not end on a result: ${tape.chips}');
  }

  Tape carryOnTimes(Tape tape, String factor) => press(tape, '× $factor =');

  test('an exact number shows all its decimals when they end within six, '
      'whatever was typed (number display rules of 17 December 2026, part '
      'N4)', () {
    Scalar exact(int numerator, int denominator) => Scalar(
      numerator / denominator,
      exact: Rational(numerator, denominator),
    );

    for (final (number, text) in [
      (exact(1, 8), '0.125'),
      (exact(1, 64), '0.015625'),
      (exact(1, 128), '0.0078'),
      (exact(1, 3), '0.33'),
      (exact(100, 7), '14.29'),
      (exact(12345125, 1000), '12,345.125'),
      (exact(1, 30000), 'Under 0.0001'),
      (exact(-1, 30000), 'Below zero'),
      (exact(0, 1), '0'),
    ]) {
      expect(formatter.format(number), text);
      expect(formatter.format(number, typed: TypedDecimals(5)), text);
    }
    expect(
      formatter.format(exact(12345125, 1000), groupThousands: false),
      '12345.125',
    );
  });

  test('an exact number too long for a Rational takes no typed decimals '
      'either: 1.2345678 × 1.2345678 × 1.2345678 is 1.88', () {
    final number = Scalar(
      1.881675960266558,
      wideExact: (
        BigInt.parse('235209495033319825719'),
        BigInt.parse('125000000000000000000'),
      ),
    );
    expect(formatter.format(number, typed: TypedDecimals(7)), '1.88');
  });

  test('a number from float math that is too small reads in words', () {
    expect(formatter.format(const Scalar(0.00005)), '0.0001');
    expect(formatter.format(const Scalar(0.00004)), 'Under 0.0001');
    expect(formatter.format(const Scalar(-0.00004)), 'Below zero');
    expect(formatter.format(const Scalar(1e-13)), 'Under 0.0001');
  });

  group('CA-1641: a plain number (number display rules of 17 December 2026, '
      'part N4)', () {
    for (final (row, keys, text) in [
      (43, '1 ÷ 8 =', '0.125'),
      (44, '1 . 2 5 × 1 . 2 5 =', '1.5625'),
      (45, '7 8 ÷ 1 2 =', '6.5'),
      (46, '1 ÷ 6 4 =', '0.015625'),
      (47, '1 ÷ 1 2 8 =', '0.0078'),
      (48, '1 ÷ 3 =', '0.33'),
      (49, '1 ÷ 3 × 3 =', '1'),
      (50, '1 ÷ 7 8 =', '0.013'),
      (51, '1 ÷ 3 0 0 0 0 =', 'Under 0.0001'),
      (52, '0 . 1 + 0 . 2 =', '0.3'),
      (53, '0 . 1 2 5 × 8 =', '1'),
      (54, '1 0 0 ÷ 7 =', '14.29'),
      (55, '3 . 0 0 0 0 0 0 0 0 0 0 0 0 0 1 − 3 =', 'Under 0.0001'),
      (56, '( 1 ÷ 3 ( × 3 0 0 0 0 0 0 =', '1,000,000'),
    ]) {
      test('row $row: $keys reads $text', () {
        expect(lastResult(press(const Tape(), keys)), 'Calc $text');
      });
    }

    test('row 42: 78lbs ÷ 12 m ton is a number from the stored weights', () {
      final pounds = press(const Tape(), '7 8 lbs ÷ 1 2');
      final weights = changed(pounds.pressUnit(Unit.metricTon));
      expect(lastResult(press(weights, '=')), 'Calc 0.0029');
    });

    test('the ratio of two lengths is exact: 7in ÷ 16in is 0.4375', () {
      expect(lastResult(press(const Tape(), '7 in ÷ 1 6 in =')), 'Calc 0.4375');
    });

    test('never reads in the scientific form', () {
      for (final (keys, text) in [
        ('0 . 0 0 0 0 0 0 1 × 1 =', 'Calc Under 0.0001'),
        ('1 . 0 0 0 0 0 0 0 0 0 0 0 0 1 − 1 =', 'Calc Under 0.0001'),
        ('3 − 3 . 0 0 0 0 0 0 1 =', 'Calc Below zero'),
      ]) {
        expect(lastResult(press(const Tape(), keys)), text, reason: keys);
      }
    });

    test('row 100: [SIN] 89 × 56 is float math, 55.99 (number display rules '
        'of 17 December 2026)', () {
      expect(lastResult(press(const Tape(), 'SIN 8 9 × 5 6 =')), 'Calc 55.99');
    });

    test('a bracket that divides is named with all its decimals', () {
      expect(
        lastResult(press(const Tape(), 'ATAN 1 6 ÷ ( 1 ÷ 8 ( =')),
        'Arctangent(16 ÷ 0.125) 89.55°',
      );
      expect(
        lastResult(press(const Tape(), 'ATAN 1 6 ÷ ( 1 0 0 0 × 2 ( =')),
        'Arctangent(16 ÷ 2000) 0.46°',
        reason: 'without a separator, as a typed divisor',
      );
    });

    test('goes on from its exact value, not from its text', () {
      final third = press(const Tape(), '1 ÷ 3 =');
      expect(lastResult(carryOnTimes(third, '3')), 'Calc 1');
      final tiny = press(const Tape(), '1 ÷ 3 0 0 0 0 =');
      expect(lastResult(carryOnTimes(tiny, '3 0 0 0 0')), 'Calc 1');
    });

    test('the limit is read on the exact number when it shows in full', () {
      const hairAboveTheLimit = '0 − 1 9 9 9 9 9 9 9 . 9 9 − 0 . 0 0 4';
      expect(
        press(const Tape(), '$hairAboveTheLimit =').chips.last,
        const ErrorChip(CalculationError.outOfRange),
        reason: 'the exact number would show -19,999,999.994',
      );
      expect(
        lastResult(press(const Tape(), '$hairAboveTheLimit 0 0 0 1 =')),
        'Calc -19,999,999.99',
        reason: 'seven decimals are not shown in full',
      );
    });
  });
}
