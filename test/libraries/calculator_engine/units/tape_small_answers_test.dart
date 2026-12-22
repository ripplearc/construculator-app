import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  Tape press(String keys) {
    var tape = const Tape();
    for (final key in keys.split(' ')) {
      tape = changed(switch (key) {
        'mm' => tape.pressUnit(Unit.millimetre),
        'm' => tape.pressUnit(Unit.metre),
        'lbs' => tape.pressUnit(Unit.pound),
        'kg' => tape.pressUnit(Unit.kilogram),
        'ton' => tape.pressUnit(Unit.ton),
        '+' => tape.pressOperator(Operator.add),
        '−' => tape.pressOperator(Operator.subtract),
        '=' => tape.pressEquals(),
        _ => tape.typeDigit(key),
      });
    }
    return tape;
  }

  String landed(String keys) => switch (press(keys).chips.last) {
    ResultChip(:final value) => formatter.format(value),
    final last => throw StateError('no result, the tape ends on $last'),
  };

  group('CA-1639: an answer below the smallest step its unit shows is in '
      'words (number display rules of 17 December 2026, rule B8)', () {
    test('a hundred-thousandth of a pound, a kilogram or a ton reads Under '
        '0.0001, below zero it reads Below zero, and a true zero reads 0', () {
      for (final (unit, written) in [
        ('lbs', 'lbs'),
        ('kg', 'kg'),
        ('ton', ' ton'),
      ]) {
        expect(
          landed('5 $unit − 4 . 9 9 9 9 9 $unit ='),
          'Under 0.0001$written',
        );
        expect(landed('4 . 9 9 9 9 9 $unit − 5 $unit ='), 'Below zero');
        expect(landed('5 $unit − 5 $unit ='), '0$written');
      }
    });

    test('0.01mm in metres is under the step of a metre, and a number in '
        'millimetres', () {
      expect(landed('5 m − 4 . 9 9 9 9 9 m ='), 'Under 0.0001m');
      expect(landed('5 mm − 4 . 9 9 mm ='), '0.01mm');
    });
  });
}
