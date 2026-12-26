import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/data/repositories/trade_stores_repository_impl.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/repositories/trade_stores_repository.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/size_entry_parser.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/calculator_bloc_test_setup.dart';
import '../../helpers/fake_trade_stores_database.dart';
import '../../helpers/trade_stores_repository_factory.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('T2a 3/3: "+ Add size" in the sheet table (Section 1.4; term '
        '2.18)', () {
      List<String> rows(CalculatorState state) => [
        for (final row in state.sizeTable!.rows)
          '${row.sizeText} ${row.countText}',
      ];

      List<String> stripSizes(CalculatorState state) => [
        for (final chip in countOffers(state)) chip.basis!,
      ];

      void type180SquareFeet(CalculatorBloc bloc) => bloc
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorDigitPressed('8'))
        ..add(const CalculatorDigitPressed('0'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorUnitSelected(Unit.foot));

      blocTest<CalculatorBloc, CalculatorState>(
        '4 [Feet] by 12 [Feet] adds 48in x 144in at 3.75 after the last row, '
        'with its chip at the end of the strip; the tape stays (walkthrough '
        '11.4)',
        build: () => bloc,
        act: (bloc) async {
          type180SquareFeet(bloc);
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          bloc.add(const CalculatorSizeEditorClosed(['4Feet', '12Feet']));
        },
        verify: (bloc) {
          expect(rows(bloc.state), [
            '48in x 96in 5.63',
            '48in x 108in 5.00',
            '48in x 120in 4.50',
            '48in x 144in 3.75',
          ]);
          expect(stripSizes(bloc.state).last, '48in x 144in');
          expect(bloc.state.tape, pressed('1 8 0 ft ft'));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a number with no unit adds no size, in either field: nothing says '
        'whether 8 is inches or feet (B3; term 2.16)',
        build: () => bloc,
        act: (bloc) async {
          type180SquareFeet(bloc);
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          final added = bloc.stream.firstWhere(
            (state) => state.materialCounts.length == 4,
          );
          bloc
            ..add(const CalculatorSizeEditorClosed(['4Feet', '8']))
            ..add(const CalculatorSizeEditorClosed(['48', '8Feet']))
            ..add(const CalculatorSizeEditorClosed(['4Feet', '12Feet']));
          await added;
        },
        verify: (bloc) {
          expect(bloc.state.materialCounts, hasLength(4));
          expect(rows(bloc.state).last, '48in x 144in 3.75');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Add is the equals key: 4 [Feet] 6 by 8 [Feet] adds 54in x 96in at '
        '5.00, and 48 [Inch] 1 / 2 by 96 [Inch] adds 48.5in x 96in (B1; rule '
        '4.5; Section 6)',
        build: () => bloc,
        act: (bloc) async {
          type180SquareFeet(bloc);
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          final four = bloc.stream.firstWhere(
            (state) => state.materialCounts.length == 4,
          );
          bloc.add(const CalculatorSizeEditorClosed(['4Feet6', '8Feet']));
          await four;
          final five = bloc.stream.firstWhere(
            (state) => state.materialCounts.length == 5,
          );
          bloc.add(const CalculatorSizeEditorClosed(['48Inch1/2', '96Inch']));
          await five;
        },
        verify: (bloc) {
          expect(rows(bloc.state).skip(3), [
            '54in x 96in 5.00',
            '48.5in x 96in 5.57',
          ]);
        },
      );

      for (final (length, width) in const [
        ('0Feet', '12Feet'),
        ('4Feet', '0'),
        ('4Feet', ''),
        ('4+2Feet', '12Feet'),
        ('4Feet4Feet', '8Feet'),
        ('4Feet20CM', '8Feet'),
        ('6Inch4Feet', '8Feet'),
        ('0.0001Inch', '96Inch'),
        ('99999999999999Inch', '96Inch'),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'Length "$length" by Width "$width" spells no size and adds nothing',
          build: () => bloc,
          act: (bloc) async {
            type180SquareFeet(bloc);
            await bloc.stream.firstWhere(
              (state) => state.materialCounts.isNotEmpty,
            );
            bloc.add(CalculatorSizeEditorClosed([length, width]));
          },
          verify: (bloc) async {
            expect(rows(bloc.state), hasLength(3));
            expect(
              await stores
                  .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                  .first,
              hasLength(3),
            );
          },
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'a size the store refuses is said so in a red Alert, "Size not '
        'added", which the next key clears, and no row is added (N2)',
        build: () => bloc,
        act: (bloc) async {
          type180SquareFeet(bloc);
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          stores.writeFailure = const CalculatorFailure(
            errorType: CalculatorErrorType.storageError,
          );
          final refused = bloc.stream.firstWhere((state) => state.sizeNotAdded);
          bloc.add(const CalculatorSizeEditorClosed(['4Feet', '12Feet']));
          final told = await refused;
          expect(told.toast, const CalculatorSizeNotAddedToast());
          expect(told.toastsRaised, 1);
          expect(rows(told), hasLength(3));
          final cleared = bloc.stream.firstWhere(
            (state) => !state.sizeNotAdded,
          );
          bloc.add(const CalculatorDigitPressed('7'));
          expect((await cleared).toast, isNull);
        },
        verify: (bloc) async {
          expect(
            await stores
                .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                .first,
            hasLength(3),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a key the tape refuses clears "Size not added" too, as any key '
        'clears the last one\'s message (N2)',
        build: () => bloc,
        act: (bloc) async {
          type180SquareFeet(bloc);
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          stores.writeFailure = const CalculatorFailure(
            errorType: CalculatorErrorType.storageError,
          );
          final refused = bloc.stream.firstWhere((state) => state.sizeNotAdded);
          bloc.add(const CalculatorSizeEditorClosed(['4Feet', '12Feet']));
          await refused;
          final cleared = bloc.stream.firstWhere(
            (state) => !state.sizeNotAdded,
          );
          bloc.add(const CalculatorFractionPressed());
          expect((await cleared).refusal, isNotNull);
        },
        verify: (bloc) async {
          expect(
            await stores
                .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                .first,
            hasLength(3),
          );
        },
      );

      test('two states that differ only in "Size not added" are not equal, '
          'so the page draws the Alert and takes it down again', () {
        expect(
          const CalculatorState(sizeNotAdded: true),
          isNot(equals(const CalculatorState())),
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'with nobody signed in the add says nothing of its own: the app '
        'answers that with the sign-in screen (N2)',
        build: () => bloc,
        act: (bloc) async {
          type180SquareFeet(bloc);
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          stores.signedIn = false;
          bloc
            ..add(const CalculatorSizeEditorClosed(['4Feet', '12Feet']))
            ..add(const CalculatorGroupSelected(1));
          await bloc.stream.firstWhere((state) => state.currentGroupIndex == 1);
        },
        verify: (bloc) {
          expect(bloc.state.sizeNotAdded, isFalse);
          expect(bloc.state.toast, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the editor closed without Add adds nothing',
        build: () => bloc,
        act: (bloc) async {
          type180SquareFeet(bloc);
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          bloc.add(const CalculatorSizeEditorClosed([]));
        },
        verify: (bloc) async {
          expect(rows(bloc.state), hasLength(3));
          expect(
            await stores
                .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                .first,
            hasLength(3),
          );
        },
      );

      group('T2b 2/3 (CA-1096): Update in the editor of a count\'s pill '
          'rewrites the stored size and makes the count again in place '
          '(rule 4.7; walkthrough 19.1; rows 220, 409)', () {
        const sheetSize = DependentKeyId.sheetSize;

        /// Types 180ft² and accepts the first sheet count, 5.63 at 48in x
        /// 96in, so the display reads the count with its pill.
        Future<void> acceptFirstCount(CalculatorBloc bloc) async {
          type180SquareFeet(bloc);
          final offered = await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          final counted = bloc.stream.firstWhere(
            (state) => state.countOnDisplay != null,
          );
          bloc.add(CalculatorSuggestionAccepted(offered.suggestions.first));
          await counted;
        }

        bool saysTheSize(CalculatorState state, String sizeText) => state
            .dependentKeys
            .whereType<CalculatorStoredSizePill>()
            .any((pill) => pill.id == sheetSize && pill.sizeText == sizeText);

        Future<List<String>> storedSheets() async => [
          for (final size
              in await stores
                  .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                  .first)
            const QuantityFormatter().formatPieceSize(size.piece),
        ];

        blocTest<CalculatorBloc, CalculatorState>(
          '48 [Inch] by 100 [Inch]: the count reads 5.40 where it stood, '
          'its pill says 48in x 100in, the first stored row is rewritten '
          'and the other sizes stay on the strip',
          build: () => bloc,
          act: (bloc) async {
            await acceptFirstCount(bloc);
            final updated = bloc.stream.firstWhere(
              (state) =>
                  saysTheSize(state, '48in x 100in') &&
                  rows(state).first == '48in x 100in 5.40',
            );
            bloc.add(const CalculatorSizePillEdited(['48Inch', '100Inch']));
            await updated;
          },
          verify: (bloc) async {
            expect(bloc.state.valueText, '5.40');
            expect(
              [for (final chip in bloc.state.chipsList) chip.value],
              ['180ft²', '5.40'],
            );
            expect(bloc.state.labelKeyId, Trade.drywall.resultKey);
            expect(rows(bloc.state), [
              '48in x 100in 5.40',
              '48in x 108in 5.00',
              '48in x 120in 4.50',
            ]);
            expect(stripSizes(bloc.state), ['48in x 108in', '48in x 120in']);
            expect(await storedSheets(), [
              '48in x 100in',
              '48in x 108in',
              '48in x 120in',
            ]);
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'the editor closed without Update, a field that spells no size, '
          'and an Update with no count on the display change nothing',
          build: () => bloc,
          act: (bloc) async {
            type180SquareFeet(bloc);
            await bloc.stream.firstWhere(
              (state) => state.materialCounts.isNotEmpty,
            );
            bloc.add(const CalculatorSizePillEdited(['48Inch', '100Inch']));
            await acceptFirstCount(bloc);
            bloc
              ..add(const CalculatorSizePillEdited([]))
              ..add(const CalculatorSizePillEdited(['48', '100Inch']))
              ..add(const CalculatorSizePillEdited(['48Inch', '100']))
              ..add(const CalculatorGroupSelected(1));
            await bloc.stream.firstWhere(
              (state) => state.currentGroupIndex == 1,
            );
          },
          verify: (bloc) async {
            expect(saysTheSize(bloc.state, '48in x 96in'), isTrue);
            expect(bloc.state.valueText, '5.63');
            expect((await storedSheets()).first, '48in x 96in');
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a size deleted from the table while its count stayed is added '
          'back as a new row by Update, and the count is made again at it '
          '(row 409)',
          build: () => bloc,
          act: (bloc) async {
            await acceptFirstCount(bloc);
            final deleted = bloc.stream.firstWhere(
              (state) => state.materialCounts.length == 2,
            );
            bloc.add(
              CalculatorSizeRowDeleted(bloc.state.sizeTable!.rows.first.id),
            );
            await deleted;
            final updated = bloc.stream.firstWhere(
              (state) =>
                  saysTheSize(state, '48in x 100in') && rows(state).length == 3,
            );
            bloc.add(const CalculatorSizePillEdited(['48Inch', '100Inch']));
            await updated;
          },
          verify: (bloc) async {
            expect(bloc.state.valueText, '5.40');
            // where the new row goes is the repository's to say, and its
            // own test says after the last one
            expect(
              await storedSheets(),
              unorderedEquals(['48in x 108in', '48in x 120in', '48in x 100in']),
            );
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a key pressed while the store answers keeps the tape it made: '
          'the store has the new size and the new tape is left alone',
          build: () => bloc,
          act: (bloc) async {
            await acceptFirstCount(bloc);
            final typed = bloc.stream.firstWhere(
              (state) => state.valueText == '7',
            );
            bloc
              ..add(const CalculatorSizePillEdited(['48Inch', '100Inch']))
              ..add(const CalculatorDigitPressed('7'));
            await typed;
            await bloc.stream.firstWhere((state) => state.bankedTape != null);
          },
          verify: (bloc) async {
            expect(bloc.state.tape, pressed('7'));
            expect((await storedSheets()).first, '48in x 100in');
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'an Update the store refuses raises the same red Alert as Add, '
          '"Size not added", which the next key clears; the count, its pill '
          'and the store stay (decision tree rows 505 and 525)',
          build: () => bloc,
          act: (bloc) async {
            await acceptFirstCount(bloc);
            stores.writeFailure = const CalculatorFailure(
              errorType: CalculatorErrorType.storageError,
            );
            final refused = bloc.stream.firstWhere(
              (state) => state.sizeNotAdded,
            );
            bloc.add(const CalculatorSizePillEdited(['48Inch', '100Inch']));
            final told = await refused;
            expect(told.toast, const CalculatorSizeNotAddedToast());
            expect(told.valueText, '5.63');
            expect(saysTheSize(told, '48in x 96in'), isTrue);
            final cleared = bloc.stream.firstWhere(
              (state) => !state.sizeNotAdded,
            );
            bloc.add(const CalculatorKeySelected('Length'));
            expect((await cleared).toast, isNull);
          },
          verify: (bloc) async =>
              expect((await storedSheets()).first, '48in x 96in'),
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a key the tape refuses clears that Alert too, after an Update',
          build: () => bloc,
          act: (bloc) async {
            await acceptFirstCount(bloc);
            stores.writeFailure = const CalculatorFailure(
              errorType: CalculatorErrorType.storageError,
            );
            final refused = bloc.stream.firstWhere(
              (state) => state.sizeNotAdded,
            );
            bloc.add(const CalculatorSizePillEdited(['48Inch', '100Inch']));
            await refused;
            final cleared = bloc.stream.firstWhere(
              (state) => !state.sizeNotAdded,
            );
            bloc.add(const CalculatorFractionPressed());
            expect((await cleared).refusal, isNotNull);
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'with nobody signed in the Update says nothing of its own: the '
          'app answers that with the sign-in screen',
          build: () => bloc,
          act: (bloc) async {
            await acceptFirstCount(bloc);
            stores.signedIn = false;
            bloc
              ..add(const CalculatorSizePillEdited(['48Inch', '100Inch']))
              ..add(const CalculatorGroupSelected(1));
            await bloc.stream.firstWhere(
              (state) => state.currentGroupIndex == 1,
            );
          },
          verify: (bloc) {
            expect(bloc.state.sizeNotAdded, isFalse);
            expect(bloc.state.toast, isNull);
            expect(bloc.state.valueText, '5.63');
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a field left as the editor opened it keeps the stored measure '
          'exactly: 7-5/8in shows as 7.63Inch, and Update on the other '
          'field alone leaves it 7-5/8in (row 513)',
          build: () => bloc,
          act: (bloc) async {
            await stores.addSize(
              StoredSize(
                store: SizeStore.sheet,
                width: bloc.state.sizeEntryLength('7Inch5/8')!,
                height: bloc.state.sizeEntryLength('15Inch5/8')!,
                position: 0,
              ),
            );
            type180SquareFeet(bloc);
            final offered = await bloc.stream.firstWhere(
              (state) => state.materialCounts.length == 4,
            );
            final counted = bloc.stream.firstWhere(
              (state) => state.countOnDisplay != null,
            );
            bloc.add(CalculatorSuggestionAccepted(countOffers(offered).last));
            final pill =
                (await counted).dependentKeys.single
                    as CalculatorStoredSizePill;
            expect(pill.editorFields, ['7.63Inch', '15.63Inch']);
            final updated = bloc.stream.firstWhere(
              (state) => saysTheSize(state, '7.63in x 16in'),
            );
            bloc.add(
              CalculatorSizePillEdited([pill.editorFields.first, '16Inch']),
            );
            await updated;
          },
          verify: (bloc) async {
            final stored = await stores
                .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                .first;
            expect(
              stored.map((size) => size.width.inches),
              contains(const Rational(61, 8)),
            );
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'Update with both fields as the editor opened them writes '
          'nothing: the default stays a default',
          build: () => bloc,
          act: (bloc) async {
            await acceptFirstCount(bloc);
            bloc
              ..add(const CalculatorSizePillEdited(['48Inch', '96Inch']))
              ..add(const CalculatorGroupSelected(1));
            await bloc.stream.firstWhere(
              (state) => state.currentGroupIndex == 1,
            );
          },
          verify: (bloc) async {
            final stored = await stores
                .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                .first;
            expect(stored.first.id, isNull);
            expect(bloc.state.valueText, '5.63');
          },
        );
      });

      group('Update of a count whose stored row was deleted, with the size '
          'kept as the editor opened it, goes to the store over the real '
          'chain (rows 409, 527)', () {
        late FakeTradeStoresDatabase database;
        late TradeStoresRepositoryImpl repository;
        late CalculatorBloc storedBloc;

        setUp(() {
          database = FakeTradeStoresDatabase();
          repository = TradeStoresRepositoryFactory.create(
            database,
            now: DateTime.utc(2026, 12, 9, 10),
          );
          Modular.replaceInstance<TradeStoresRepository>(repository);
          storedBloc = Modular.get<CalculatorBloc>();
        });

        tearDown(() async {
          await storedBloc.close();
          repository.dispose();
          await database.closeChanges();
        });

        Future<List<StoredSize>> storedSheets() => repository
            .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
            .first;

        /// Types 180ft², accepts the count at the first stored row, 48in x
        /// 96in, deletes that row from the table while its count stays and
        /// waits until the store has dropped it, then
        /// answers the pill's fields as the editor opens them.
        Future<List<String>> countThenDeleteItsRow(
          CalculatorBloc bloc, {
          required int counts,
        }) async {
          type180SquareFeet(bloc);
          final offered = await bloc.stream.firstWhere(
            (state) => state.materialCounts.length == counts,
          );
          final counted = bloc.stream.firstWhere(
            (state) => state.countOnDisplay != null,
          );
          bloc.add(CalculatorSuggestionAccepted(countOffers(offered).first));
          final pill =
              (await counted).dependentKeys.single as CalculatorStoredSizePill;
          expect(bloc.state.countOnDisplay!.size.id, 'sheet_48x96in');
          final deleted = bloc.stream.firstWhere(
            (state) => state.materialCounts.length == counts - 1,
          );
          bloc.add(
            CalculatorSizeRowDeleted(bloc.state.sizeTable!.rows.first.id),
          );
          await deleted;
          await repository
              .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
              .firstWhere((sizes) => sizes.length == counts - 1);
          return pill.editorFields;
        }

        blocTest<CalculatorBloc, CalculatorState>(
          'with 48in x 96in stored twice, Update on the deleted first row '
          'rewrites the equal row still stored and the pill now names it: '
          'three rows, the count 5.63 (row 527)',
          build: () => storedBloc,
          act: (bloc) async {
            await repository.addSize(
              StoredSize(
                store: SizeStore.sheet,
                width: bloc.state.sizeEntryLength('48Inch')!,
                height: bloc.state.sizeEntryLength('96Inch')!,
                position: 0,
              ),
            );
            final fields = await countThenDeleteItsRow(bloc, counts: 4);
            final updated = bloc.stream.firstWhere(
              (state) => switch (state.countOnDisplay) {
                final count? => count.size.id != 'sheet_48x96in',
                null => false,
              },
            );
            bloc.add(CalculatorSizePillEdited(fields));
            await updated;
          },
          verify: (bloc) async {
            final stored = await storedSheets();
            expect(
              [
                for (final size in stored)
                  const QuantityFormatter().formatPieceSize(size.piece),
              ],
              ['48in x 108in', '48in x 120in', '48in x 96in'],
            );
            expect(bloc.state.countOnDisplay!.size.id, stored.last.id);
            expect(bloc.state.valueText, '5.63');
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'with 48in x 96in stored once, Update on its deleted row adds it '
          'back as a new row and the pill names that row: three rows, the '
          'count 5.63 (row 409)',
          build: () => storedBloc,
          act: (bloc) async {
            final fields = await countThenDeleteItsRow(bloc, counts: 3);
            final updated = bloc.stream.firstWhere(
              (state) =>
                  state.materialCounts.length == 3 &&
                  switch (state.countOnDisplay) {
                    final count? => count.size.id != 'sheet_48x96in',
                    null => false,
                  },
            );
            bloc.add(CalculatorSizePillEdited(fields));
            await updated;
          },
          verify: (bloc) async {
            final stored = await storedSheets();
            expect(
              [
                for (final size in stored)
                  const QuantityFormatter().formatPieceSize(size.piece),
              ],
              ['48in x 108in', '48in x 120in', '48in x 96in'],
            );
            expect(bloc.state.countOnDisplay!.size.id, stored.last.id);
            expect(bloc.state.valueText, '5.63');
          },
        );
      });

      test('the editor reads a field under the unit system in force: 0.4mm '
          'is a size under Imperial and rounds to 0mm under Metric, and a '
          'number with no unit is a size under neither', () {
        final imperial = CalculatorState.initial();
        final metric = tapeState(
          const Tape(
            preferences: CalculatorPreferences(
              system: MeasurementSystem.metric,
            ),
          ),
        );
        expect(imperial.sizeEntryLength('0.4MM'), isNotNull);
        expect(
          metric.sizeEntry('0.4MM'),
          const SizeEntryRefused(
            SizeEntryRefusal.roundsToZero,
            typed: '0.4mm',
            shownAs: '0mm',
          ),
        );
        for (final state in [imperial, metric]) {
          expect(state.sizeEntryLength('1200'), isNull);
          expect(
            state.sizeEntry('1200'),
            const SizeEntryRefused(SizeEntryRefusal.noUnit, typed: '1200'),
          );
        }
        expect(metric.sizeEntryLength('0'), isNull);
        expect(
          metric.sizeEntry('0'),
          const SizeEntryRefused(SizeEntryRefusal.zero),
        );
        expect(
          imperial.sizeEntry('4Feet20CM'),
          const SizeEntryRefused(SizeEntryRefusal.otherSystem),
        );
      });
    });
  });
}
