import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
        'cm' => current.pressUnit(Unit.centimetre),
        'mm' => current.pressUnit(Unit.millimetre),
        'm' => current.pressUnit(Unit.metre),
        'lbs' => current.pressUnit(Unit.pound),
        'kg' => current.pressUnit(Unit.kilogram),
        'ton' => current.pressUnit(Unit.ton),
        'bf' => current.pressUnit(Unit.boardFoot),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '×' => current.pressOperator(Operator.multiply),
        '÷' => current.pressOperator(Operator.divide),
        '=' => current.pressEquals(),
        '/' => current.typeFraction(),
        '⌫' => current.backspace(),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
          keyWantsUnit: !PlainNumberKeys.all.contains(
            key.substring(1, key.length - 1),
          ),
          readsDegrees: key == '[${PlainNumberKeys.pitch}]',
        ),
        _ => current.typeDigit(key),
      });
    }
    return current;
  }

  Quantity activeValueOf(Tape tape) => switch (tape.active) {
    final chip? => switch (chip.value(tape.parser)) {
      final value? => value,
      null => throw StateError('the active chip holds no value'),
    },
    null => throw StateError('the tape has no active chip'),
  };

  List<String> texts(Tape tape) => [
    for (final chip in tape.chips)
      switch (chip) {
        ValueChip(:final key, :final entry) => '${key ?? ''}${entry.text}',
        ResultChip(:final key) => key,
        ErrorChip(:final error) => error.name,
        BracketChip(:final expression) => expression,
      },
  ];

  group(
    'a converted length that was rounded is its own value (CA-1625; decision tree rows 335 and 755)',
    () {
      test(
        'row 335: a value typed after a converted length that was rounded is '
        'its own value: Width 18 Feet 8 Inch Yards, then 22 Feet × 1 = is Calc '
        '22ft 0in, never 40ft 8in',
        () {
          final tape = press(
            const Tape(),
            '[Width] 1 8 ft 8 in yd 2 2 ft × 1 =',
          );
          expect(texts(tape), ['Width6.222yd', '22ft', '1', 'Calc']);
          expect(
            const QuantityFormatter().format(
              (tape.chips.last as ResultChip).value,
            ),
            '22ft 0in',
          );
        },
      );

      test('row 335: a rounded length takes no more digits whatever the unit, '
          'while one shown exactly and a typed compound still do', () {
        for (final (keys, chips) in const [
          ('5 ft yd 2 ft', ['1.667yd', '2ft']),
          ('1 m ft 8 in', ['3ft 3.37in', '8in']),
          ('5 ft + 5 ft yd 2 ft', ['5ft', '1.667yd', '2ft']),
          ('1 8 ft yd 2 ft', ['6yd 2ft']),
          ('5 yd ft 8 in', ['15ft 8in']),
          ('3 yd 2 ft', ['3yd 2ft']),
          ('1 2 ft 5 in', ['12ft 5in']),
        ]) {
          expect(texts(press(const Tape(), keys)), chips, reason: keys);
        }
      });

      test('row 335: a length the strip converted is not a typed start either, '
          'and ⌫ makes it one again', () {
        final feet = press(const Tape(), '5 ft');
        final converted = changed(
          feet.acceptConversion(
            const Length(5 * Length.ticksPerFoot, unit: Unit.yard),
            holdsLengthOnly: false,
            takesAGrade: false,
          ),
        );
        expect(texts(converted), ['1.67yd']);
        expect(texts(press(converted, '2 ft')), ['1.67yd', '2ft']);
        expect(texts(press(converted, '⌫ 5')), ['1.675']);
      });

      test('row 335: a value after a converted weight, area or volume was '
          'never joined to it, and each keeps its own chip', () {
        for (final (keys, chips) in const [
          ('2 0 0 0 lbs ton 5 lbs', ['1ton', '5lbs']),
          ('5 lbs kg 3 lbs', ['2.268kg', '3lbs']),
          ('1 0 ft ft yd 2 2 ft', ['1.111yd²', '22ft']),
          ('1 0 ft ft ft yd 5 in', ['0.3704yd³', '5in']),
          ('1 0 0 bf ft 5 in', ['8.3333ft³', '5in']),
        ]) {
          expect(texts(press(const Tape(), keys)), chips, reason: keys);
        }
      });

      test('row 335: inside an open bracket the second value is refused with '
          '"Add an operator first", as after 3/4in', () {
        final open = press(changed(const Tape().pressBracket()), '5 ft yd');
        expect(
          open.typeDigit('2'),
          const TapeRefused(TapeRefusal.addAnOperatorFirst),
        );
      });

      test('row 755: ⌫ on the only character typed after a rounded length '
          'takes that chip away and the length is active again, so × 22 Feet '
          '= reads 410.67ft²', () {
        final converted = press(const Tape(), '1 8 ft 8 in yd');
        final restored = press(converted, '1 ⌫');
        expect(texts(restored), ['6.222yd']);
        expect(activeValueOf(restored), const Length(14336, unit: Unit.yard));
        final product = press(restored, '× 2 2 ft =');
        expect(texts(product), ['6.222yd', '22ft', 'Calc']);
        expect(
          const QuantityFormatter().format(
            (product.chips.last as ResultChip).value,
          ),
          '410.67ft²',
        );
      });

      test('row 755: ⌫ keeps the chip while more than one character is left, '
          'or it holds an operator or a name', () {
        for (final (keys, chips) in const [
          ('5 ft yd 1 2 ⌫', ['1.667yd', '1']),
          ('5 ft yd + 1 ⌫', ['1.667yd', '']),
          ('5 ft yd [Width] 1 ⌫', ['1.667yd', 'Width']),
          ('3 / 4 in 5 ⌫', ['3/4in']),
        ]) {
          expect(texts(press(const Tape(), keys)), chips, reason: keys);
        }
      });

      test('row 755: ⌫ on the only character of a chip that is edited keeps '
          'the chip open for the new number, and 3 makes it a 3', () {
        final typed = press(const Tape(), '5 ft yd 1');
        final emptied = press(changed(typed.tapChip(1)), '⌫');
        expect(texts(emptied), ['1.667yd', '']);
        expect(texts(press(emptied, '3')), ['1.667yd', '3']);
      });
    },
  );
}
