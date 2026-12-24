import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../utils/calculator_test_harness.dart';

void main() {
  const banked = Tape(
    chips: [ResultChip(key: Tape.calcKey, value: Scalar(2))],
  );
  const stores = TradeStores(
    densities: [NamedDensity(name: 'concrete', poundsPerCubicYard: 4050)],
    rates: [CostRate(unit: RateUnit.squareFoot, dollars: 12.3)],
  );

  CalculatorState withTheCardUp(Quantity onDisplay) => CalculatorState(
    tape: Tape(
      chips: [ResultChip(key: Tape.calcKey, value: onDisplay)],
    ),
    stores: stores,
    bankedTape: banked,
    bankedSessionId: 'session-1',
  );

  Future<void> accept(CalculatorBloc bloc, String key) async {
    bloc.add(
      CalculatorSuggestionAccepted(
        bloc.state.suggestions.firstWhere((offer) => offer.key == key),
      ),
    );
    await bloc.stream.firstWhere((state) => state.labelKeyId == key);
  }

  group('A tap on a strip chip leaves the "Saved to history" card up (row '
      '609)', () {
    void leavesTheCardUp(
      String key, {
      required Quantity onDisplay,
      required String lands,
    }) => blocTest<CalculatorBloc, CalculatorState>(
      'the $key chip lands $lands and the card stays, until ⌫ closes it '
      '(row 56)',
      build: calculatorBlocForTests,
      seed: () => withTheCardUp(onDisplay),
      act: (bloc) async {
        expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
        await accept(bloc, key);
        expect(bloc.state.valueText, lands);
        expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
        expect(bloc.state.bankedTape, banked);
        expect(bloc.state.bankedSessionId, 'session-1');
        bloc.add(const CalculatorControlActioned(ControlAction.delete));
        await bloc.stream.firstWhere((state) => state.bankedTape == null);
      },
      verify: (bloc) => expect(bloc.state.toast, isNull),
    );

    leavesTheCardUp(
      MaterialWeight.key,
      onDisplay: const Volume(54, unit: Unit.yard),
      lands: '4.05 ton',
    );
    leavesTheCardUp(
      MaterialCost.key,
      onDisplay: const Area(
        16000 * 144 * Area.squareTicksPerSquareInch * 1.0,
        unit: Unit.foot,
      ),
      lands: '\$196,800.00',
    );
  });
}
