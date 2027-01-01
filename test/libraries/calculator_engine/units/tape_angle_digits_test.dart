import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  TapeOutcome pressKey(Tape tape, String key) => switch (key) {
    'SIN' => tape.pressTrigKey(TrigFunction.sine),
    'ASIN' => tape.pressTrigKey(TrigFunction.arcsine),
    'ACOS' => tape.pressTrigKey(TrigFunction.arccosine),
    'ATAN' => tape.pressTrigKey(TrigFunction.arctangent),
    '−' => tape.pressOperator(Operator.subtract),
    '+' => tape.pressOperator(Operator.add),
    '=' => tape.pressEquals(),
    '[Pitch]' => tape.pressFunctionKey(
      PlainNumberKeys.pitch,
      keyWantsUnit: false,
      readsDegrees: true,
    ),
    _ => tape.typeDigit(key),
  };

  Tape press(Tape tape, String keys) {
    var current = tape;
    for (final key in keys.split(' ')) {
      current = changed(pressKey(current, key));
    }
    return current;
  }

  String lastResult(Tape tape) {
    if (tape.chips.last case ResultChip(:final key, :final value)) {
      return '$key ${formatter.format(value)}';
    }
    throw StateError('not a result: ${tape.chips.last}');
  }

  group('CA-1643: an angle result keeps the zeros of its two decimals, and '
      'an angle near 0° or 90° shows more (number display rules, part N8)', () {
    test('rows 134 to 137: 45° + 45 is 90.00°, 50° + 3.1 is 53.10°, ATAN 1 '
        'is 45.00° and 45° − 45 is 0.00°', () {
      for (final (keys, text) in const [
        ('[Pitch] 4 5 + 4 5 =', 'Calc 90.00°'),
        ('[Pitch] 5 0 + 3 . 1 =', 'Calc 53.10°'),
        ('1 ATAN', 'Arctangent 45.00°'),
        ('[Pitch] 4 5 − 4 5 =', 'Calc 0.00°'),
      ]) {
        expect(lastResult(press(const Tape(), keys)), text, reason: keys);
      }
    });

    test('rows 91, 147 and 148: the arcsine of 0.00001 is 0.00057°, of '
        '0.0001 is 0.0057° and of -0.0001 is -0.0057°', () {
      for (final (keys, text) in const [
        ('0 . 0 0 0 0 1 ASIN', 'Arcsine 0.00057°'),
        ('0 . 0 0 0 1 ASIN', 'Arcsine 0.0057°'),
        ('1 − 1 . 0 0 0 1 = ASIN', 'Arcsine -0.0057°'),
      ]) {
        expect(lastResult(press(const Tape(), keys)), text, reason: keys);
      }
    });

    test('the arccosine of 0.00001 is 89.999°, and never reads 90.00°', () {
      expect(
        lastResult(press(const Tape(), '0 . 0 0 0 0 1 ACOS')),
        'Arccosine 89.999°',
      );
    });

    test('a typed angle stays as typed: 38.5 [SIN] keeps 38.5 on its chip', () {
      final tape = press(const Tape(), '3 8 . 5 SIN');
      expect((tape.chips.first as ValueChip).entry.text, '38.5');
    });
  });
}
