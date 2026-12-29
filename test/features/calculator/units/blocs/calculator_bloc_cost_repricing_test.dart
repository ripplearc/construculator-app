import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/testing/fake_calculator_rates_repository.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../utils/calculator_test_harness.dart';

/// An accepted cost priced again from its two pills (CA-1633): always from
/// the quantity it was accepted with, and with the newest price and waste.
void main() {
  late FakeTradeStoresRepository stores;
  late FakeCalculatorRatesRepository rates;
  late CalculatorBloc bloc;

  setUp(() {
    stores = FakeTradeStoresRepository();
    rates = FakeCalculatorRatesRepository.withEveryPriceSaved();
    bloc = calculatorBlocForTests(stores: stores, rates: rates);
    addTearDown(() {
      stores.dispose();
      rates.dispose();
    });
  });

  void type(CalculatorBloc bloc, String keys) {
    for (final key in keys.split(' ')) {
      bloc.add(switch (key) {
        'ft' => const CalculatorUnitSelected(Unit.foot),
        'm' => const CalculatorUnitSelected(Unit.metre),
        '×' => const CalculatorOperatorPressed(Operator.multiply),
        '=' => const CalculatorEqualsPressed(),
        'C' => const CalculatorControlActioned(ControlAction.clearAll),
        _ => CalculatorDigitPressed(key),
      });
    }
  }

  Future<void> reads(
    CalculatorBloc bloc,
    String text,
    CalculatorEvent event,
  ) async {
    final read = bloc.stream.firstWhere((state) => state.valueText == text);
    bloc.add(event);
    await read;
  }

  /// Types [keys], waits for the Cost chip and accepts it.
  Future<void> acceptCost(CalculatorBloc bloc, String keys) async {
    bool isCost(CalculatorSuggestion suggestion) =>
        suggestion.kind == CalculatorSuggestionKind.cost;
    type(bloc, keys);
    final offered = await bloc.stream.firstWhere(
      (state) => state.suggestions.any(isCost),
    );
    final costed = bloc.stream.firstWhere(
      (state) => state.rateOnDisplay != null,
    );
    bloc.add(
      CalculatorSuggestionAccepted(offered.suggestions.firstWhere(isCost)),
    );
    await costed;
  }

  List<String?> pills(CalculatorBloc bloc) => [
    for (final pill in bloc.state.dependentKeys.whereType<CalculatorCostPill>())
      pill.text,
  ];

  /// Clears the tape, changes the units to Metric with the pill on the empty
  /// row, and takes the clear back, so the line reads in metric.
  Future<void> bringBackInMetric(CalculatorBloc bloc) async {
    final cost = bloc.state.valueText;
    final cleared = bloc.stream.firstWhere((state) => state.showsUnitsPill);
    type(bloc, 'C');
    await cleared;
    final metric = bloc.stream.firstWhere(
      (state) => state.tape.preferences.system == MeasurementSystem.metric,
    );
    bloc.add(const CalculatorUnitSystemToggled());
    await metric;
    await reads(bloc, cost, const CalculatorUndoPressed());
  }

  group('a new price or waste after a change of units prices the quantity '
      'Cost was accepted with', () {
    blocTest<CalculatorBloc, CalculatorState>(
      '10 Feet × 3 m = at \$12.30/ft² costs \$1,210.69; brought back in '
      'metric it reads 9.14m², and a waste of 10% makes it \$1,331.76, not '
      'the \$1,331.11 of 9.14m²; a waste of 0 gives \$1,210.69 again',
      build: () => bloc,
      act: (bloc) async {
        await acceptCost(bloc, '1 0 ft × 3 m =');
        expect(bloc.state.valueText, '\$1,210.69');
        await bringBackInMetric(bloc);
        expect([
          for (final chip in bloc.state.chipsList) chip.value,
        ], contains('9.14m²'));
        await reads(bloc, '\$1,331.76', const CalculatorWastePillEdited('10'));
        await reads(bloc, '\$1,210.69', const CalculatorWastePillEdited('0'));
      },
      verify: (bloc) => expect(pills(bloc), ['\$12.30/ft²', null]),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      '1 Feet × 1 m × 1 Feet = at \$6.50/ft³ costs \$21.32; brought back in '
      'metric, a price of 13 per ft³ makes it \$42.64',
      build: () => bloc,
      act: (bloc) async {
        await acceptCost(bloc, '1 ft × 1 m × 1 ft =');
        expect(bloc.state.valueText, '\$21.32');
        await bringBackInMetric(bloc);
        await reads(bloc, '\$42.64', const CalculatorRatePillEdited('13'));
      },
      verify: (bloc) => expect(pills(bloc), ['\$13.00/ft³', null]),
    );
  });

  group('an edit before the last one is saved (row 675)', () {
    for (final (name, isPriceSavedFirst) in const [
      ('the price', true),
      ('the waste', false),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        '10 Feet × 10 Feet =, a waste of 10 and a price of 20 before either '
        'is saved read \$2,200.00 with both pills, when $name is saved first',
        build: () => bloc,
        act: (bloc) async {
          await acceptCost(bloc, '1 0 ft × 1 0 ft =');
          final priceSaved = Completer<void>();
          final wasteSaved = Completer<void>();
          rates.writeGate = priceSaved.future;
          stores.writeGate = wasteSaved.future;
          bloc
            ..add(const CalculatorWastePillEdited('10'))
            ..add(const CalculatorRatePillEdited('20'));
          final half = bloc.stream.firstWhere(
            (state) =>
                state.valueText ==
                (isPriceSavedFirst ? '\$2,000.00' : '\$1,353.00'),
          );
          final both = bloc.stream.firstWhere(
            (state) => state.valueText == '\$2,200.00',
          );
          (isPriceSavedFirst ? priceSaved : wasteSaved).complete();
          await half;
          (isPriceSavedFirst ? wasteSaved : priceSaved).complete();
          await both;
        },
        verify: (bloc) {
          final unit = RateUnit.squareFoot.index;
          expect(pills(bloc), ['\$20.00/ft²', '10%']);
          expect(rates.rates[unit].dollars, 20);
          expect(stores.waste[unit].percent, 10);
        },
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'a cost of another line accepted before the price is saved keeps its '
      'own price',
      build: () => bloc,
      act: (bloc) async {
        await acceptCost(bloc, '1 0 ft × 1 0 ft =');
        final saved = Completer<void>();
        rates.writeGate = saved.future;
        bloc.add(const CalculatorRatePillEdited('20'));
        final cleared = bloc.stream.firstWhere((s) => s.showsUnitsPill);
        type(bloc, 'C');
        await cleared;
        await acceptCost(bloc, '2 0 ft × 1 0 ft =');
        final taken = rates.watchRates().firstWhere(
          (all) => all.any((rate) => rate.dollars == 20),
        );
        saved.complete();
        await taken;
        final refused = bloc.stream.firstWhere((s) => s.refusal != null);
        bloc.add(const CalculatorFractionPressed());
        await refused;
      },
      verify: (bloc) {
        expect(bloc.state.valueText, '\$2,460.00');
        expect(pills(bloc), ['\$12.30/ft²', null]);
      },
    );
  });

  group('a new number that is close to the old one is a new number', () {
    blocTest<CalculatorBloc, CalculatorState>(
      '1000 Feet × 1000 Feet =, a waste of 2.555 and then 2.56 read '
      '\$12,614,880.00',
      build: () => bloc,
      act: (bloc) async {
        await acceptCost(bloc, '1 0 0 0 ft × 1 0 0 0 ft =');
        await reads(
          bloc,
          '\$12,614,265.00',
          const CalculatorWastePillEdited('2.555'),
        );
        expect(pills(bloc), ['\$12.30/ft²', '2.555%']);
        await reads(
          bloc,
          '\$12,614,880.00',
          const CalculatorWastePillEdited('2.56'),
        );
      },
      verify: (bloc) => expect(pills(bloc), ['\$12.30/ft²', '2.56%']),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      '1000 Feet × 1000 Feet =, a price of 0.00004 and then 0 read \$0.00 '
      '(row 529: "Rate \$0 is stored (free material)")',
      build: () => bloc,
      act: (bloc) async {
        await acceptCost(bloc, '1 0 0 0 ft × 1 0 0 0 ft =');
        await reads(bloc, '\$40.00', const CalculatorRatePillEdited('0.00004'));
        expect(pills(bloc), ['\$0.00004/ft²', null]);
        await reads(bloc, '\$0.00', const CalculatorRatePillEdited('0'));
      },
      verify: (bloc) {
        expect(pills(bloc), ['\$0.00/ft²', null]);
        expect(rates.rates[RateUnit.squareFoot.index].dollars, 0);
      },
    );
  });
}
