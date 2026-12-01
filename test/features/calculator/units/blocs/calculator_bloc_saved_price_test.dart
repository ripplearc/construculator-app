import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/testing/fake_calculator_rates_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../utils/calculator_test_harness.dart';

/// The bloc over the rates store (CA-1633): a price the user saved reaches
/// the strip as the Cost chip, and with none saved no cost shows.
void main() {
  late FakeCalculatorRatesRepository rates;
  late CalculatorTestHarness harness;

  setUp(() {
    rates = FakeCalculatorRatesRepository();
    addTearDown(rates.dispose);
  });

  void press(CalculatorBloc bloc, String keys) {
    for (final key in keys.split(' ')) {
      bloc.add(switch (key) {
        'ft' => const CalculatorUnitSelected(Unit.foot),
        'yd' => const CalculatorUnitSelected(Unit.yard),
        'acre' => const CalculatorUnitSelected(Unit.acre),
        'm' => const CalculatorUnitSelected(Unit.metre),
        '×' => const CalculatorOperatorPressed(Operator.multiply),
        '+' => const CalculatorOperatorPressed(Operator.add),
        '=' => const CalculatorEqualsPressed(),
        'C' => const CalculatorControlActioned(ControlAction.clearAll),
        _ => CalculatorDigitPressed(key),
      });
    }
  }

  Future<void> answered(CalculatorBloc bloc, String keys) async {
    press(bloc, keys);
    await pumpEventQueue();
  }

  List<String> costs(CalculatorBloc bloc) => [
    for (final chip in bloc.state.suggestions)
      if (chip.kind == CalculatorSuggestionKind.cost)
        '${chip.text} (${chip.basis})',
  ];

  // TODO: [CA-1569] The chip "Tap to add your price" (row 593) comes with the
  // price sheet. https://ripplearc.youtrack.cloud/issue/CA-1569
  blocTest<CalculatorBloc, CalculatorState>(
    'a new account sees no cost for 200 Feet × 80 Feet = and = lands nothing, '
    'until the user saves \$12.30/ft²; a volume still has no cost (row 593)',
    build: () => calculatorBlocForTests(rates: rates),
    act: (bloc) async {
      await answered(bloc, '2 0 0 ft × 8 0 ft =');
      expect(bloc.state.stores.densities, isNotEmpty);
      expect(costs(bloc), isEmpty);
      await answered(bloc, '=');
      expect(bloc.state.tape.chips, hasLength(3));

      await rates.updateRate(
        const StoredRate(unit: RateUnit.squareFoot, dollars: 12.3),
      );
      await pumpEventQueue();
      expect(costs(bloc), ['\$196,800.00 (\$12.30/ft²)']);

      await answered(bloc, 'C 2 yd yd yd');
    },
    verify: (bloc) {
      expect(costs(bloc), isEmpty);
      expect(
        bloc.state.suggestions.map((chip) => chip.kind),
        everyElement(CalculatorSuggestionKind.materialWeight),
      );
    },
  );

  blocTest<CalculatorBloc, CalculatorState>(
    'a new price replaces the saved one at once, and the last of three saved '
    'in a row stays (row 627)',
    build: () => calculatorBlocForTests(rates: rates),
    act: (bloc) async {
      await answered(bloc, '2 0 0 ft × 8 0 ft =');
      for (final dollars in const [12.3, 14.0, 15.0]) {
        await rates.updateRate(
          StoredRate(unit: RateUnit.squareFoot, dollars: dollars),
        );
      }
      await pumpEventQueue();
    },
    verify: (bloc) => expect(costs(bloc), ['\$240,000.00 (\$15.00/ft²)']),
  );

  group('with a price saved for every unit', () {
    CalculatorBloc bloc() {
      rates = FakeCalculatorRatesRepository.withEveryPriceSaved();
      addTearDown(rates.dispose);
      return calculatorBlocForTests(rates: rates);
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'an area over the sheet limit read in acres keeps its cost (row 624)',
      build: bloc,
      act: (bloc) => answered(bloc, '2 0 0 ft × 8 0 ft = acre'),
      verify: (bloc) {
        expect(bloc.state.valueText, '0.3673acre');
        expect(costs(bloc), ['\$196,800.00 (\$12.30/ft²)']);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'the cost comes before the weights of a volume, and = lands it',
      build: bloc,
      act: (bloc) async {
        await answered(bloc, '2 yd yd yd');
        expect(bloc.state.suggestions.first.text, '\$300.00');
        expect(bloc.state.suggestions, hasLength(greaterThan(1)));
        await answered(bloc, '=');
      },
      verify: (bloc) {
        expect(bloc.state.labelKeyId, MaterialCost.key);
        expect(bloc.state.valueText, '\$300.00');
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a length on the display reads no price, and C forgets the ones read',
      build: bloc,
      act: (bloc) async {
        await answered(bloc, '2 2 ft');
        expect(bloc.state.stores, const TradeStores());
        await answered(bloc, 'C 1 8 0 ft ft');
        expect(bloc.state.stores.rates, isNotEmpty);
        await answered(bloc, 'C');
      },
      verify: (bloc) => expect(bloc.state.stores, const TradeStores()),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a deleted sheet size leaves every price and the cost chip (row 666)',
      build: bloc,
      act: (bloc) async {
        await answered(bloc, '1 8 0 ft ft');
        bloc.add(CalculatorSizeRowDeleted(bloc.state.sizeTable!.rows.first.id));
        await pumpEventQueue();
      },
      verify: (bloc) {
        expect(bloc.state.stores.sheetSizes, hasLength(2));
        expect(
          bloc.state.stores.rates,
          hasLength(FakeCalculatorRatesRepository.everyPrice.length),
        );
        expect(costs(bloc), ['\$2,214.00 (\$12.30/ft²)']);
      },
    );
  });

  blocTest<CalculatorBloc, CalculatorState>(
    'a mixed area follows the System of units that arrives (rule 4.14): '
    '12 ft² + 1 m² = reads Calc 22.76ft², then Calc 2.11m² once Metric '
    'arrives, and the stores answer for the new number too',
    setUp: () {
      harness = CalculatorTestHarness.disposedAfterTest(rates: rates);
      harness.signIn(harness.userWith({}));
    },
    build: () => harness.createBloc(),
    act: (bloc) async {
      await answered(bloc, '1 2 ft ft + 1 m m =');
      expect(bloc.state.valueText, '22.76ft²');
      harness.announce(
        harness.userWith({
          'calculator': {'system': 'metric'},
        }),
      );
      await pumpEventQueue();
    },
    verify: (bloc) {
      expect(bloc.state.valueText, '2.11m²');
      expect(bloc.state.tape.chips, hasLength(3));
      expect(bloc.state.stores.densities, isNotEmpty);
    },
  );
}
