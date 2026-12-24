import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a rise that the Inch key wrote with whole inches and a fraction reads '
      'as a rise per 12in: 200mm is 7-7/8in/12in (rule N7)', () {
    Tape changed(TapeOutcome outcome) {
      if (outcome case TapeChanged(:final tape)) return tape;
      throw StateError('expected the tape to change, got $outcome');
    }

    var tape = changed(
      const Tape().pressFunctionKey(
        PlainNumberKeys.pitch,
        keyWantsUnit: false,
        readsDegrees: true,
      ),
    );
    for (final digit in ['2', '0', '0']) {
      tape = changed(tape.typeDigit(digit));
    }
    tape = changed(tape.pressUnit(Unit.millimetre));
    tape = changed(tape.pressUnit(Unit.inch));
    expect(CalculatorState(tape: tape).valueText, '7-7/8in/12in');
  });
}
