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
        'yd' => current.pressUnit(Unit.yard),
        '×' => current.pressOperator(Operator.multiply),
        '=' => current.pressEquals(),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
        ),
        _ => current.typeDigit(key),
      };
      if (outcome case TapeChanged(:final tape)) current = tape;
    }
    return current;
  }

  group('E1 (CA-1067): the implications rung as the state reads it, the '
      'weights of a volume (rule 4.4; term 2.10)', () {
    const densities = [
      NamedDensity(name: 'concrete', poundsPerCubicYard: 4050),
      NamedDensity(name: 'gravel', poundsPerCubicYard: 3000),
    ];

    CalculatorState weighed(String keys) => CalculatorState(
      tape: pressed(keys),
      stores: const TradeStores(densities: densities),
    );

    test('= does not land the weight that leads the strip after a result: '
        '2yd × 3yd × 4yd = offers Weight, and = lands nothing (term 2.15)', () {
      final state = weighed('2 yd × 3 yd × 4 yd =');

      expect(
        state.suggestions.first.kind,
        CalculatorSuggestionKind.materialWeight,
      );
      expect(state.equalsLands, isNull);
    });

    test('a volume on the display offers its weight in the first stored '
        'material, the chip naming the material it used, with the '
        'volume\'s conversions on row 2 (term 2.10; Section 9; decision '
        'tree row 509)', () {
      final state = weighed('2 yd yd yd');

      expect(
        [for (final s in state.suggestions) (s.key, s.kind, s.text, s.basis)],
        [
          (
            'Weight',
            CalculatorSuggestionKind.materialWeight,
            '4.05 ton',
            'concrete',
          ),
        ],
      );
      expect(
        state.suggestions.first.weight,
        isA<MaterialWeight>().having(
          (weight) => weight.density,
          'density',
          densities.first,
        ),
      );
      expect(
        [for (final s in state.conversions) s.text],
        ['54ft³', '1.53m³', '648bf'],
      );
      expect(state.ladderTrace.last.rung, LadderRung.implications);
      expect(state.equalsKeyId, 'Weight');
      expect(state.showsStripPlaceholder, isFalse);
    });

    test('a volume whose weights pass 19,999,999.99 ton offers no weight, '
        'while its cost is shortened (Section 5, "Too large")', () {
      final state = CalculatorState(
        tape: pressed('1 9 9 9 9 9 9 9 yd yd yd'),
        stores: const TradeStores(
          densities: densities,
          rates: [CostRate(unit: RateUnit.cubicYard, dollars: 150)],
        ),
      );

      expect(
        [for (final s in state.suggestions) (s.key, s.text)],
        [('Cost', '\$3.0B')],
      );
      expect(
        [
          for (final s in weighed('9 8 7 6 5 4 3 yd yd yd').suggestions)
            (s.text, s.basis),
        ],
        [('19,999,999.58 ton', 'concrete')],
        reason: 'under the limit it is written in full',
      );
    });

    test('with no density stored a volume has only its conversions, and a '
        'length is never weighed', () {
      expect(CalculatorState(tape: pressed('2 yd yd yd')).suggestions, isEmpty);
      expect(weighed('2 yd').suggestions, isEmpty);
    });

    blocTest<CalculatorBloc, CalculatorState>(
      'accepting a weight lands it as a result under Weight, as the pill '
      'will recount it later (Section 9, "Weight")',
      build: calculatorBlocForTests,
      seed: () => weighed('2 yd yd yd'),
      act: (bloc) =>
          bloc.add(CalculatorSuggestionAccepted(bloc.state.suggestions.first)),
      verify: (bloc) {
        final state = bloc.state;
        expect(
          state.tape.chips.last,
          ResultChip(
            key: MaterialWeight.key,
            value: const Weight(810000, unit: Unit.ton),
            density: densities.first,
          ),
        );
        expect(state.labelKeyId, MaterialWeight.key);
        expect(state.valueText, '4.05 ton');
        expect(
          [for (final s in state.suggestions) (s.text, s.basis)],
          [('3 ton', 'gravel'), ('2.7 ton', 'sand')],
          reason: 'the other materials answer the same volume (row 509)',
        );
      },
    );

    const rates = [
      CostRate(unit: RateUnit.squareFoot, dollars: 12.3),
      CostRate(unit: RateUnit.cubicYard, dollars: 150, wastePercent: 7),
    ];

    CalculatorState priced(String keys) => CalculatorState(
      tape: pressed(keys),
      stores: const TradeStores(densities: densities, rates: rates),
    );

    test('a priced value on the display offers its cost at the stored '
        'rate of its unit, the chip naming the rate it used, before the '
        'weights (E1, CA-1067; Section 9, "Cost"; rows 231 and 233)', () {
      final area = priced('2 0 0 ft × 8 0 ft =');
      expect(
        [for (final s in area.suggestions) (s.key, s.kind, s.text, s.basis)],
        [
          (
            'Cost',
            CalculatorSuggestionKind.cost,
            '\$196,800.00',
            '\$12.30/ft²',
          ),
        ],
      );
      expect(
        area.suggestions.single.cost,
        isA<MaterialCost>().having((cost) => cost.rate, 'rate', rates.first),
      );
      expect(
        area.equalsKeyId,
        isNull,
        reason: '= after a result lands nothing',
      );

      final volume = priced('2 yd yd yd');
      expect(volume.equalsKeyId, 'Cost');
      expect(
        [for (final s in volume.suggestions) (s.key, s.text, s.basis)],
        [
          ('Cost', '\$321.00', '\$150.00/yd³'),
          ('Weight', '4.05 ton', 'concrete'),
        ],
      );
      expect(priced('[Length] 2 2 ft').suggestions, isEmpty);
    });

    blocTest<CalculatorBloc, CalculatorState>(
      'accepting a cost lands it as a result under Cost with the rate it '
      'was priced at, which its pills state, and the 16,000ft² it was priced '
      'from (walkthrough 20.1)',
      build: calculatorBlocForTests,
      seed: () => priced('2 0 0 ft × 8 0 ft ='),
      act: (bloc) =>
          bloc.add(CalculatorSuggestionAccepted(bloc.state.suggestions.first)),
      verify: (bloc) {
        final state = bloc.state;
        expect(
          state.tape.chips.last,
          const ResultChip(
            key: MaterialCost.key,
            value: Money(19680000),
            pricedFrom: PricedQuantity(Area(9437184000, unit: Unit.foot)),
            rate: CostRate(unit: RateUnit.squareFoot, dollars: 12.3),
          ),
        );
        expect(state.labelKeyId, MaterialCost.key);
        expect(state.valueText, '\$196,800.00');
        expect(state.suggestions, isEmpty);
      },
    );
  });

  group('E1 (CA-1067): the bloc watches the store for the volume on the '
      'display', () {
    void type(CalculatorBloc bloc, String keys) {
      for (final key in keys.split(' ')) {
        bloc.add(switch (key) {
          'yd' => const CalculatorUnitSelected(Unit.yard),
          'C' => const CalculatorControlActioned(ControlAction.clearAll),
          _ => CalculatorDigitPressed(key),
        });
      }
    }

    /// Runs [act] and waits for the first state after it that [holds],
    /// listening before the act so that no state is missed.
    Future<void> until(
      CalculatorBloc bloc,
      bool Function(CalculatorState state) holds,
      void Function() act,
    ) async {
      final arrived = bloc.stream.firstWhere(holds);
      act();
      await arrived;
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'the store answers behind the key that puts a volume on the display '
      'too, with its densities, so the weights reach the strip (E1, the '
      'implications rung; term 2.10); C takes them away with the volume',
      build: calculatorBlocForTests,
      act: (bloc) async {
        await until(
          bloc,
          (state) => state.suggestions.isNotEmpty,
          () => type(bloc, '2 yd yd yd'),
        );
        expect(bloc.state.volumeForWeights, isNotNull);
        expect(
          [for (final s in bloc.state.suggestions) (s.key, s.text, s.basis)],
          [('Weight', '4.05 ton', 'concrete')],
        );
        await until(
          bloc,
          (state) => state.stores == const TradeStores(),
          () => type(bloc, 'C'),
        );
      },
      verify: (bloc) {
        expect(bloc.state.volumeForWeights, isNull);
        expect(bloc.state.suggestions, isEmpty);
      },
    );
  });
}
