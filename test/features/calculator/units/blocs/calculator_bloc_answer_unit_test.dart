import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/calculator_test_harness.dart';

void main() {
  /// The tape after [keys] pressed on the engine directly.
  Tape pressed(String keys) {
    var current = const Tape();
    for (final key in keys.split(' ')) {
      final outcome = switch (key) {
        'in' => current.pressUnit(Unit.inch),
        'yd' => current.pressUnit(Unit.yard),
        '+' => current.pressOperator(Operator.add),
        '×' => current.pressOperator(Operator.multiply),
        '=' => current.pressEquals(),
        _ => current.typeDigit(key),
      };
      if (outcome case TapeChanged(:final tape)) current = tape;
    }
    return current;
  }

  List<String> row2(CalculatorState state) => [
    for (final suggestion in state.conversions) suggestion.text,
  ];

  blocTest<CalculatorBloc, CalculatorState>(
    'CA-1444: a chain of yards alone answers in yards on the value row '
    '(product manager decision of 6 November 2026)',
    build: calculatorBlocForTests,
    act: (bloc) => bloc
      ..add(const CalculatorDigitPressed('3'))
      ..add(const CalculatorUnitSelected(Unit.yard))
      ..add(const CalculatorOperatorPressed(Operator.add))
      ..add(const CalculatorDigitPressed('2'))
      ..add(const CalculatorUnitSelected(Unit.yard))
      ..add(const CalculatorEqualsPressed()),
    verify: (bloc) {
      expect(bloc.state.valueText, '5yd');
      expect(bloc.state.tape, pressed('3 yd + 2 yd ='));
    },
  );

  test('2 Inch Inch × 3 = reads 0.04ft² with 6in² on row 2, and '
      '50 Inch Inch × 9 Inch = reads 450in³ with 0.26ft³ on row 2 '
      '(rows 336 and 589)', () {
    final scaled = CalculatorState(tape: pressed('2 in in × 3 ='));
    expect(scaled.valueText, '0.04ft²');
    expect(row2(scaled), contains('6in²'));
    final volume = CalculatorState(tape: pressed('5 0 in in × 9 in ='));
    expect(volume.valueText, '450in³');
    expect(row2(volume), contains('0.26ft³'));
  });
}
