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

  String calc(Tape tape) {
    if (tape.runningTotal case ChainValue(:final value, isCalculation: true)) {
      return formatter.format(value);
    }
    throw StateError('no Calc on offer: ${tape.runningTotal}');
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

  group('decision tree rows 589 and 336: inch areas on the tape', () {
    test('50in² × 9in = and 9in × 50in² = both land Calc 450in³', () {
      for (final keys in ['5 0 in in × 9 in =', '9 in × 5 0 in in =']) {
        final tape = press(const Tape(), keys);
        expect(lastResult(tape), 'Calc 450in³', reason: keys);
      }
    });

    test('a length of inches and a fraction is in inches too: 50in² × '
        '9-1/2in = lands Calc 475in³ and 50in² × 1/2in = Calc 25in³, in '
        'either order, while 1ft 2in is not', () {
      for (final (keys, answer) in [
        ('5 0 in in × 9 in 1 / 2 in =', 'Calc 475in³'),
        ('9 in 1 / 2 in × 5 0 in in =', 'Calc 475in³'),
        ('5 0 in in × 1 / 2 in =', 'Calc 25in³'),
        ('5 0 in in × 1 ft 2 in =', 'Calc 0.41ft³'),
        ('1 ft 2 in × 5 0 in in =', 'Calc 0.41ft³'),
        ('5 0 in in × 9 ft =', 'Calc 3.13ft³'),
        ('5 0 ft ft × 9 in =', 'Calc 1.39yd³'),
      ]) {
        expect(lastResult(press(const Tape(), keys)), answer, reason: keys);
      }
    });

    test('feet do not change: 50ft² × 9ft = lands Calc 16.67yd³, as a '
        'volume of 27ft³ or more does (CA-1073)', () {
      expect(
        lastResult(press(const Tape(), '5 0 ft ft × 9 ft =')),
        'Calc 16.67yd³',
      );
    });

    test('2in² × 3 = lands Calc 0.04ft² (row 336)', () {
      final tape = press(const Tape(), '2 in in × 3');
      expect(calc(tape), '0.04ft²');
      expect(lastResult(press(tape, '=')), 'Calc 0.04ft²');
    });

    test('an in² area worked out before × answers in ft³: 50in² + 10in² '
        '= × 9in = and 50in² + 10in² × 9in = land Calc 0.31ft³, and so '
        'does a closed bracket, which is a calculation', () {
      for (final keys in [
        '5 0 in in + 1 0 in in = × 9 in =',
        '5 0 in in + 1 0 in in × 9 in =',
      ]) {
        expect(lastResult(press(const Tape(), keys)), 'Calc 0.31ft³');
      }
      final bracketFirst = press(
        changed(const Tape().pressBracket()),
        '5 0 in in',
      );
      final closed = changed(bracketFirst.pressBracket());
      expect(lastResult(press(closed, '× 9 in =')), 'Calc 0.26ft³');
      final bracketLast = press(
        changed(press(const Tape(), '9 in ×').pressBracket()),
        '5 0 in in',
      );
      final closedLast = changed(bracketLast.pressBracket());
      expect(lastResult(press(closedLast, '=')), 'Calc 0.26ft³');
    });

    test('a chip reopened into a typed in² area or a typed inch length '
        'lands in³ again: 60in² × 9in, 50in² from 50ft², 9in from 9ft', () {
      Tape edited(String keys, int chip, String edit) {
        final reopened = changed(press(const Tape(), keys).tapChip(chip));
        return changed(press(reopened, edit).tapChip(chip));
      }

      expect(
        lastResult(edited('5 0 in in × 9 in =', 0, '⌫ ⌫ ⌫ ⌫ 6 0 in in')),
        'Calc 540in³',
      );
      expect(
        lastResult(edited('5 0 ft ft × 9 in =', 0, '⌫ ⌫ in in')),
        'Calc 450in³',
      );
      expect(
        lastResult(edited('5 0 in in × 9 ft =', 1, '⌫ in')),
        'Calc 450in³',
      );
    });

    test('0.5in² × 1 = reads Calc Under 0.01ft², as row 336 writes a scaled '
        'in² area in ft²', () {
      final tape = press(const Tape(), '0 . 5 in in × 1');
      expect(calc(tape), 'Under 0.01ft²');
      expect(lastResult(press(tape, '=')), 'Calc Under 0.01ft²');
    });
  });

  group('millimetres on the tape: the comma only on a result (row 344; '
      'answer Q53)', () {
    test('1m + 1mm = and 1mm + 1m = both land Calc 1,001mm (row 344)', () {
      for (final keys in ['1 m + 1 mm =', '1 mm + 1 m =']) {
        expect(
          lastResult(press(const Tape(), keys)),
          'Calc 1,001mm',
          reason: keys,
        );
      }
    });

    test('a typed 1001mm keeps no comma on the tape, while its result '
        'has one', () {
      final tape = press(const Tape(), '1 0 0 1 mm + 0 mm =');
      expect((tape.chips.first as ValueChip).entry.text, '1001mm');
      expect(lastResult(tape), 'Calc 1,001mm');
    });
  });
}
