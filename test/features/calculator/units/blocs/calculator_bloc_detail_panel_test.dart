import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('T2a 1/2: the tiles of the detail panel (Section 1.4)', () {
      CalculatorState stateOf(String keys) =>
          CalculatorState(tape: pressed(keys));

      List<String> tiles(CalculatorState state) => [
        for (final dimension in state.dimensions)
          '${dimension.key}: ${dimension.text}',
      ];

      void type(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            '=' => const CalculatorEqualsPressed(),
            _ when key.startsWith('[') => CalculatorKeySelected(
              key.substring(1, key.length - 1),
            ),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'two named sides give a tile for every value they work out',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Length] 2 0 ft [Height] 9 ft'),
        skip: 6,
        expect: () => [tapeState(pressed('[Length] 2 0 ft [Height] 9 ft'))],
        verify: (bloc) {
          expect(tiles(bloc.state), [
            'Area: 180ft²',
            'Diagonal: 21.93ft',
            'Perimeter: 58ft',
          ]);
          expect([
            for (final dimension in bloc.state.dimensions) dimension.kind,
          ], everyElement(CalculatorSuggestionKind.answer));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an accepted answer leaves the tiles: after Area 180ft² they read '
        'Diagonal 21.93ft and Perimeter 58ft (walkthrough 11.3, decision '
        'tree row 224)',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Length] 2 0 ft [Height] 9 ft ='),
        verify: (bloc) {
          expect(bloc.state.labelKeyId, DeterministicRules.areaKey);
          expect(bloc.state.valueText, '180ft²');
          expect(tiles(bloc.state), ['Diagonal: 21.93ft', 'Perimeter: 58ft']);
        },
      );

      test('one named value gives the tiles of its shape (walkthrough '
          '18.1: Radius 6ft)', () {
        expect(tiles(stateOf('[Radius] 6 ft')), [
          'Diameter: 12ft',
          'Circle area: 113.1ft²',
          'Circumference: 37.7ft',
        ]);
      });

      test('the tiles are the tape\'s: they stay while Calc takes row 1 of '
          'the strip', () {
        final chained = stateOf('[Length] 2 0 ft [Height] 9 ft × 2');
        expect(
          [for (final suggestion in chained.suggestions) suggestion.kind],
          [CalculatorSuggestionKind.runningTotal],
        );
        expect(tiles(chained), [
          'Area: 180ft²',
          'Diagonal: 21.93ft',
          'Perimeter: 58ft',
        ]);
      });

      test('a tape with no named value has no tile', () {
        expect(CalculatorState.initial().dimensions, isEmpty);
        expect(stateOf('1 2 ft').dimensions, isEmpty);
        expect(stateOf('[Length] 2 0 ft').dimensions, isEmpty);
      });
    });

    group('T2a 2/3: the sheet table of the detail panel (Section 1.4, '
        '"sheet sizes with the count for each")', () {
      void type(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            '=' => const CalculatorEqualsPressed(),
            _ when key.startsWith('[') => CalculatorKeySelected(
              key.substring(1, key.length - 1),
            ),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      List<String> rows(CalculatorState state) => [
        for (final row in state.sizeTable!.rows)
          '${row.sizeText} ${row.countText}',
      ];

      const appendixBRows = [
        '48in x 96in 5.63',
        '48in x 108in 5.00',
        '48in x 120in 4.50',
      ];

      late Tape landedTape;
      late TradeStores priced;
      late CalculatorState deleted;

      Future<List<StoredSize>> storedSheets() =>
          stores.watchSizes(SizeStore.sheet, MeasurementSystem.imperial).first;

      blocTest<CalculatorBloc, CalculatorState>(
        'after Area 180ft² the table counts the area at every stored size, '
        'the one accepted from the strip included (walkthrough 11.3)',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '[Length] 2 0 ft [Height] 9 ft =');
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          bloc.add(CalculatorSuggestionAccepted(bloc.state.suggestions.first));
        },
        verify: (bloc) {
          expect(bloc.state.sizeTable!.areaText, '180ft²');
          expect(rows(bloc.state), appendixBRows);
          expect(bloc.state.hasDetails, isTrue);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a typed 180ft² has no tiles but has the table, so the panel has '
        'details',
        build: () => bloc,
        act: (bloc) => type(bloc, '1 8 0 ft ft'),
        verify: (bloc) {
          expect(bloc.state.dimensions, isEmpty);
          expect(rows(bloc.state), appendixBRows);
          expect(bloc.state.hasDetails, isTrue);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Radius 6ft has tiles and no table, and the panel has details',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Radius] 6 ft'),
        verify: (bloc) {
          expect(bloc.state.sizeTable, isNull);
          expect(bloc.state.dimensions, isNotEmpty);
          expect(bloc.state.hasDetails, isTrue);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a length is not an area: no table and nothing in the panel',
        build: () => bloc,
        act: (bloc) => type(bloc, '1 8 0 ft'),
        verify: (bloc) {
          expect(bloc.state.sizeTable, isNull);
          expect(bloc.state.hasDetails, isFalse);
        },
      );

      test('a count with no stored row behind it is named by its size and '
          'the rows before it that show the same size', () {
        final typed = tapeState(pressed('1 8 0 ft ft'));
        final sheet = appendixBSheets().first;
        final unnamed = PieceSize(width: sheet.width, height: sheet.height);
        final state = typed.copyWith(
          stores: TradeStores(sheetSizes: [unnamed, sheet, unnamed]),
        );
        expect(state.sizeTable!.rows.map((row) => row.id), [
          '48in x 96in#0',
          'sheet_48x96in',
          '48in x 96in#2',
        ]);
      });

      test('the rows are the counts of the area on the display: until the '
          'stores answer the table has its title and no row, and with them '
          'a new area is counted at once', () {
        final waiting = tapeState(pressed('4 1 0 ft ft'));
        expect(waiting.sizeTable!.areaText, '410ft²');
        expect(waiting.sizeTable!.rows, isEmpty);

        final answered = waiting.copyWith(stores: storesOf(waiting));
        expect(answered.sizeTable!.rows.map((row) => row.countText), [
          '12.81',
          '11.39',
          '10.25',
        ]);
      });

      test('the same counts for the same area make an equal table, row for '
          'row; another area or another size makes a different one', () {
        CalculatorState countedAt(String keys, List<PieceSize> sizes) =>
            tapeState(
              pressed(keys),
            ).copyWith(stores: TradeStores(sheetSizes: sizes));

        final sheets = appendixBSheets();
        final table = countedAt('1 8 0 ft ft', sheets).sizeTable!;
        final again = countedAt('1 8 0 ft ft', sheets).sizeTable!;
        expect(identical(again, table), isFalse);
        expect(again, table);
        expect(again.rows.first, table.rows.first);
        expect(countedAt('4 1 0 ft ft', sheets).sizeTable, isNot(table));
        expect(
          countedAt('1 8 0 ft ft', sheets.take(2).toList()).sizeTable,
          isNot(table),
        );
        expect(table.rows[1], isNot(table.rows.first));
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a size the store holds twice gets a row each, each named by its own '
        'stored row',
        build: () => bloc,
        act: (bloc) async {
          await stores.addSize((await storedSheets()).first);
          type(bloc, '1 8 0 ft ft');
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.length == 4,
          );
        },
        verify: (bloc) async {
          expect(bloc.state.sizeTable!.rows.map((row) => row.id), [
            'sheet_48x96in',
            'sheet_48x108in',
            'sheet_48x120in',
            (await storedSheets()).last.id,
          ]);
          expect(rows(bloc.state), [...appendixBRows, '48in x 96in 5.63']);
        },
      );

      for (final (which, deletedRow, keptSeeds) in const [
        ('first', 0, ['sheet_48x108in', 'sheet_48x120in', null]),
        ('second', 3, ['sheet_48x96in', 'sheet_48x108in', 'sheet_48x120in']),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'deleting the $which of two rows with one size removes that stored '
          'row alone, and the other keeps its name, so the table never hands '
          'a swiped row\'s place to the row that stays (B1)',
          build: () => bloc,
          act: (bloc) async {
            await stores.addSize((await storedSheets()).first);
            type(bloc, '1 8 0 ft ft');
            await bloc.stream.firstWhere(
              (state) => state.materialCounts.length == 4,
            );
            final before = bloc.state.sizeTable!.rows;
            final kept = before[3 - deletedRow].id;
            final shrunk = bloc.stream.firstWhere(
              (state) => state.materialCounts.length == 3,
            );
            bloc.add(CalculatorSizeRowDeleted(before[deletedRow].id));
            final after = await shrunk;
            expect(
              after.sizeTable!.rows.map((row) => row.id),
              contains(kept),
              reason: 'the row that stays is still named as it was',
            );
            expect(
              after.sizeTable!.rows.map((row) => row.id),
              isNot(contains(before[deletedRow].id)),
            );
            expect(
              after.stores.masonrySizes,
              hasLength(2),
              reason: 'a deleted sheet size leaves the other store alone',
            );
          },
          verify: (bloc) async {
            expect(
              rows(bloc.state).where((row) => row == '48in x 96in 5.63'),
              hasLength(1),
            );
            expect((await storedSheets()).map((size) => size.seed), keptSeeds);
          },
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'deleting a row takes it off the table and the strip at once and '
        'removes the size from the store; the tape stays',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '1 8 0 ft ft');
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          bloc.add(const CalculatorSizeRowDeleted('sheet_48x108in'));
        },
        verify: (bloc) async {
          expect(rows(bloc.state), ['48in x 96in 5.63', '48in x 120in 4.50']);
          expect(bloc.state.tape, pressed('1 8 0 ft ft'));
          expect((await storedSheets()).map((size) => size.seed), [
            'sheet_48x96in',
            'sheet_48x120in',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'deleting a sheet row keeps the masonry sizes, the densities and the '
        'rates the stores hold beside it',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '1 8 0 ft ft');
          final counted = await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          bloc.add(
            CalculatorTradeStoresArrived(
              TradeStores(
                sheetSizes: counted.stores.sheetSizes,
                masonrySizes: counted.stores.masonrySizes,
                densities: counted.stores.densities,
                rates: const [
                  CostRate(unit: RateUnit.squareFoot, dollars: 6.5),
                ],
              ),
            ),
          );
          await bloc.stream.firstWhere(
            (state) => state.stores.rates.isNotEmpty,
          );
          priced = bloc.state.stores;
          bloc.add(const CalculatorSizeRowDeleted('sheet_48x108in'));
          deleted = await bloc.stream.firstWhere(
            (state) => rows(state).length == 2,
          );
        },
        verify: (_) {
          expect(rows(deleted), ['48in x 96in 5.63', '48in x 120in 4.50']);
          expect(deleted.stores.rates, const [
            CostRate(unit: RateUnit.squareFoot, dollars: 6.5),
          ]);
          expect(deleted.stores.densities, priced.densities);
          expect(deleted.stores.masonrySizes, priced.masonrySizes);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a Drywall result already on the tape keeps its count when its size '
        'is deleted (Section 1.4)',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '1 8 0 ft ft');
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          bloc.add(CalculatorSuggestionAccepted(bloc.state.suggestions.first));
          await bloc.stream.firstWhere((state) => state.tape.endsWithResult);
          landedTape = bloc.state.tape;
          bloc.add(const CalculatorSizeRowDeleted('sheet_48x96in'));
        },
        verify: (bloc) {
          expect(bloc.state.tape, landedTape);
          expect(rows(bloc.state), ['48in x 108in 5.00', '48in x 120in 4.50']);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a delete the store refuses takes the row off at once, before the '
        'store answers, then puts it back',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '1 8 0 ft ft');
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          stores.writeFailure = const CalculatorFailure(
            errorType: CalculatorErrorType.storageError,
          );
          bloc.add(const CalculatorSizeRowDeleted('sheet_48x108in'));
        },
        expect: () => predicate<List<CalculatorState>>(
          (states) => equals([
            ['48in x 96in 5.63', '48in x 120in 4.50'],
            appendixBRows,
          ]).matches(states.skip(states.length - 2).map(rows).toList(), {}),
          'ends with the row taken off, then put back',
        ),
        verify: (bloc) async {
          expect(await storedSheets(), hasLength(3));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a row no longer on the table, deleted twice before the table '
        'redrew, changes nothing more',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '1 8 0 ft ft');
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          bloc
            ..add(const CalculatorSizeRowDeleted('sheet_48x108in'))
            ..add(const CalculatorSizeRowDeleted('sheet_48x108in'));
        },
        verify: (bloc) async {
          expect(rows(bloc.state), ['48in x 96in 5.63', '48in x 120in 4.50']);
          expect(await storedSheets(), hasLength(2));
        },
      );
    });
  });
}
