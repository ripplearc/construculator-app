import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../utils/calculator_test_harness.dart';

void main() {
  const refused = CalculatorSizeNotAddedToast();

  late FakeTradeStoresRepository stores;

  setUp(() => stores = FakeTradeStoresRepository());

  tearDown(() => stores.dispose());

  CalculatorBloc blocOverStores() => calculatorBlocForTests(stores: stores);

  // The unit system is saved with the profile, so a switch stays only for a
  // user who is signed in.
  CalculatorBloc signedInBloc() {
    final harness = CalculatorTestHarness.disposedAfterTest(stores: stores);
    harness.signIn(harness.userWith({}));
    return harness.createBloc();
  }

  List<String> sizes(CalculatorState state) => [
    for (final row in state.sizeTable!.rows) row.sizeText,
  ];

  Future<CalculatorState> count180SquareFeet(
    CalculatorBloc bloc, {
    String lastSize = '48in x 120in',
  }) {
    final counted = bloc.stream.firstWhere(
      (state) =>
          state.materialCounts.isNotEmpty && sizes(state).last == lastSize,
    );
    bloc
      ..add(const CalculatorDigitPressed('1'))
      ..add(const CalculatorDigitPressed('8'))
      ..add(const CalculatorDigitPressed('0'))
      ..add(const CalculatorUnitSelected(Unit.foot))
      ..add(const CalculatorUnitSelected(Unit.foot));
    return counted;
  }

  Future<CalculatorToast?> submit(CalculatorBloc bloc, List<String> fields) {
    final answer = Completer<CalculatorToast?>();
    bloc.add(CalculatorSizeSubmitted(fields, answer));
    return answer.future;
  }

  Future<CalculatorToast?> edit(
    CalculatorBloc bloc,
    CalculatorSizeRow row,
    List<String> fields,
  ) {
    final answer = Completer<CalculatorToast?>();
    bloc.add(CalculatorSizeRowEdited(row, fields, answer));
    return answer.future;
  }

  ({Trade trade, PieceSize size}) editing(CalculatorSizeRow row) =>
      (trade: row.count.trade, size: row.count.size);

  Future<void> storeSheet(Length width, Length height) => stores.addSize(
    StoredSize(
      store: SizeStore.sheet,
      width: width,
      height: height,
      position: 0,
    ),
  );

  Length inches(int inches) =>
      Length(inches * Length.ticksPerInch, unit: Unit.inch);

  Future<List<StoredSize>> storedSheets() =>
      stores.watchSizes(SizeStore.sheet, MeasurementSystem.imperial).first;

  group('CA-1630: a size already in the list is refused (term 2.16; rows '
      '434, 496, 526 and 780)', () {
    for (final (fields, typed) in const [
      (['4Feet', '8Feet'], '4ft x 8ft'),
      (['48Inch', '96Inch'], '48in x 96in'),
      (['48Inch', '8Feet'], '48in x 8ft'),
      (['1219.2MM', '2438.4MM'], '1219.2mm x 2438.4mm'),
      (['3Feet12', '8Feet'], '4ft 0in x 8ft'),
      (['48.001Inch', '96Inch'], '48in x 96in'),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        'Add of ${fields.join(' by ')} is in the list as 48in x 96in: it is '
        'named "$typed" and nothing is stored',
        build: blocOverStores,
        act: (bloc) async {
          await count180SquareFeet(bloc);
          expect(
            bloc.state.listedSize(fields),
            CalculatorListedSize(typed: typed, listedAs: '48in x 96in'),
          );
          expect(await submit(bloc, fields), refused);
        },
        verify: (bloc) async {
          expect(await storedSheets(), hasLength(3));
          expect(bloc.state.sizeRowChange, isNull);
        },
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      '96 [Inch] by 48 [Inch], and a side that reads a hundredth of an inch '
      'longer, are other sizes and are added',
      build: blocOverStores,
      act: (bloc) async {
        await count180SquareFeet(bloc);
        final added = bloc.stream.firstWhere(
          (state) => state.materialCounts.length == 6,
        );
        expect(await submit(bloc, ['96Inch', '48Inch']), isNull);
        expect(await submit(bloc, ['48.01Inch', '96Inch']), isNull);
        expect(await submit(bloc, ['48Inch', '96.01Inch']), isNull);
        await added;
      },
      verify: (bloc) => expect(sizes(bloc.state).skip(3), [
        '96in x 48in',
        '48.01in x 96in',
        '48in x 96.01in',
      ]),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'under Metric a stored 48in x 96in reads 1219mm x 2438mm: that size, '
      'typed rounded or exact, is in the list, and 1220mm x 2440mm is not '
      '(row 780)',
      build: signedInBloc,
      act: (bloc) async {
        await storeSheet(inches(48), inches(96));
        bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
        await count180SquareFeet(bloc, lastSize: '1219mm x 2438mm');
        const listed = CalculatorListedSize(
          typed: '1219mm x 2438mm',
          listedAs: '1219mm x 2438mm',
        );
        expect(bloc.state.listedSize(['1219MM', '2438MM']), listed);
        expect(bloc.state.listedSize(['1219.2MM', '2438.4MM']), listed);
        expect(bloc.state.listedSize(['1220MM', '2440MM']), isNull);
        expect(
          bloc.state.listedSize(['1.2M', '2.4M']),
          const CalculatorListedSize(
            typed: '1.2m x 2.4m',
            listedAs: '1200mm x 2400mm',
          ),
        );
      },
      verify: (bloc) => expect(sizes(bloc.state), contains('1219mm x 2438mm')),
    );

    test('a list not read yet holds no size, and fields that spell none are '
        'in no list', () {
      final unread = CalculatorState.initial();
      final read = unread.copyWith(
        stores: TradeStores(
          sheetSizes: [PieceSize(width: inches(48), height: inches(96))],
        ),
      );
      expect(unread.listedSize(['4Feet', '8Feet']), isNull);
      expect(read.listedSize(['4Feet', '8Feet']), isNotNull);
      expect(read.listedSize(['4Feet', '8']), isNull);
      expect(read.listedSize(['4', '8Feet']), isNull);
      expect(read.listedSize(['4Feet']), isNull);
      expect(read.listedSize(['4Feet', '8Feet', '1Feet']), isNull);
    });

    blocTest<CalculatorBloc, CalculatorState>(
      'Update of the 48in x 108in row to 48in x 96in, both fields or one '
      'retyped, is refused and the list stays (row 526)',
      build: blocOverStores,
      act: (bloc) async {
        await count180SquareFeet(bloc);
        final row = bloc.state.sizeTable!.rows[1];
        expect(
          bloc.state.listedSize(['48 Inch', '8Feet'], editing: editing(row)),
          const CalculatorListedSize(
            typed: '48in x 8ft',
            listedAs: '48in x 96in',
          ),
        );
        expect(await edit(bloc, row, ['48 Inch', '8Feet']), refused);
        expect(await edit(bloc, row, ['4Feet', '8Feet']), refused);
      },
      verify: (bloc) {
        expect(sizes(bloc.state), [
          '48in x 96in',
          '48in x 108in',
          '48in x 120in',
        ]);
        expect(bloc.state.sizeRowChange, isNull);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a row is not refused for its own size: 48in x 96in retyped as 4 [Feet] '
      'by 8 [Feet] is taken, also beside a second 48in x 96in row, and so is '
      'the same size to the hundredth (row 526)',
      build: blocOverStores,
      act: (bloc) async {
        await count180SquareFeet(bloc);
        final row = bloc.state.sizeTable!.rows.first;
        expect(await edit(bloc, row, ['48.001Inch', '96 Inch']), isNull);
        await storeSheet(inches(54), inches(96));
        await storeSheet(inches(54), inches(96));
        final twice = await bloc.stream.firstWhere(
          (state) => state.materialCounts.length == 5,
        );
        expect(
          await edit(bloc, twice.sizeTable!.rows.last, ['4Feet6', '8Feet']),
          isNull,
        );
      },
      verify: (bloc) => expect(sizes(bloc.state), [
        '48in x 96in',
        '48in x 108in',
        '48in x 120in',
        '54in x 96in',
        '54in x 96in',
      ]),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a row another phone changed to the size typed here is still the row '
      'edited, so Update is taken (row 526)',
      build: blocOverStores,
      act: (bloc) async {
        await storeSheet(inches(54), inches(96));
        await count180SquareFeet(bloc, lastSize: '54in x 96in');
        final row = bloc.state.sizeTable!.rows.last;
        final changed = bloc.stream.firstWhere(
          (state) => sizes(state).last == '60in x 96in',
        );
        final stored = (await storedSheets()).last;
        await stores.updateSize(stored.copyWith(width: inches(60)));
        await changed;
        expect(await edit(bloc, row, ['5Feet', '96 Inch']), isNull);
      },
      verify: (bloc) => expect(sizes(bloc.state).last, '60in x 96in'),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a row deleted while its editor was open is not added back as a size '
      'the list has (rows 409 and 526)',
      build: blocOverStores,
      act: (bloc) async {
        await count180SquareFeet(bloc);
        final row = bloc.state.sizeTable!.rows.first;
        bloc.add(CalculatorSizeRowDeleted(row.id));
        await bloc.stream.firstWhere(
          (state) => state.sizeTable!.rows.length == 2,
        );
        expect(await edit(bloc, row, ['48 Inch', '108Inch']), refused);
      },
      verify: (bloc) =>
          expect(sizes(bloc.state), ['48in x 108in', '48in x 120in']),
    );
  });

  group('CA-1630: the pill of a count (rows 526 to 528)', () {
    Future<void> acceptFirstCount(CalculatorBloc bloc) async {
      await count180SquareFeet(bloc);
      final accepted = bloc.stream.firstWhere(
        (state) => state.countOnDisplay != null,
      );
      bloc.add(CalculatorSuggestionAccepted(bloc.state.suggestions.first));
      await accepted;
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'Update to a size the list has changes neither the store nor the count, '
      'and the page says "Size not added"',
      build: blocOverStores,
      act: (bloc) async {
        await acceptFirstCount(bloc);
        final told = bloc.stream.firstWhere((state) => state.sizeNotAdded);
        bloc.add(const CalculatorSizePillEdited(['4Feet', '9Feet']));
        await told;
      },
      verify: (bloc) async {
        expect(bloc.state.toast, refused);
        expect(bloc.state.valueText, '5.63');
        expect(bloc.state.sizeRowChange, isNull);
        expect(sizes(bloc.state).first, '48in x 96in');
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Update to a new size names the row it rewrote as the one changed (row '
      '230)',
      build: blocOverStores,
      act: (bloc) async {
        await acceptFirstCount(bloc);
        final shown = bloc.stream.firstWhere(
          (state) =>
              state.sizeRowChange != null &&
              sizes(state).first == '48in x 100in',
        );
        bloc.add(const CalculatorSizePillEdited(['48 Inch', '100Inch']));
        await shown;
      },
      verify: (bloc) => expect(
        bloc.state.sizeRowChange,
        CalculatorSizeRowChange(
          rowId: bloc.state.sizeTable!.rows.first.id,
          changeNumber: 1,
        ),
      ),
    );

    test('a piece size is looked up in the piece sizes, not in the sheet '
        'sizes (row 780)', () {
      final block = PieceSize(width: inches(16), height: inches(8), id: 'a');
      final state = CalculatorState.initial().copyWith(
        stores: TradeStores(
          sheetSizes: [PieceSize(width: inches(48), height: inches(96))],
          masonrySizes: [
            block,
            PieceSize(width: inches(8), height: inches(8), id: 'b'),
          ],
        ),
      );
      final edited = (trade: Trade.masonry, size: block);
      expect(
        state.listedSize(['8Inch', '8 Inch'], editing: edited),
        const CalculatorListedSize(typed: '8in x 8in', listedAs: '8in x 8in'),
      );
      expect(state.listedSize(['4Feet', '8Feet'], editing: edited), isNull);
    });
  });

  group('CA-1630: the row that Add or Update changed (row 230)', () {
    blocTest<CalculatorBloc, CalculatorState>(
      'Add names the row it stored, and the next Add the next row under the '
      'next number',
      build: blocOverStores,
      act: (bloc) async {
        await count180SquareFeet(bloc);
        expect(bloc.state.sizeRowChange, isNull);
        for (final (number, fields) in const [
          (1, ['4Feet', '12Feet']),
          (2, ['5Feet', '12Feet']),
        ]) {
          final shown = bloc.stream.firstWhere(
            (state) =>
                state.materialCounts.length == 3 + number &&
                state.sizeRowChange != null &&
                state.sizeRowChange!.changeNumber == number,
          );
          expect(await submit(bloc, fields), isNull);
          final state = await shown;
          expect(state.sizeRowChange!.rowId, state.sizeTable!.rows.last.id);
        }
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Update names the row it rewrote, a second Update of that row counts as '
      'a new change, and an Update that changes nothing names none',
      build: blocOverStores,
      act: (bloc) async {
        await count180SquareFeet(bloc);
        final row = bloc.state.sizeTable!.rows[1];
        expect(await edit(bloc, row, row.editorFields), isNull);
        expect(bloc.state.sizeRowChange, isNull);
        for (final (number, height) in const [(1, '100'), (2, '102')]) {
          final shown = bloc.stream.firstWhere(
            (state) =>
                sizes(state)[1] == '48in x ${height}in' &&
                state.sizeRowChange != null &&
                state.sizeRowChange!.changeNumber == number,
          );
          final current = bloc.state.sizeTable!.rows[1];
          expect(
            await edit(bloc, current, ['48 Inch', '${height}Inch']),
            isNull,
          );
          final state = await shown;
          expect(state.sizeRowChange!.rowId, state.sizeTable!.rows[1].id);
        }
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a size the store refuses, or one nobody is signed in to store, names '
      'no row',
      build: blocOverStores,
      act: (bloc) async {
        await count180SquareFeet(bloc);
        stores.writeFailure = const CalculatorFailure(
          errorType: CalculatorErrorType.storageError,
        );
        expect(await submit(bloc, ['4Feet', '12Feet']), refused);
        stores
          ..writeFailure = null
          ..signedIn = false;
        expect(await submit(bloc, ['4Feet', '12Feet']), isNull);
      },
      verify: (bloc) => expect(bloc.state.sizeRowChange, isNull),
    );
  });

  test('a listed size and a row change each differ in either of their two '
      'values', () {
    const listed = CalculatorListedSize(
      typed: '4ft x 8ft',
      listedAs: '48in x 96in',
    );
    for (final other in const [
      CalculatorListedSize(typed: '4ft x 96in', listedAs: '48in x 96in'),
      CalculatorListedSize(typed: '4ft x 8ft', listedAs: '1219mm x 2438mm'),
    ]) {
      expect(other, isNot(listed));
    }
    const change = CalculatorSizeRowChange(rowId: 'a', changeNumber: 1);
    for (final other in const [
      CalculatorSizeRowChange(rowId: 'b', changeNumber: 1),
      CalculatorSizeRowChange(rowId: 'a', changeNumber: 2),
    ]) {
      expect(other, isNot(change));
    }
  });
}
