import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  Tape type(Tape tape, String number) {
    var current = tape;
    for (final digit in number.split('')) {
      current = changed(current.typeDigit(digit));
    }
    return current;
  }

  Tape press(String keys) {
    var current = const Tape();
    for (final key in keys.split(' ')) {
      current = switch (key) {
        'm' => changed(current.pressUnit(Unit.metre)),
        '+' => changed(current.pressOperator(Operator.add)),
        '−' => changed(current.pressOperator(Operator.subtract)),
        '×' => changed(current.pressOperator(Operator.multiply)),
        '÷' => changed(current.pressOperator(Operator.divide)),
        '%' => changed(current.pressPercent()),
        '=' => changed(current.pressEquals()),
        '()' => changed(current.pressBracket()),
        'SIN' => changed(current.pressTrigKey(TrigFunction.sine)),
        _ => type(current, key),
      };
    }
    return current;
  }

  Quantity valueOf(String keys) => switch (press(keys).chips.last) {
    ResultChip(:final value) => value,
    final chip => throw StateError('$keys ends on $chip'),
  };

  void expectAnswers(Map<String, String> answers) {
    for (final MapEntry(key: keys, value: answer) in answers.entries) {
      expect(formatter.format(valueOf(keys)), answer, reason: keys);
    }
  }

  void expectSmallNumbers(Map<String, double> answers) {
    for (final MapEntry(key: keys, value: answer) in answers.entries) {
      expect(
        (valueOf(keys) as Scalar).value,
        closeTo(answer, answer.abs() * 0.05),
        reason: keys,
      );
    }
  }

  group('Tape — a small difference of plain numbers is never rounded away, '
      'also when the exact fraction before it is too long for a Rational '
      '(Section 6, "Precision and storage"; rule 4.15)', () {
    test('after a product', () {
      expectSmallNumbers({
        '9.9999999 × 9.9999999 − 99.999998 =': 1e-14,
        '1000.00001 × 1000.00001 − 1000000.02 =': 1e-10,
        '48.11 × 87558.58962098 − 4212443.74666534 =': 7.8e-9,
      });
    });

    test('after a sum whose first step was exact', () {
      expectSmallNumbers({
        '0.0000032 × 0.0009 + 6 + 9999999 − 10000005.0000 =': 2.9e-9,
        '0.0000032 × 0.0009 − 6 − 9999999 + 10000005.0000 =': 2.9e-9,
        '9999999 + 0.00000000000001 − 9999999 =': 1e-14,
        '0.00000000000001 − 9999999 + 9999999 =': 1e-14,
      });
    });

    test('after a quotient, on either side of 0 and with a negative '
        'divisor', () {
      expectSmallNumbers({
        '1.23456789 ÷ () 5.12345678912 − 2 () − 0.39525691352619 =': 1.6e-15,
        '1.23456789 ÷ () 2 − 5.12345678912 () + 0.39525691352619 =': -1.6e-15,
      });
    });

    test('in a bracket, after a percent and after =', () {
      expectSmallNumbers({
        '9.9999999 × () 9.9999999 + 0.00000000001 () − 99.9999980001 =': 1e-14,
        '1000.00001 × 1000.00001 + 10 % − 1100000.022 =': 1.1e-10,
        '9.9999999 × 9.9999999 = − 99.999998 =': 1e-14,
      });
    });

    test('the difference is the true one, not a residue of double math near '
        'it', () {
      final difference = valueOf('48.11 × 87558.58962098 − 4212443.74666534 =');
      expect((difference as Scalar).value, closeTo(7.8e-9, 1e-20));
    });

    test('and such a difference carries no rounding error into the area it '
        'scales: 0.01m² − 0.00999999m² is a real small area', () {
      expect(
        formatter.format(
          valueOf(
            '1 ÷ 3 ÷ 9999999 ÷ 9999999 + 9999999 − 9999998.99 × 1 m m '
            '− 0.00999999 m m =',
          ),
        ),
        'Under 0.0001m²',
      );
    });

    test('a fraction that gets short again is kept as a Rational', () {
      final number = valueOf('9.9999999 × 9.9999999 ÷ 9.9999999 =');
      expect((number as Scalar).exact, const Rational(99999999, 10000000));
    });

    test('three numbers typed to the last digit are multiplied and two of '
        'them divided away again without a rounding', () {
      final number = valueOf(
        '9.99999999999999 × 9.99999999999998 × 9.99999999999997 '
        '÷ 9.99999999999997 ÷ 9.99999999999998 =',
      );
      expect(
        (number as Scalar).exact,
        const Rational(999999999999999, 100000000000000),
      );
    });

    test('a chain too long to keep exactly still answers, in double '
        'math', () {
      final steps = List.filled(40, '× 1.00000000000001').join(' ');
      expectAnswers({'7 $steps =': '7'});
    });
  });

  group('Tape — a true zero still reads 0 (Section 6)', () {
    test('when the fraction before it is too long for a Rational', () {
      expectAnswers({
        '1 ÷ 3 ÷ 9999999 ÷ 9999999 ÷ 9999999 '
                '× 9999999 × 9999999 × 9999999 × 3 − 1 =':
            '0',
        '9.9999999 × 9.9999999 ÷ 9.9999999 − 9.9999999 =': '0',
        '9.9999999 × 9.9999999 − 99.99999800000 − 0.00000000000001 =': '0',
      });
    });

    test('for the same rows as before, plain or measured', () {
      expectAnswers({
        '0.1 × 3 − 0.3 =': '0',
        '2.5 m × 2.5 m − 6.25 m m =': '0m²',
        'SIN 30 × 10 m − 5 m =': '0m',
        '3 m × 4 m ÷ 4 m − 3 m =': '0m',
        '() 100 m m − 99.9 m m () − 0.1 m m =': '0m²',
      });
    });
  });
}
