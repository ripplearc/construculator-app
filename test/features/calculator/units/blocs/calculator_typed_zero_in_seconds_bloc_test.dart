import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../utils/calculator_test_harness.dart';

void main() {
  void type(CalculatorBloc bloc, String keys) {
    for (final key in keys.split(' ')) {
      bloc.add(switch (key) {
        'DMS' => const CalculatorKeySelected('DMS'),
        '+' => const CalculatorOperatorPressed(Operator.add),
        '=' => const CalculatorEqualsPressed(),
        '⌫' => const CalculatorControlActioned(ControlAction.delete),
        _ => CalculatorDigitPressed(key),
      });
    }
  }

  blocTest<CalculatorBloc, CalculatorState>(
    '38 [D:M:S] 30 . 0 5 + ⌫ shows 38°30′05″ with the typed 0, and a 3 '
    'then reads "Seconds have two digits" (CA-1585; rule 4.10)',
    build: calculatorBlocForTests,
    act: (bloc) async {
      final told = bloc.stream.firstWhere((state) => state.toast != null);
      type(bloc, '3 8 DMS 3 0 . 0 5 + ⌫ 3');
      await told;
    },
    verify: (bloc) {
      expect(bloc.state.valueText, '38°30\'05"');
      expect(bloc.state.toast, const CalculatorSecondsTwoDigitsToast());
      expect(bloc.state.toastsRaised, 1);
    },
  );

  for (final (keys, shown) in [
    ('3 8 DMS 3 0 =', '38°30\'00"'),
    ('3 8 DMS 3 0 = ⌫', '38°3\'00"'),
    ('3 8 DMS 3 0 = ⌫ ⌫', '38°'),
    ('3 8 DMS 3 0 . 0 0 = ⌫', '38°30\'0"'),
  ]) {
    blocTest<CalculatorBloc, CalculatorState>(
      'every ⌫ after = on an angle shows on the screen (row 303): $keys reads '
      '$shown',
      build: calculatorBlocForTests,
      act: (bloc) => type(bloc, keys),
      verify: (bloc) => expect(bloc.state.valueText, shown),
    );
  }
}
