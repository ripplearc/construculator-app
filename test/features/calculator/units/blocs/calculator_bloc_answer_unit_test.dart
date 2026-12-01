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
}
