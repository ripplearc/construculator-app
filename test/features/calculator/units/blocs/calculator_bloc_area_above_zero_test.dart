import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../utils/calculator_test_harness.dart';

void main() {
  Tape pressed(String keys) {
    var tape = const Tape();
    for (final key in keys.split(' ')) {
      final outcome = switch (key) {
        '(' => tape.pressBracket(),
        'ft' => tape.pressUnit(Unit.foot),
        '−' => tape.pressOperator(Operator.subtract),
        _ => tape.typeDigit(key),
      };
      if (outcome case TapeChanged(tape: final next)) {
        tape = next;
      } else {
        fail('$key in "$keys" was refused: $outcome');
      }
    }
    return tape;
  }

  void press(CalculatorBloc bloc, String keys) {
    for (final key in keys.split(' ')) {
      bloc.add(switch (key) {
        '(' => const CalculatorControlActioned(ControlAction.paren),
        'ft' => const CalculatorUnitSelected(Unit.foot),
        '−' => const CalculatorOperatorPressed(Operator.subtract),
        _ when key.startsWith('[') => CalculatorKeySelected(
          key.substring(1, key.length - 1),
        ),
        _ => CalculatorDigitPressed(key),
      });
    }
  }

  for (final key in ['Drywal', 'Msnry', 'Cost']) {
    blocTest<CalculatorBloc, CalculatorState>(
      '( 0 Feet Feet − 12 Feet Feet ) then $key, with no = pressed, is '
      'refused with "Area must be more than zero" and no chip lands '
      '(row 641)',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final told = bloc.stream.firstWhere((state) => state.toast != null);
        press(bloc, '( 0 ft ft − 1 2 ft ft ( [$key]');
        await told;
      },
      verify: (bloc) {
        expect(bloc.state.toast, const CalculatorAreaMoreThanZeroToast());
        expect(bloc.state.tape, pressed('( 0 ft ft − 1 2 ft ft ('));
      },
    );
  }
}
