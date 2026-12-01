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
        'SIN' => current.pressTrigKey(TrigFunction.sine),
        '⌫' => current.backspace(),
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

  group('CA-1444: yards alone answer in yards (product manager decision of '
      '6 November 2026)', () {
    test('3 yd + 2 yd = lands Calc 5yd, and 3 yd × 2 = lands Calc 6yd', () {
      expect(lastResult(press(const Tape(), '3 yd + 2 yd =')), 'Calc 5yd');
      expect(lastResult(press(const Tape(), '3 yd × 2 =')), 'Calc 6yd');
    });

    test('a yard chain that lands on zero, below zero, or goes on from a '
        'Calc carried forward still answers in yards', () {
      expect(
        lastResult(press(const Tape(), '3 yd + 2 yd − 5 yd =')),
        'Calc 0yd',
      );
      expect(lastResult(press(const Tape(), '3 yd − 5 yd =')), 'Calc -2yd');
      expect(
        lastResult(press(const Tape(), '3 yd + 2 yd = + 1 yd =')),
        'Calc 6yd',
      );
      expect(
        lastResult(press(const Tape(), '3 yd + 2 yd = + 1 ft =')),
        'Calc 16ft 0in',
      );
      expect(lastResult(press(const Tape(), '6 yd ÷ 2 yd =')), 'Calc 3');
    });

    test('3 yd + 2 ft = lands Calc 11ft 0in, as before', () {
      expect(lastResult(press(const Tape(), '3 yd + 2 ft =')), 'Calc 11ft 0in');
    });

    test('3 yd × 2 yd = lands Calc 6yd², and a third yard makes Calc '
        '6yd³ (Q54)', () {
      expect(lastResult(press(const Tape(), '3 yd × 2 yd =')), 'Calc 6yd²');
      expect(
        lastResult(press(const Tape(), '3 yd × 2 yd × 1 yd =')),
        'Calc 6yd³',
      );
      expect(lastResult(press(const Tape(), '3 yd yd × 2 yd =')), 'Calc 6yd³');
    });

    test('a sum of areas or volumes keeps the unit of its first one, a '
        'product of yards as well as a typed 6yd²: 3 yd × 2 yd + 2ft² = '
        'lands Calc 6.22yd²', () {
      for (final (keys, reads) in [
        ('3 yd × 2 yd + 2 ft ft =', '6.22yd²'),
        ('6 yd yd + 2 ft ft =', '6.22yd²'),
        ('2 ft ft + 6 yd yd =', '56ft²'),
        ('3 yd × 2 yd × 1 yd + 2 7 ft ft ft =', '7yd³'),
      ]) {
        expect(
          lastResult(press(const Tape(), keys)),
          'Calc $reads',
          reason: keys,
        );
      }
    });

    test('a yard area carried forward from its Calc stays in yards, and a '
        'foot after it leaves the yards: 18ft³ stays in feet', () {
      expect(
        lastResult(press(const Tape(), '3 yd × 2 yd = × 2 yd =')),
        'Calc 12yd³',
      );
      expect(
        lastResult(press(const Tape(), '3 yd × 2 yd = ÷ 2 yd =')),
        'Calc 3yd',
      );
      expect(
        lastResult(press(const Tape(), '1 yd × 2 yd = × 1 ft =')),
        'Calc 18ft³',
      );
    });

    test('3 yd × 2 ft = lands Calc 18ft², in either order', () {
      expect(lastResult(press(const Tape(), '3 yd × 2 ft =')), 'Calc 18ft²');
      expect(lastResult(press(const Tape(), '2 ft × 3 yd =')), 'Calc 18ft²');
    });

    test('19999999 yd × 1 = reads its number in yards', () {
      expect(
        lastResult(press(const Tape(), '1 9 9 9 9 9 9 9 yd × 1 =')),
        'Calc 19,999,999yd',
      );
    });

    test('Too large is checked in yards: 5,000,000yd × 5 = is over the limit, '
        'and 2yd × 9,999,999yd = is under it', () {
      for (final keys in [
        '5 0 0 0 0 0 0 yd × 5 =',
        '1 9 9 9 9 9 9 9 yd + 1 yd =',
      ]) {
        expect(
          press(const Tape(), keys).chips.last,
          const ErrorChip(CalculationError.outOfRange),
          reason: keys,
        );
      }
      expect(
        lastResult(press(const Tape(), '2 yd × 9 9 9 9 9 9 9 yd =')),
        'Calc 19,999,998yd²',
      );
    });
  });
}
