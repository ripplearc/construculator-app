import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../utils/calculator_test_harness.dart';

void main() {
  /// The tape after [keys] pressed on the engine directly.
  Tape pressed(String keys) {
    var current = const Tape();
    for (final key in keys.split(' ')) {
      final outcome = switch (key) {
        'ft' => current.pressUnit(Unit.foot),
        '×' => current.pressOperator(Operator.multiply),
        '÷' => current.pressOperator(Operator.divide),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '=' => current.pressEquals(),
        '⌫' => current.backspace(),
        '(' => current.pressBracket(),
        _ when key.startsWith('tap:') => current.tapChip(
          int.parse(key.substring(4)),
        ),
        _ => current.typeDigit(key),
      };
      if (outcome case TapeChanged(:final tape)) current = tape;
    }
    return current;
  }

  CalculatorState tapeState(Tape tape) => CalculatorState(tape: tape);

  void type(CalculatorBloc bloc, String keys) {
    for (final key in keys.split(' ')) {
      bloc.add(switch (key) {
        'ft' => const CalculatorUnitSelected(Unit.foot),
        '×' => const CalculatorOperatorPressed(Operator.multiply),
        '÷' => const CalculatorOperatorPressed(Operator.divide),
        '+' => const CalculatorOperatorPressed(Operator.add),
        '−' => const CalculatorOperatorPressed(Operator.subtract),
        '=' => const CalculatorEqualsPressed(),
        '(' => const CalculatorControlActioned(ControlAction.paren),
        '⌫' => const CalculatorControlActioned(ControlAction.delete),
        _ when key.startsWith('tap:') => CalculatorChipTapped(
          int.parse(key.substring(4)),
        ),
        _ => CalculatorDigitPressed(key),
      });
    }
  }

  group('CA-1600: a bracket that divides by zero raises "Division by '
      'zero" over "Press ⌫ until the 0 is gone. Type another number, then '
      'press ( )." and stays open (Section 5, "An error inside a '
      'bracket"; decision tree row 303)', () {
    const alert = CalculatorBracketDividesByZeroToast();

    blocTest<CalculatorBloc, CalculatorState>(
      '( 1 ÷ 0 then = = ⌫ 4 =: each = raises the Alert over the same '
      'tape, ⌫ closes it and takes the 0, and = then lands Calc 0.25',
      build: calculatorBlocForTests,
      act: (bloc) => type(bloc, '( 1 ÷ 0 = = ⌫ 4 ='),
      skip: 4,
      expect: () => containsAllInOrder([
        for (final raised in [1, 2])
          tapeState(pressed('( 1 ÷ 0')).copyWith(
            refusal: () => pressed('( 1 ÷ 0').pressEquals(),
            toastsRaised: raised,
          ),
        tapeState(pressed('( 1 ÷ 0 ⌫')).copyWith(toastsRaised: 2),
        tapeState(pressed('( 1 ÷ 0 ⌫ 4')).copyWith(toastsRaised: 2),
        tapeState(pressed('( 1 ÷ 0 ⌫ 4 =')).copyWith(toastsRaised: 2),
      ]),
      verify: (bloc) {
        expect(bloc.state.toast, isNull);
        expect(bloc.state.valueText, '0.25');
      },
    );

    for (final (open, key) in const [
      ('( 1 ÷ 0', '='),
      ('( 1 ÷ 0', '('),
      ('( 1 ÷ 0', 'tap:0'),
      ('( 0 ÷ 0', '='),
      ('( 1 ÷ 0 0', '='),
      ('( 1 ÷ 0 . 0', '='),
      ('( 2 ft ÷ 0', '='),
      ('( 5 ft ÷ 0 ft', '='),
      ('( 5 ÷ 0 + 3', '='),
      ('( 1 ÷ 0 + 2 ft', '='),
      ('2 + ( 5 ÷ 0', '='),
      ('5 ÷ ( 1 ÷ 0', '='),
      ('( 4 ÷ 2 ( ⌫ ⌫ 0', '='),
      ('( 4 ÷ 2 ( × 3 = tap:0 ⌫ 0', '='),
      ('( 4 ÷ 2 ( × 3 = tap:0 ⌫ 0', '('),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        '$open then $key raises it and leaves the tape as it was',
        build: calculatorBlocForTests,
        act: (bloc) => type(bloc, '$open $key'),
        verify: (bloc) {
          expect(bloc.state.toast, alert);
          expect(bloc.state.tape, pressed(open));
          expect(bloc.state.tape.openBracket, isNotNull);
        },
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      '( 5 ÷ ( 2 − 2 then =: the second ( is refused and opens nothing, '
      'so the bracket is 5 ÷ 2 − 2 and = lands Calc 0.5 with no Alert',
      build: calculatorBlocForTests,
      act: (bloc) => type(bloc, '( 5 ÷ ( 2 − 2 ='),
      verify: (bloc) {
        expect(bloc.state.toast, isNull);
        expect(bloc.state.tape, pressed('( 5 ÷ 2 − 2 ='));
        expect(bloc.state.valueText, '0.5');
      },
    );

    for (final keys in const ['5 ÷ ( 2 − 2 =', '1 ÷ 0 =']) {
      blocTest<CalculatorBloc, CalculatorState>(
        '$keys lands the error chip outside the bracket, without this '
        'Alert',
        build: calculatorBlocForTests,
        act: (bloc) => type(bloc, keys),
        verify: (bloc) {
          expect(
            bloc.state.tape.chips,
            contains(const ErrorChip(CalculationError.divisionByZero)),
          );
          expect(bloc.state.tape.openBracket, isNull);
          expect(bloc.state.toast, isNull);
        },
      );
    }
  });
}
