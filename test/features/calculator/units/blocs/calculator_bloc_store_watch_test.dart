import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('S2a 2/2 (CA-1090): the bloc watches the store for the area on the '
        'display (requirement R9)', () {
      void type(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            '=' => const CalculatorEqualsPressed(),
            'C' => const CalculatorControlActioned(ControlAction.clearAll),
            _ when key.startsWith('[') => CalculatorKeySelected(
              key.substring(1, key.length - 1),
            ),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      List<String> rowOne(CalculatorState state) => [
        for (final chip in state.suggestions)
          '${chip.key}: ${chip.text}'
              '${chip.basis == null ? '' : ' (${chip.basis})'}',
      ];

      const appendixB = [
        'Drywall: 5.63 (48in x 96in)',
        'Drywall: 5.00 (48in x 108in)',
        'Drywall: 4.50 (48in x 120in)',
      ];

      StoredSize sheet(int widthInches, int heightInches) => StoredSize(
        store: SizeStore.sheet,
        width: Length(widthInches * Length.ticksPerInch, unit: Unit.inch),
        height: Length(heightInches * Length.ticksPerInch, unit: Unit.inch),
        position: 0,
      );

      /// Runs [act] and waits for the first state after it that [holds],
      /// listening before the act so that no state is missed.
      Future<void> until(
        CalculatorBloc bloc,
        bool Function(CalculatorState state) holds,
        FutureOr<void> Function() act,
      ) async {
        final arrived = bloc.stream.firstWhere(holds);
        await act();
        await arrived;
      }

      bool offersThreeCounts(CalculatorState state) =>
          countOffers(state).length == 3;

      blocTest<CalculatorBloc, CalculatorState>(
        'the store answers behind the key that puts an area on the display: '
        'Area accepted from the strip, and a typed 180 ft ft',
        build: () => bloc,
        act: (bloc) async {
          await until(
            bloc,
            offersThreeCounts,
            () => type(bloc, '[Length] 2 0 ft [Height] 9 ft ='),
          );
          expect(rowOne(bloc.state), [
            ...appendixB,
            'Diagonal: 21.93ft',
            'Perimeter: 58ft',
          ]);
          await until(
            bloc,
            offersThreeCounts,
            () => type(bloc, 'C 1 8 0 ft ft'),
          );
        },
        verify: (bloc) {
          expect(rowOne(bloc.state), appendixB);
          expect(bloc.state.materialCounts, sheetCountsOf(bloc.state));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a size added to the store shows as one more chip with no key '
        'pressed (requirement R9; row 224 case 2)',
        build: () => bloc,
        act: (bloc) async {
          await until(
            bloc,
            offersThreeCounts,
            () => type(bloc, '[Length] 2 0 ft [Height] 9 ft ='),
          );
          await until(
            bloc,
            (state) => countOffers(state).length == 4,
            () => stores.addSize(sheet(48, 100)),
          );
        },
        verify: (bloc) {
          expect(rowOne(bloc.state), [
            ...appendixB,
            'Drywall: 5.40 (48in x 100in)',
            'Diagonal: 21.93ft',
            'Perimeter: 58ft',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the watch asks under the unit system in force: with Metric chosen '
        'on the empty tape the store answers with the metric seeds (row 214; '
        'S24)',
        build: () => bloc,
        act: (bloc) async {
          bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
          await until(
            bloc,
            offersThreeCounts,
            () => type(bloc, '[Length] 2 0 ft [Height] 9 ft ='),
          );
        },
        verify: (bloc) {
          expect(rowOne(bloc.state).take(3), [
            'Drywall: 5.81 (1200mm x 2400mm)',
            'Drywall: 5.16 (1200mm x 2700mm)',
            'Drywall: 4.65 (1200mm x 3000mm)',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the watch follows the area: after C a new area is answered with its '
        'own counts',
        build: () => bloc,
        act: (bloc) async {
          await until(bloc, offersThreeCounts, () => type(bloc, '1 8 0 ft ft'));
          await until(
            bloc,
            offersThreeCounts,
            () => type(bloc, 'C 4 1 0 ft ft'),
          );
        },
        verify: (bloc) {
          expect(rowOne(bloc.state), [
            'Drywall: 12.81 (48in x 96in)',
            'Drywall: 11.39 (48in x 108in)',
            'Drywall: 10.25 (48in x 120in)',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the other sizes stay on offer while a chip before the count is '
        'reopened: the count on the tape keeps the watch on its area (row '
        '219)',
        build: () => bloc,
        act: (bloc) async {
          await until(
            bloc,
            offersThreeCounts,
            () => type(bloc, '[Length] 2 0 ft [Height] 9 ft ='),
          );
          await until(
            bloc,
            (state) =>
                state.labelKeyId == Trade.drywall.resultKey &&
                countOffers(state).length == 2,
            () => bloc.add(
              CalculatorSuggestionAccepted(bloc.state.suggestions.first),
            ),
          );
          await until(
            bloc,
            (state) => state.tape.editing != null,
            () => bloc.add(const CalculatorChipTapped(0)),
          );
        },
        verify: (bloc) {
          expect(bloc.state.tape.editing!.index, 0);
          expect(rowOne(bloc.state).take(2), [
            'Drywall: 5.00 (48in x 108in)',
            'Drywall: 4.50 (48in x 120in)',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a new value after an accepted count ends the watch: the counts '
        'leave the state and the strip, and a size added afterwards brings '
        'none back (F3; rule 4.4)',
        build: () => bloc,
        act: (bloc) async {
          await until(bloc, offersThreeCounts, () => type(bloc, '1 8 0 ft ft'));
          await until(
            bloc,
            (state) =>
                state.labelKeyId == Trade.drywall.resultKey &&
                countOffers(state).length == 2,
            () => bloc.add(
              CalculatorSuggestionAccepted(bloc.state.suggestions.first),
            ),
          );
          await until(
            bloc,
            (state) =>
                state.valueText == '3ft' && state.stores == const TradeStores(),
            () => type(bloc, '[Length] 3 ft'),
          );
          await stores.addSize(sheet(48, 100));
        },
        verify: (bloc) {
          expect(bloc.state.areaForCounts, isNull);
          expect(bloc.state.materialCounts, isEmpty);
          expect(
            bloc.state.stores,
            const TradeStores(),
            reason: 'the stores leave the state with the area',
          );
          expect(
            rowOne(bloc.state),
            isNot(contains(startsWith(Trade.drywall.offerKey))),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'stores that answer with no area on the display are not kept: an '
        'answer that arrives after its area left changes nothing',
        build: () => bloc,
        act: (bloc) async {
          await until(
            bloc,
            (state) => state.valueText == '3ft',
            () => type(bloc, '[Length] 3 ft'),
          );
          bloc.add(CalculatorTradeStoresArrived(storesOf(bloc.state)));
        },
        skip: 3,
        expect: () => const <CalculatorState>[],
        verify: (bloc) => expect(bloc.state.stores, const TradeStores()),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a store error on the watch is not thrown, and the strip keeps the '
        'counts it showed (F2)',
        build: () => bloc,
        act: (bloc) async {
          await until(bloc, offersThreeCounts, () => type(bloc, '1 8 0 ft ft'));
          stores.failWatches(StateError('the store could not be read'));
          await until(
            bloc,
            (state) => countOffers(state).length == 4,
            () => stores.addSize(sheet(48, 100)),
          );
        },
        errors: () => isEmpty,
        verify: (bloc) {
          expect(rowOne(bloc.state), [
            ...appendixB,
            'Drywall: 5.40 (48in x 100in)',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'C ends the watch with the tape: a size added afterwards changes '
        'nothing',
        build: () => bloc,
        act: (bloc) async {
          await until(bloc, offersThreeCounts, () => type(bloc, '1 8 0 ft ft'));
          await until(
            bloc,
            (state) => state.areaForCounts == null,
            () => type(bloc, 'C'),
          );
          await stores.addSize(sheet(48, 100));
        },
        verify: (bloc) {
          expect(bloc.state.materialCounts, isEmpty);
          expect(bloc.state.suggestions, isEmpty);
        },
      );
    });
  });
}
