import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/testing/fake_calculator_rates_repository.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../utils/calculator_test_harness.dart';

/// The price and the waste pill under a cost (CA-1633), over the stores of a
/// user who saved a price for every unit.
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

  Tape pressed(String keys) {
    var tape = const Tape();
    for (final key in keys.split(' ')) {
      final outcome = switch (key) {
        'ft' => tape.pressUnit(Unit.foot),
        'yd' => tape.pressUnit(Unit.yard),
        '×' => tape.pressOperator(Operator.multiply),
        '=' => tape.pressEquals(),
        _ => tape.typeDigit(key),
      };
      if (outcome case TapeChanged(tape: final next)) tape = next;
    }
    return tape;
  }

  CalculatorState tapeState(Tape tape) => CalculatorState(tape: tape);

  CalculatorState priced(String keys) => CalculatorState(
    tape: pressed(keys),
    stores: const TradeStores(
      densities: [NamedDensity(name: 'concrete', poundsPerCubicYard: 4050)],
      rates: [CostRate(unit: RateUnit.cubicYard, dollars: 150)],
    ),
  );

  group('a cost above \$19,999,999.99 (row 473)', () {
    test('a cost above \$19,999,999.99 reads in the short form and cannot '
        'be accepted: = names the next chip it would land instead (row 473: '
        '"a plain chip that cannot be tapped or accepted")', () {
      final state = priced('2 0 0 0 0 0 yd yd yd');
      final cost = state.suggestions.first;
      expect((cost.key, cost.text), ('Cost', '\$30.0M'));
      expect(cost.canBeAccepted, isFalse);
      expect(state.suggestions[1].canBeAccepted, isTrue);
      expect(state.equalsLands, state.suggestions[1]);
      expect(state.equalsKeyId, 'Weight');
      expect(priced('2 yd yd yd').suggestions.first.canBeAccepted, isTrue);
    });

    blocTest<CalculatorBloc, CalculatorState>(
      'a tap on a cost in the short form changes nothing (row 473)',
      build: () => bloc,
      seed: () => priced('2 0 0 0 0 0 yd yd yd'),
      act: (bloc) =>
          bloc.add(CalculatorSuggestionAccepted(bloc.state.suggestions.first)),
      verify: (bloc) {
        expect(bloc.state.tape, pressed('2 0 0 0 0 0 yd yd yd'));
      },
    );
  });

  group('CA-1633: the Rate and Waste pills under a cost (rule 4.7; '
      'term 2.18; walkthroughs 20.1 and 20.2; rows 233 to 235)', () {
    void type(CalculatorBloc bloc, String keys) {
      for (final key in keys.split(' ')) {
        bloc.add(switch (key) {
          'ft' => const CalculatorUnitSelected(Unit.foot),
          'yd' => const CalculatorUnitSelected(Unit.yard),
          '×' => const CalculatorOperatorPressed(Operator.multiply),
          '=' => const CalculatorEqualsPressed(),
          'C' => const CalculatorControlActioned(ControlAction.clearAll),
          _ => CalculatorDigitPressed(key),
        });
      }
    }

    /// Types [keys], waits for the Cost chip the store answers with, and
    /// accepts it, so the display reads the cost with its two pills.
    Future<void> acceptCost(CalculatorBloc bloc, String keys) async {
      type(bloc, keys);
      final offered = await bloc.stream.firstWhere(
        (state) => state.suggestions.any(
          (s) => s.kind == CalculatorSuggestionKind.cost,
        ),
      );
      final costed = bloc.stream.firstWhere(
        (state) => state.rateOnDisplay != null,
      );
      bloc.add(
        CalculatorSuggestionAccepted(
          offered.suggestions.firstWhere(
            (s) => s.kind == CalculatorSuggestionKind.cost,
          ),
        ),
      );
      await costed;
    }

    List<String> pills(CalculatorState state) => [
      for (final pill in state.dependentKeys.whereType<CalculatorCostPill>())
        '${pill.id.name}: ${pill.text} [${pill.editorValue}]',
    ];

    test('a cost on the display carries the price and the waste pill, each '
        'opening the editor on its number, the waste offered to add while '
        'it is 0% and stated once it is set; any other value carries '
        'neither (rows 233 and 235)', () {
      const rate = CostRate(unit: RateUnit.squareFoot, dollars: 12.3);
      final costed = tapeState(
        (pressed('2 0 0 ft × 8 0 ft =').landAnswer(
                  MaterialCost.key,
                  const Money(19680000),
                  rate: rate,
                )
                as TapeChanged)
            .tape,
      );

      expect(costed.rateOnDisplay, rate);
      expect(pills(costed), [
        'rate: \$12.30/ft² [12.3]',
        'waste: null [0]',
      ], reason: 'a waste of 0% is offered as Add waste (row 233)');
      expect(costed.conversionsRowYields, isTrue);

      final wasted = tapeState(
        (pressed('1 7 5 0 . 7 yd yd yd').landAnswer(
                  MaterialCost.key,
                  const Money(28098735),
                  rate: const CostRate(
                    unit: RateUnit.cubicYard,
                    dollars: 150,
                    wastePercent: 7,
                  ),
                )
                as TapeChanged)
            .tape,
      );
      expect(pills(wasted), ['rate: \$150.00/yd³ [150]', 'waste: 7% [7]']);
      expect(tapeState(pressed('2 0 0 ft × 8 0 ft =')).rateOnDisplay, isNull);
      expect(pills(tapeState(pressed('2 0 0 ft × 8 0 ft ='))), isEmpty);
    });

    blocTest<CalculatorBloc, CalculatorState>(
      'Update in the Rate editor to 15 prices the cost again in place, '
      '\$196,800.00 to \$240,000.00 with the pill \$15.00/ft², rewrites the '
      'store, and the next ft² cost offer uses the new rate (row 234)',
      build: () => bloc,
      act: (bloc) async {
        await acceptCost(bloc, '2 0 0 ft × 8 0 ft =');
        expect(bloc.state.valueText, '\$196,800.00');
        final repriced = bloc.stream.firstWhere(
          (state) => state.valueText == '\$240,000.00',
        );
        bloc.add(const CalculatorRatePillEdited('15'));
        await repriced;
        final offered = bloc.stream.firstWhere(
          (state) => state.suggestions.any(
            (s) => s.kind == CalculatorSuggestionKind.cost,
          ),
        );
        type(bloc, 'C 1 0 ft × 1 0 ft =');
        await offered;
      },
      verify: (bloc) async {
        expect(
          [for (final s in bloc.state.suggestions) (s.text, s.basis)],
          [('\$1,500.00', '\$15.00/ft²')],
        );
        expect(
          (await rates.watchRates().first)
              .firstWhere((r) => r.unit == RateUnit.squareFoot)
              .dollars,
          15,
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'the repriced cost keeps its place, its key and the new rate, and the '
      'tape before it does not change',
      build: () => bloc,
      act: (bloc) async {
        await acceptCost(bloc, '2 0 0 ft × 8 0 ft =');
        final repriced = bloc.stream.firstWhere(
          (state) => state.valueText == '\$240,000.00',
        );
        bloc.add(const CalculatorRatePillEdited('15'));
        await repriced;
      },
      verify: (bloc) {
        expect(
          [for (final chip in bloc.state.chipsList) chip.value],
          ['200ft', '×80ft', '16,000ft²', '\$240,000.00'],
        );
        expect(bloc.state.labelKeyId, MaterialCost.key);
        expect(pills(bloc.state), [
          'rate: \$15.00/ft² [15]',
          'waste: null [0]',
        ]);
        expect(bloc.state.suggestions, isEmpty);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Update in the Waste editor to 7 adds the waste on top: 1750.7yd³ at '
      '\$150.00 reads \$280,987.35 with the pills \$150.00/yd³ and 7%, and '
      'the waste is stored for yd³ alone (row 235; walkthrough 20.2)',
      build: () => bloc,
      act: (bloc) async {
        await acceptCost(bloc, '1 7 5 0 . 7 yd yd yd');
        expect(bloc.state.valueText, '\$262,605.00');
        final wasted = bloc.stream.firstWhere(
          (state) => state.valueText == '\$280,987.35',
        );
        bloc.add(const CalculatorWastePillEdited('7'));
        await wasted;
      },
      verify: (bloc) async {
        expect(pills(bloc.state), [
          'rate: \$150.00/yd³ [150]',
          'waste: 7% [7]',
        ]);
        final waste = await stores.watchWaste().first;
        expect(
          waste.firstWhere((w) => w.unit == RateUnit.cubicYard).percent,
          7,
        );
        expect(
          waste.firstWhere((w) => w.unit == RateUnit.squareFoot).percent,
          0,
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a rate edit keeps the waste: 1750.7yd³ at 7% and then \$160.00 reads '
      '\$299,719.84 with the pills \$160.00/yd³ and 7% (row 675)',
      build: () => bloc,
      act: (bloc) async {
        await acceptCost(bloc, '1 7 5 0 . 7 yd yd yd');
        final wasted = bloc.stream.firstWhere(
          (state) => state.valueText == '\$280,987.35',
        );
        bloc.add(const CalculatorWastePillEdited('7'));
        await wasted;
        final repriced = bloc.stream.firstWhere(
          (state) => state.valueText != '\$280,987.35',
        );
        bloc.add(const CalculatorRatePillEdited('160'));
        await repriced;
      },
      verify: (bloc) {
        expect(bloc.state.valueText, '\$299,719.84');
        expect(pills(bloc.state), [
          'rate: \$160.00/yd³ [160]',
          'waste: 7% [7]',
        ]);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a price of \$5,000 takes the cost of 16,000ft² past 19,999,999.99: '
      'the answer reads \$80.0M, the pill \$5,000.00/ft² edits it back, and '
      'a waste of 2% takes \$19,840,000.00 past it too (row 473)',
      build: () => bloc,
      act: (bloc) async {
        Future<void> reads(String text, CalculatorEvent edit) async {
          final read = bloc.stream.firstWhere((s) => s.valueText == text);
          bloc.add(edit);
          await read;
        }

        await acceptCost(bloc, '2 0 0 ft × 8 0 ft =');
        await reads('\$80.0M', const CalculatorRatePillEdited('5000'));
        expect(pills(bloc.state), [
          'rate: \$5,000.00/ft² [5000]',
          'waste: null [0]',
        ]);
        await reads('\$19,840,000.00', const CalculatorRatePillEdited('1240'));
        await reads('\$20.2M', const CalculatorWastePillEdited('2'));
      },
      verify: (bloc) {
        expect(pills(bloc.state), [
          'rate: \$1,240.00/ft² [1240]',
          'waste: 2% [2]',
        ]);
        expect(
          bloc.state.tape.chips.last,
          isA<ResultChip>().having(
            (chip) => chip.value,
            'the whole amount, not the short form',
            const Money(2023680000),
          ),
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a change of System of units never changes an accepted cost: '
      '12 Feet × 12 Feet × 3.125 Feet = at \$150.00/yd³ reads \$2,500.50 '
      'before, under Metric and back under Imperial (row 662)',
      build: () => bloc,
      act: (bloc) async {
        await acceptCost(bloc, '1 2 ft × 1 2 ft × 3 . 1 2 5 ft =');
        for (final system in const [
          MeasurementSystem.metric,
          MeasurementSystem.imperial,
        ]) {
          expect(bloc.state.valueText, '\$2,500.50');
          bloc.add(
            CalculatorPreferencesArrived(CalculatorPreferences(system: system)),
          );
          final changed = await bloc.stream.firstWhere(
            (state) => state.tape.preferences.system == system,
          );
          expect(changed.valueText, '\$2,500.50');
        }
      },
      verify: (bloc) => expect(bloc.state.valueText, '\$2,500.50'),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a rate of \$0 is stored as free material and a waste of 2.5% is '
      'stored as typed (row 529); 12ft × 5ft at 10% waste reads \$811.80 '
      '(row 235)',
      build: () => bloc,
      act: (bloc) async {
        Future<void> reads(String text, CalculatorEvent edit) async {
          final read = bloc.stream.firstWhere((s) => s.valueText == text);
          bloc.add(edit);
          await read;
        }

        await acceptCost(bloc, '1 2 ft × 5 ft =');
        expect(bloc.state.valueText, '\$738.00');
        await reads('\$811.80', const CalculatorWastePillEdited('10'));
        await reads('\$756.45', const CalculatorWastePillEdited('2.5'));
        await reads('\$0.00', const CalculatorRatePillEdited('0'));
      },
      verify: (bloc) async {
        expect(pills(bloc.state), [
          'rate: \$0.00/ft² [0]',
          'waste: 2.5% [2.5]',
        ]);
        expect((await rates.watchRates().first).first.dollars, 0);
      },
    );

    test('the editors refuse a waste of 100% and a rate above 19,999,999.99 '
        'as too large, and take the last number under each (row 529)', () {
      final state = tapeState(const Tape());
      const tooLarge = CalculatorCostEntryRefusal.tooLarge;

      for (final (pill, field, refusal) in const [
        (DependentKeyId.waste, '100', tooLarge),
        (DependentKeyId.waste, '150', tooLarge),
        (DependentKeyId.waste, '99.99', null),
        (DependentKeyId.waste, '99.999', null),
        (DependentKeyId.rate, '19999999.99', null),
        (DependentKeyId.rate, '20000000', tooLarge),
        (DependentKeyId.rate, '150', null),
        (DependentKeyId.rate, '0', null),
      ]) {
        expect(state.costEntryRefusal(pill, field), refusal, reason: field);
      }
    });

    test('the editors refuse a field that is no plain number of zero or '
        'more, and never read 10% as 10', () {
      final state = tapeState(const Tape());

      for (final pill in const [DependentKeyId.rate, DependentKeyId.waste]) {
        for (final field in const [
          '',
          ' ',
          '.',
          '10%',
          '15+2',
          '1.2.3',
          '-5',
          '1e5',
          'fifteen',
          'NaN',
          'Infinity',
        ]) {
          expect(
            state.costEntryRefusal(pill, field),
            CalculatorCostEntryRefusal.notANumber,
            reason: '"$field"',
          );
        }
        for (final field in const ['7', ' 7 ', '7.', '.5', '12.5']) {
          expect(
            state.costEntryRefusal(pill, field),
            isNull,
            reason: '"$field"',
          );
        }
      }
    });

    blocTest<CalculatorBloc, CalculatorState>(
      'a field that reads no number of zero or more, a waste of 100% or '
      'more (row 529: "Waste 100% and 150% are refused"), a rate above '
      '19,999,999.99, the same number again, and an Update with no cost on '
      'the display change nothing, in the store too',
      build: () => bloc,
      act: (bloc) async {
        final unit = RateUnit.squareFoot.index;
        final openedRate = rates.rates[unit];
        final openedWaste = stores.waste[unit];
        await acceptCost(bloc, '2 0 0 ft × 8 0 ft =');
        bloc
          ..add(const CalculatorRatePillEdited(''))
          ..add(const CalculatorRatePillEdited('fifteen'))
          ..add(const CalculatorRatePillEdited('15+2'))
          ..add(const CalculatorRatePillEdited('-5'))
          ..add(const CalculatorRatePillEdited('NaN'))
          ..add(const CalculatorRatePillEdited('Infinity'))
          ..add(const CalculatorRatePillEdited('12.3'))
          ..add(const CalculatorRatePillEdited('12.30'))
          ..add(const CalculatorRatePillEdited('20000000'))
          ..add(const CalculatorWastePillEdited('0'))
          ..add(const CalculatorWastePillEdited('0.0'))
          ..add(const CalculatorWastePillEdited('-1'))
          ..add(const CalculatorWastePillEdited('100'))
          ..add(const CalculatorWastePillEdited('150'))
          ..add(const CalculatorWastePillEdited('10%'))
          ..add(const CalculatorWastePillEdited(''))
          ..add(const CalculatorWastePillEdited('NaN'));
        final cleared = bloc.stream.firstWhere((s) => s.tape == const Tape());
        type(bloc, 'C');
        await cleared;
        expect(rates.rates[unit], same(openedRate));
        expect(stores.waste[unit], same(openedWaste));
        final typed = bloc.stream.firstWhere((s) => s.valueText == '7');
        bloc.add(const CalculatorRatePillEdited('15'));
        type(bloc, '7');
        await typed;
      },
      verify: (bloc) async {
        expect(bloc.state.tape, pressed('7'));
        expect(
          (await rates.watchRates().first)
              .firstWhere((r) => r.unit == RateUnit.squareFoot)
              .dollars,
          12.3,
        );
        expect(
          (await stores.watchWaste().first).every((w) => w.percent == 0),
          isTrue,
        );
      },
    );

    for (final (edit, toast, name) in const [
      (CalculatorRatePillEdited('15'), CalculatorRateNotSavedToast(), 'rate'),
      (CalculatorWastePillEdited('7'), CalculatorWasteNotSavedToast(), 'waste'),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        'a $name the store refuses is said so in its red Alert, which any '
        'key clears, a refused one too, and says it again when the next '
        'Update fails; the cost and its pills stay (rows 505 and 525)',
        build: () => bloc,
        act: (bloc) async {
          Future<CalculatorState> after(
            CalculatorEvent event,
            bool Function(CalculatorState state) isSaid,
          ) {
            final said = bloc.stream.firstWhere(isSaid);
            bloc.add(event);
            return said;
          }

          bool alerts(CalculatorState s) => s.toast == toast;
          bool isCleared(CalculatorState s) => s.refusedWrite == null;

          await acceptCost(bloc, '2 0 0 ft × 8 0 ft =');
          const refused = CalculatorFailure(
            errorType: CalculatorErrorType.storageError,
          );
          rates.writeFailure = refused;
          stores.writeFailure = refused;

          final first = await after(edit, alerts);
          expect(first.toastsRaised, 1);
          expect(first.valueText, '\$196,800.00');
          expect(pills(first), ['rate: \$12.30/ft² [12.3]', 'waste: null [0]']);
          await after(const CalculatorToastClosed(), (s) => s.toastClosed);
          final second = await after(edit, (s) => !s.toastClosed);
          expect(second.toast, toast);
          expect(second.toastsRaised, 2);
          final refusedKey = await after(
            const CalculatorFractionPressed(),
            isCleared,
          );
          expect(refusedKey.refusal, isNotNull);
          await after(edit, alerts);
          await after(const CalculatorDigitPressed('7'), isCleared);
        },
        verify: (bloc) => expect(bloc.state.valueText, '7'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an Update the store takes after it refused one clears the $name '
        'Alert and prices the cost again (row 525: "Update can be tapped '
        'again")',
        build: () => bloc,
        act: (bloc) async {
          await acceptCost(bloc, '2 0 0 ft × 8 0 ft =');
          const refused = CalculatorFailure(
            errorType: CalculatorErrorType.storageError,
          );
          rates.writeFailure = refused;
          stores.writeFailure = refused;
          final told = bloc.stream.firstWhere((s) => s.toast == toast);
          bloc.add(edit);
          await told;
          rates.writeFailure = null;
          stores.writeFailure = null;
          final repriced = bloc.stream.firstWhere(
            (s) => s.valueText != '\$196,800.00',
          );
          bloc.add(edit);
          await repriced;
        },
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an Alert the user closed before the store refused a $name stays '
        'closed when the next Update is taken: 2 Yards Yards Yards, Cost, '
        '%, ✕ (row 457)',
        build: () => bloc,
        act: (bloc) async {
          await acceptCost(bloc, '2 yd yd yd');
          final refusedKey = bloc.stream.firstWhere((s) => s.refusal != null);
          bloc.add(const CalculatorPercentPressed());
          expect((await refusedKey).toast, isNotNull);
          bloc.add(const CalculatorToastClosed());
          const refused = CalculatorFailure(
            errorType: CalculatorErrorType.storageError,
          );
          rates.writeFailure = refused;
          stores.writeFailure = refused;
          final told = bloc.stream.firstWhere((s) => s.toast == toast);
          bloc.add(edit);
          await told;
          rates.writeFailure = null;
          stores.writeFailure = null;
          final repriced = bloc.stream.firstWhere(
            (s) => s.valueText != '\$300.00',
          );
          bloc.add(edit);
          await repriced;
        },
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a "removed" message the user closed before the store refused a '
        '$name stays closed when the next Update is taken (row 457)',
        build: () => bloc,
        seed: () => CalculatorState(
          tape: switch (pressed('2 yd yd yd').landAnswer(
            MaterialCost.key,
            const Money(30000),
            rate: const CostRate(unit: RateUnit.cubicYard, dollars: 150),
          )) {
            TapeChanged(:final tape) => tape,
            _ => const Tape(),
          },
          removedResults: const ['Diagonal'],
          toastClosed: true,
        ),
        act: (bloc) async {
          const refused = CalculatorFailure(
            errorType: CalculatorErrorType.storageError,
          );
          rates.writeFailure = refused;
          stores.writeFailure = refused;
          final told = bloc.stream.firstWhere((s) => s.toast == toast);
          bloc.add(edit);
          await told;
          rates.writeFailure = null;
          stores.writeFailure = null;
          final repriced = bloc.stream.firstWhere(
            (s) => s.valueText != '\$300.00',
          );
          bloc.add(edit);
          await repriced;
        },
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a $name sent with nobody signed in changes nothing and raises no '
        'Alert: the app takes the user to the sign-in screen (row 505)',
        build: () => bloc,
        act: (bloc) async {
          await acceptCost(bloc, '2 0 0 ft × 8 0 ft =');
          rates.signedIn = false;
          stores.signedIn = false;
          final cost = bloc.state.tape;
          final refused = bloc.stream.firstWhere((s) => s.refusal != null);
          bloc.add(edit);
          bloc.add(const CalculatorFractionPressed());
          await refused;
          expect(bloc.state.tape, cost);
          expect(bloc.state.toastsRaised, 0);
        },
        verify: (bloc) => expect(bloc.state.valueText, '\$196,800.00'),
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'C and 7 pressed while the store is slow to take a price or a waste '
      'keep the 7 on the display, and the store has the new number',
      build: () => bloc,
      act: (bloc) async {
        for (final (edit, stored) in [
          (
            const CalculatorRatePillEdited('15'),
            () => rates.watchRates().firstWhere(
              (all) => all.any((r) => r.dollars == 15),
            ),
          ),
          (
            const CalculatorWastePillEdited('7'),
            () => stores.watchWaste().firstWhere(
              (all) => all.any((w) => w.percent == 7),
            ),
          ),
        ]) {
          type(bloc, 'C');
          await acceptCost(bloc, '2 0 0 ft × 8 0 ft =');
          final answer = Completer<void>();
          rates.writeGate = answer.future;
          stores.writeGate = answer.future;
          final typed = bloc.stream.firstWhere(
            (state) => state.valueText == '7',
          );
          bloc.add(edit);
          type(bloc, 'C 7');
          await typed;
          final taken = stored();
          answer.complete();
          await taken;
          final next = bloc.stream.firstWhere(
            (state) => state.valueText == '75',
          );
          type(bloc, '5');
          await next;

          expect(bloc.state.tape, pressed('7 5'));
        }
      },
      verify: (bloc) {
        final unit = RateUnit.squareFoot.index;
        expect(rates.rates[unit].dollars, 15);
        expect(stores.waste[unit].percent, 7);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Update on a field left as the editor opened it keeps the stored '
      'number exactly: 2yd³ at 12.34567 and a waste of 2.555% keep every '
      'decimal, and the cost does not change',
      build: () => bloc,
      act: (bloc) async {
        final unit = RateUnit.cubicYard;
        await rates.updateRate(StoredRate(unit: unit, dollars: 12.34567));
        await stores.updateWaste(StoredWaste(unit: unit, percent: 2.555));
        await acceptCost(bloc, '2 yd yd yd');
        final [price, waste] = [
          for (final pill
              in bloc.state.dependentKeys.whereType<CalculatorCostPill>())
            pill.editorValue,
        ];
        expect([price, waste], ['12.34567', '2.555']);
        final next = bloc.stream.first;
        bloc
          ..add(CalculatorRatePillEdited(price))
          ..add(CalculatorWastePillEdited(waste));
        type(bloc, '7');
        expect((await next).valueText, '7');
      },
      verify: (bloc) {
        final unit = RateUnit.cubicYard.index;
        expect(rates.rates[unit].dollars, 12.34567);
        expect(stores.waste[unit].percent, 2.555);
      },
    );

    for (final (dollars, pill, field) in const [
      (0.0854, r'$0.0854/ft²', '0.0854'),
      (0.00001, r'$0.00001/ft²', '0.00001'),
      (0.12345, r'$0.12345/ft²', '0.12345'),
      (0.004, r'$0.004/ft²', '0.004'),
      (12.3, r'$12.30/ft²', '12.3'),
      (1250.0, r'$1,250.00/ft²', '1250'),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        'the editor of the price pill $pill opens on $field, the number the '
        'pill shows',
        build: () => bloc,
        act: (bloc) async {
          await rates.updateRate(
            StoredRate(unit: RateUnit.squareFoot, dollars: dollars),
          );
          await acceptCost(bloc, '2 0 ft × 1 0 ft =');
        },
        verify: (bloc) {
          final price = bloc.state.dependentKeys
              .whereType<CalculatorCostPill>()
              .firstWhere((key) => key.id == DependentKeyId.rate);
          expect((price.text, price.editorValue), (pill, field));
        },
      );
    }

    test('two states that differ only in the write the store refused, the '
        'size it refused or the close are not equal, so the page draws the '
        'one and takes it down again', () {
      final state = CalculatorState.initial();

      for (final other in [
        state.copyWith(refusedWrite: () => const CalculatorRateNotSavedToast()),
        state.copyWith(sizeNotAdded: true),
        state.copyWith(closesCalculator: true),
      ]) {
        expect(other, isNot(state));
      }
    });

    test('a number of 8 digits before the point or 15 in all is taken, and '
        'the 9th or the 16th digit makes it too long to store (row 521)', () {
      final state = CalculatorState.initial();

      for (final pill in const [DependentKeyId.rate, DependentKeyId.waste]) {
        for (final (field, isTooLong) in const [
          (' 19999999 ', false),
          ('199999999', true),
          ('1.12345678901234', false),
          ('1.123456789012345', true),
          ('', false),
        ]) {
          expect(
            state.isTooLongANumber(pill, field),
            isTooLong,
            reason: '${pill.name} "$field"',
          );
        }
        expect(state.costEntryRefusal(pill, '1.12345678901234'), isNull);
        expect(
          state.costEntryRefusal(pill, '1.123456789012345'),
          CalculatorCostEntryRefusal.tooLarge,
        );
      }
    });

    test('a price takes as many digits before the point as the largest '
        'amount of money has, so its limit follows moneyLimit', () {
      final state = CalculatorState.initial();
      final largest = QuantityFormatter.moneyLimit.truncate().toString();

      expect(state.isTooLongANumber(DependentKeyId.rate, largest), isFalse);
      expect(
        state.isTooLongANumber(DependentKeyId.rate, '${largest}0'),
        isTrue,
      );
    });
  });
}
