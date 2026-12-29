import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/calculator_bloc_test_setup.dart';
import '../../utils/calculator_test_harness.dart';

void main() {
  setUpCalculatorBloc();

  final labels = CalculatorLabelFormatter(AppLocalizationsEn());
  const metric = CalculatorPreferences(system: MeasurementSystem.metric);
  const perSquareFoot = CostRate(unit: RateUnit.squareFoot, dollars: 12.3);
  const perSquareMetre = CostRate(unit: RateUnit.squareMetre, dollars: 132);
  const perCubicYard = CostRate(unit: RateUnit.cubicYard, dollars: 150);

  Tape inAcres(String keys) => switch (pressed(keys).pressUnit(Unit.acre)) {
    TapeChanged(:final tape) => tape,
    final refused => throw StateError('acre was refused: $refused'),
  };

  /// The text of the Cost chip on row 1 while [tape] is on the display, or
  /// `null` when the strip has none.
  String? costChip(Tape tape, List<CostRate> rates) =>
      CalculatorState(
            tape: tape,
            stores: TradeStores(rates: rates),
          ).suggestions
          .where((chip) => chip.kind == CalculatorSuggestionKind.cost)
          .map(labels.suggestionText)
          .firstOrNull;

  group('the Cost chip names the price of the unit on screen (CA-1642)', () {
    test('a converted price has the typed price next to it, and a typed price '
        'stands alone: 2ft³, 2yd³ and 2in²', () {
      expect(
        costChip(pressed('2 ft ft ft'), const [perCubicYard]),
        '\$11.11 (\$5.5556/ft³ (from your \$150.00/yd³))',
      );
      expect(
        costChip(pressed('2 yd yd yd'), const [perCubicYard]),
        '\$300.00 (\$150.00/yd³)',
      );
      expect(
        costChip(pressed('2 in in'), const [perSquareFoot]),
        '\$0.17 (\$0.0854/in² (from your \$12.30/ft²))',
      );
    });

    test('a typed price shows as typed, a converted one with four decimals: '
        '\$12.34567/ft² on 2ft² and on 1yd²', () {
      const rates = [CostRate(unit: RateUnit.squareFoot, dollars: 12.34567)];

      expect(costChip(pressed('2 ft ft'), rates), '\$24.69 (\$12.34567/ft²)');
      expect(
        costChip(pressed('1 yd yd'), rates),
        '\$111.11 (\$111.111/yd² (from your \$12.34567/ft²))',
      );
    });

    test('a price too small to write is in words: 2in² from '
        '\$0.00005/ft²', () {
      expect(
        costChip(pressed('2 in in'), const [
          CostRate(unit: RateUnit.squareFoot, dollars: 0.00005),
        ]),
        '<\$0.01 (Under \$0.000001/in² (from your \$0.00005/ft²))',
      );
    });

    test('two chips with the same converted price from two typed prices are '
        'two different chips', () {
      CalculatorSuggestion chip(String typedPrice) => CalculatorSuggestion(
        key: MaterialCost.key,
        value: const Money(1111),
        text: '\$11.11',
        kind: CalculatorSuggestionKind.cost,
        basis: '\$5.5556/ft³',
        typedPrice: typedPrice,
      );

      expect(chip('\$150.00/yd³'), chip('\$150.00/yd³'));
      expect(chip('\$150.00/yd³'), isNot(chip('\$196.19/m³')));
    });

    blocTest<CalculatorBloc, CalculatorState>(
      'the Yards key changes the chip with the number: 2ft³ becomes 0.074yd³, '
      'which costs \$11.10 at \$150.00/yd³',
      build: () => bloc,
      seed: () => CalculatorState(
        tape: pressed('2 ft ft ft'),
        stores: const TradeStores(rates: [perCubicYard]),
      ),
      act: (bloc) => bloc.add(const CalculatorUnitSelected(Unit.yard)),
      verify: (bloc) => expect(
        costChip(bloc.state.tape, const [perCubicYard]),
        '\$11.10 (\$150.00/yd³)',
      ),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a new System of units in Settings changes the chip with the number: 20.76ft² '
      'becomes 1.93m², which costs \$254.76 at \$132.00/m²',
      build: () => bloc,
      seed: () => CalculatorState(tape: pressed('1 m m + 1 0 ft ft =')),
      act: (bloc) => bloc.add(const CalculatorPreferencesArrived(metric)),
      verify: (bloc) {
        const rates = [perSquareFoot, perSquareMetre];
        expect(
          costChip(pressed('1 m m + 1 0 ft ft ='), rates),
          '\$255.35 (\$12.30/ft²)',
        );
        expect(costChip(bloc.state.tape, rates), '\$254.76 (\$132.00/m²)');
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'an accepted cost stays \$255.35 after a new System of units in Settings '
      'and a later unit key',
      build: () => bloc,
      seed: () => CalculatorState(
        tape: pressed('1 m m + 1 0 ft ft ='),
        stores: const TradeStores(rates: [perSquareFoot, perSquareMetre]),
      ),
      act: (bloc) => bloc
        ..add(CalculatorSuggestionAccepted(bloc.state.suggestions.first))
        ..add(const CalculatorPreferencesArrived(metric))
        ..add(const CalculatorUnitSelected(Unit.yard)),
      verify: (bloc) {
        final state = bloc.state;
        final cost = state.tape.chips.last as ResultChip;

        expect(state.tape.preferences.system, MeasurementSystem.metric);
        expect(cost.key, MaterialCost.key);
        expect(cost.rate, perSquareFoot);
        expect(state.valueText, '\$255.35');
      },
    );
  });

  group('the Cost key on a value with no price per its unit is refused with '
      'a red Alert that says which key helps (CA-1642)', () {
    for (final (name, tape, body) in [
      (
        '0.3673acre',
        inAcres('2 0 0 ft × 8 0 ft ='),
        'The app has no price per acre. Press Feet for 16,000ft², then press '
            'Cost.',
      ),
      (
        '2,000in³',
        pressed('1 0 0 in in in × 2 0 ='),
        'The app has no price per in³. Press Feet for 1.16ft³, then press '
            'Cost.',
      ),
      (
        'an area above the limit in ft²',
        pressed('× 2 =', tape: inAcres('4 9 9 9 ft × 4 0 0 0 ft =')),
        'The app has no price per acre. Press Yards for 4,443,555.56yd², '
            'then press Cost.',
      ),
      (
        'an area above the limit in ft² and in yd²',
        pressed('× 1 0 =', tape: inAcres('4 9 9 9 ft × 4 0 0 0 ft =')),
        'The app has no price per acre.',
      ),
      (
        'an in³ value too small to write in ft³',
        pressed('0 . 0 1 in in in'),
        'The app has no price per in³. Press Feet, then press Cost.',
      ),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        name,
        build: () => bloc,
        seed: () => CalculatorState(
          tape: tape,
          stores: const TradeStores(rates: [perSquareFoot, perCubicYard]),
        ),
        act: (bloc) => bloc.add(const CalculatorKeySelected('Cost')),
        verify: (bloc) {
          expect(bloc.state.tape, tape, reason: 'the tape stays as it was');
          expect(costChip(tape, const [perSquareFoot, perCubicYard]), isNull);
          final toast = bloc.state.toast!;
          expect(toast, isA<CalculatorNoPriceToast>());
          expect(labels.toastTitle(toast), 'Last Cost press did nothing');
          expect(labels.toastBody(toast), body);
        },
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'after the Feet key the Alert names, the strip offers the cost: '
      '16,000ft² is \$196,800.00',
      build: calculatorBlocForTests,
      seed: () => CalculatorState(tape: inAcres('2 0 0 ft × 8 0 ft =')),
      act: (bloc) => bloc
        ..add(const CalculatorKeySelected('Cost'))
        ..add(const CalculatorUnitSelected(Unit.foot)),
      verify: (bloc) {
        expect(bloc.state.valueText, '16,000ft²');
        expect(
          costChip(bloc.state.tape, const [perSquareFoot]),
          '\$196,800.00 (\$12.30/ft²)',
        );
      },
    );

    test('two Alerts are equal only for the same unit, key and amount', () {
      const alert = CalculatorNoPriceToast(
        unitText: 'acre',
        key: Unit.foot,
        amountText: '16,000ft²',
      );

      expect(
        alert,
        isNot(const CalculatorNoPriceToast(unitText: 'acre', key: Unit.foot)),
      );
      expect(
        alert,
        isNot(
          const CalculatorNoPriceToast(
            unitText: 'in³',
            key: Unit.foot,
            amountText: '16,000ft²',
          ),
        ),
      );
      expect(
        const CalculatorNoPriceToast(unitText: 'acre', key: Unit.foot),
        isNot(const CalculatorNoPriceToast(unitText: 'acre', key: Unit.yard)),
      );
    });
  });
}
