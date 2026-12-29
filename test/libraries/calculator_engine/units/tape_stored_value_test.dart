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
        'acre' => current.pressUnit(Unit.acre),
        'bf' => current.pressUnit(Unit.boardFoot),
        '×' => current.pressOperator(Operator.multiply),
        '÷' => current.pressOperator(Operator.divide),
        '/' => current.typeFraction(),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '=' => current.pressEquals(),
        '(' => current.pressBracket(),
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

  Quantity? storedOf(Tape tape) =>
      (tape.chips.last as ValueChip).value(tape.parser);

  String textOf(Tape tape) => (tape.chips.last as ValueChip).entry.text;

  Tape inYards(Tape tape) => changed(tape.pressUnit(Unit.yard));

  Tape carryOnTimes(Tape tape, String factor) => press(tape, '× $factor =');

  group('CA-1638: no shown text is read back into a value (rule B3)', () {
    test('test row 124: 2ft³ written in yards, then × 27, is 2yd³ and not '
        'the 1.998yd³ of its shown 0.074', () {
      final shown = inYards(press(const Tape(), '2 ft × 1 ft × 1 ft ='));
      expect(lastResult(shown), 'Calc 0.074yd³');
      expect(lastResult(carryOnTimes(shown, '2 7')), 'Calc 2yd³');
      expect(
        lastResult(carryOnTimes(shown, '2 7 0')),
        'Calc 20yd³',
        reason: '0.074 × 270 would read 19.98yd³',
      );
    });

    test('test row 125: 12ft² written in yards as 1.33yd² and raised by '
        'the next Yards is 36ft³, never the 35.91ft³ of those digits', () {
      final raised = press(const Tape(), '1 2 ft ft yd yd × 1 =');
      expect(lastResult(raised), 'Calc 1.33yd³');
      expect(lastResult(changed(raised.pressUnit(Unit.foot))), 'Calc 36ft³');
    });

    test('test row 125 from the strip chip: 12ft² accepted as 1.33yd² and '
        'raised by [Yards] is 36ft³, never 1.33 × 27 = 35.91ft³', () {
      final typed = press(const Tape(), '1 2 ft ft');
      final accepted = changed(
        typed.acceptConversion(const Area(12.0 * 768 * 768, unit: Unit.yard)),
      );
      final raised = press(accepted, 'yd × 1 =');
      expect(lastResult(changed(raised.pressUnit(Unit.foot))), 'Calc 36ft³');
    });

    test('1ft written as 0.33yd and raised by [Yards] is 3ft², also ten '
        'times over', () {
      final raised = press(const Tape(), '1 ft yd yd × 1 0 =');
      expect(
        lastResult(changed(raised.pressUnit(Unit.foot))),
        'Calc 30ft²',
        reason: '0.33 × 9 × 10 would read 29.7ft²',
      );
    });

    test('⌫ on a raised chip takes the power off the stored value too: '
        '12ft² raised in yards to 36ft³ is 12ft² again, never the '
        '11.997ft² of 1.333yd²', () {
      final area = press(const Tape(), '1 2 ft ft yd');
      final volume = press(area, 'yd');
      final lowered = changed(volume.backspace());
      expect((storedOf(volume)! as Volume).cubicFeet, closeTo(36, 1e-9));
      expect((storedOf(lowered)! as Area).squareFeet, closeTo(12, 1e-9));
      expect(textOf(lowered), textOf(area));
      final raisedAgain = press(lowered, 'yd × 1 =');
      expect(
        lastResult(changed(raisedAgain.pressUnit(Unit.foot))),
        'Calc 36ft³',
        reason: 'the digits 1.333 would read 35.99ft³',
      );
    });

    test('⌫ on a raised length gives the length back: 1ft raised in yards '
        'to 3ft² is 1ft again, never the 0.999ft of 0.333yd', () {
      final raised = press(const Tape(), '1 ft yd yd');
      final lowered = changed(raised.backspace());
      expect(storedOf(lowered), const Length(768, unit: Unit.yard));
      expect(lastResult(press(lowered, '× 3 0 =')), 'Calc 30ft 0in');
    });

    test('⌫ on a chip that was typed and not converted reads its digits, as '
        'before: 12ft³ is 12ft², 12ft and 12', () {
      final cubed = press(const Tape(), '1 2 ft ft ft');
      final squared = changed(cubed.backspace());
      expect((storedOf(squared)! as Area).squareFeet, closeTo(12, 1e-9));
      final feet = changed(squared.backspace());
      expect(storedOf(feet), const Length(12 * 768, unit: Unit.foot));
      expect(storedOf(changed(feet.backspace())), const Scalar(12));
    });

    test('⌫ on a typed chip keeps what was typed to the last part, though '
        'a raise stores its value: 0.1m, 3mm and 0.1in are no whole number '
        'of ticks', () {
      for (final (keys, amount) in [
        ('. 1 m m ⌫', '. 1 m'),
        ('3 mm mm ⌫', '3 mm'),
        ('. 1 in in ⌫', '. 1 in'),
        ('. 1 m m m ⌫ ⌫', '. 1 m'),
        ('. 0 0 0 0 0 1 mm mm mm ⌫ ⌫', '. 0 0 0 0 0 1 mm'),
        ('. 1 m m m ⌫', '. 1 m m'),
        ('4 cm cm cm ⌫ ⌫', '4 cm'),
        ('. 1 2 3 4 5 6 7 8 9 0 1 m m m ⌫', '. 1 2 3 4 5 6 7 8 9 0 1 m m'),
      ]) {
        expect(
          storedOf(press(const Tape(), keys)),
          storedOf(press(const Tape(), amount)),
          reason: keys,
        );
      }
      final left = press(const Tape(), '. 1 m m ⌫ − . 1 m =');
      expect(
        left.chips.last,
        isA<ResultChip>().having(
          (result) => result.value,
          'value',
          isA<Length>().having((length) => length.preciseTicks, 'ticks', 0),
        ),
      );
    });

    test('a unit key pressed again after ⌫ puts back the power with the '
        'value it had: 12ft² in yards raises to 36ft³ after ⌫, and a typed '
        '0.1m² is 0.1m by 0.1m again', () {
      final converted = press(const Tape(), '1 2 ft ft yd ⌫ yd yd');
      expect((storedOf(converted)! as Volume).cubicFeet, closeTo(36, 1e-9));
      expect(
        storedOf(press(const Tape(), '. 1 m m ⌫ m')),
        storedOf(press(const Tape(), '. 1 m m')),
      );
    });

    test('⌫ on a converted chip lowered to a part of a tick keeps the part: '
        '0.1in² read in feet is about half a tick, not a whole one', () {
      final area = press(const Tape(), '. 1 in in ft');
      final lowered = press(area, '⌫');
      final stored = storedOf(lowered)! as Length;
      final expected = (storedOf(area)! as Area).squareTicks / 768;
      expect(stored.preciseTicks, closeTo(expected, 1 / 512));
      expect(stored.preciseTicks, isNot(stored.ticks));
    });

    test('⌫ that takes off a unit with no power reads the digits: 0.0003 '
        'of 12ft² in acres, 144 of 12ft³ in board feet', () {
      expect(
        storedOf(press(const Tape(), '1 2 ft ft acre ⌫')),
        const Scalar(0.0003),
      );
      expect(
        storedOf(press(const Tape(), '1 2 ft ft ft bf ⌫')),
        const Scalar(144),
      );
    });

    test('a chip reopened inside a chain is raised from its stored value '
        'too', () {
      final product = press(const Tape(), '1 ft yd × 8 ft =');
      final reopened = changed(product.tapChip(0));
      final raised = changed(reopened.pressUnit(Unit.yard));
      expect(
        lastResult(raised),
        'Calc 24ft³',
        reason: '0.33 × 9 × 8 would read 23.76ft³',
      );
    });
  });

  group('A raise, and the step back, keep the exact value', () {
    const ladder = UnitLadder();

    test('1ft raised in yards is exactly 432in² and then exactly 9ft³', () {
      final area = storedOf(press(const Tape(), '1 ft yd yd'))! as Area;
      expect(area.exactSquareInches, const Rational(432));
      final volume = storedOf(press(const Tape(), '1 ft yd yd yd'))! as Volume;
      expect(volume.exactCubicFeet, const Rational(9));
    });

    test('⌫ takes them back exactly: 9ft³ is 432in² and 12in again', () {
      final area = storedOf(press(const Tape(), '1 ft yd yd yd ⌫'))! as Area;
      expect(area.exactSquareInches, const Rational(432));
      final length = storedOf(press(const Tape(), '1 ft yd yd yd ⌫ ⌫'));
      expect((length! as Length).inches, const Rational(12));
      expect((length as Length).cameThroughDoubleMath, isFalse);
    });

    test('an area that is not exact goes back to a length that is not '
        'exact', () {
      final length = ladder.lowered(const Area(768 * 768));
      expect((length! as Length).cameThroughDoubleMath, isTrue);
    });

    Area raised(Length length) {
      final outcome = ladder.press(
        tokens: const [Token(digits: '1', unit: Unit.yard)],
        value: length,
        key: Unit.yard,
      );
      if (outcome case UnitKeyRaised(:final value)) return value as Area;
      throw StateError('expected a raise, got $outcome');
    }

    test('a length that came through double math makes an area that is not '
        'exact', () {
      final area = raised(
        const Length.exact(
          Rational(36),
          unit: Unit.yard,
          cameThroughDoubleMath: true,
        ),
      );
      expect(area.squareFeet, closeTo(9, 1e-9));
      expect(area.exactSquareInches, isNull);
    });

    test('an exact area too long to keep is an area that is not exact', () {
      final area = raised(
        const Length.exact(Rational(Rational.maxMagnitude, 7), unit: Unit.yard),
      );
      expect(area.exactSquareInches, isNull);
    });
  });
}
