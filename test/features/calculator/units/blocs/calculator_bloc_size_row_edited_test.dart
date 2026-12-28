import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/data/models/trade_store_seeds.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/size_entry_parser.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../utils/calculator_test_harness.dart';

void main() {
  late FakeTradeStoresRepository stores;
  late Tape tapeBeforeUpdate;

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

  group('CA-1524: the pencil of a sheet table row (Section 1.4: "edited '
      'with the pencil"; walkthrough 11.5; rule 4.7)', () {
    List<String> rows(CalculatorState state) => [
      for (final row in state.sizeTable!.rows)
        '${row.sizeText} ${row.countText}',
    ];

    List<String> stripSizes(CalculatorState state) => [
      for (final chip in state.suggestions)
        if (chip.kind == CalculatorSuggestionKind.materialCount) chip.basis!,
    ];

    void type180SquareFeet(CalculatorBloc bloc) => bloc
      ..add(const CalculatorDigitPressed('1'))
      ..add(const CalculatorDigitPressed('8'))
      ..add(const CalculatorDigitPressed('0'))
      ..add(const CalculatorUnitSelected(Unit.foot))
      ..add(const CalculatorUnitSelected(Unit.foot));

    Future<void> counted(CalculatorBloc bloc) =>
        bloc.stream.firstWhere((state) => state.materialCounts.isNotEmpty);

    Future<CalculatorToast?> edit(
      CalculatorBloc bloc,
      CalculatorSizeRow row,
      List<String> fields,
    ) {
      final answer = Completer<CalculatorToast?>();
      bloc.add(CalculatorSizeRowEdited(row, fields, answer));
      return answer.future;
    }

    Future<CalculatorToast?> editFromAClosedEditor(
      CalculatorBloc bloc,
      CalculatorSizeRow row,
      List<String> fields,
    ) {
      final answer = Completer<CalculatorToast?>();
      bloc.add(
        CalculatorSizeRowEdited(row, fields, answer, isEditorOpen: () => false),
      );
      return answer.future;
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'a row starts the editor on its size in key faces, width first: '
      '48in x 96in opens on 48 Inch and 96 Inch (term 2.16, row 633), and '
      'is said as 48 by 96 in inches',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
      },
      verify: (bloc) {
        expect(
          [for (final row in bloc.state.sizeTable!.rows) row.editorFields],
          [
            ['48 Inch', '96 Inch'],
            ['48 Inch', '108 Inch'],
            ['48 Inch', '120 Inch'],
          ],
        );
        final first = bloc.state.sizeTable!.rows.first;
        expect(
          (first.widthNumber, first.heightNumber, first.sideUnit),
          ('48', '96', Unit.inch),
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a side the table writes as zero is said as the smallest step its '
      'editor opens on: the user\'s 0.001in x 96in opens on 0.01 Inch and '
      'is said as 0.01 by 96 in inches (row 633)',
      build: blocOverStores,
      act: (bloc) async {
        await stores.addSize(
          StoredSize(
            store: SizeStore.sheet,
            width: Length.exact(Rational(1, 1000), unit: Unit.inch),
            height: const Length(96 * Length.ticksPerInch, unit: Unit.inch),
            position: 0,
          ),
        );
        type180SquareFeet(bloc);
        await counted(bloc);
      },
      verify: (bloc) {
        final tiny = bloc.state.sizeTable!.rows.last;
        expect(tiny.editorFields, ['0.01 Inch', '96 Inch']);
        expect(
          (tiny.widthNumber, tiny.heightNumber, tiny.sideUnit),
          ('0.01', '96', Unit.inch),
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'under Metric a row starts the editor on its size in the metric '
      'faces: 1200mm x 2400mm opens on 1200 MM and 2400 MM (term 2.16, '
      'row 633), and is said as 1200 by 2400 in millimetres',
      build: signedInBloc,
      act: (bloc) async {
        bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
        type180SquareFeet(bloc);
        await counted(bloc);
      },
      verify: (bloc) {
        final first = bloc.state.sizeTable!.rows.first;
        expect(first.editorFields, ['1200 MM', '2400 MM']);
        expect(
          (first.widthNumber, first.heightNumber, first.sideUnit),
          ('1200', '2400', Unit.millimetre),
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Update on the 48in x 96in row with 48 [Inch] and 100 [Inch] '
      'rewrites that row in its place: it reads 48in x 100in at 5.40, its '
      'chip keeps its place on the strip, the other rows and the tape '
      'stay (rule 4.7; rows 221 and 222)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        tapeBeforeUpdate = bloc.state.tape;
        expect(
          await edit(bloc, bloc.state.sizeTable!.rows.first, [
            '48 Inch',
            '100 Inch',
          ]),
          isNull,
        );
        await bloc.stream.firstWhere(
          (state) => rows(state).first == '48in x 100in 5.40',
        );
      },
      verify: (bloc) async {
        expect(rows(bloc.state), [
          '48in x 100in 5.40',
          '48in x 108in 5.00',
          '48in x 120in 4.50',
        ]);
        expect(stripSizes(bloc.state), [
          '48in x 100in',
          '48in x 108in',
          '48in x 120in',
        ]);
        expect(bloc.state.tape, tapeBeforeUpdate);
        final stored = await stores
            .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
            .first;
        expect(stored, hasLength(3));
        expect(stored.first.height.inches, const Rational(100));
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Update rewrites the width and the height each to its own measure: '
      '54 [Inch] and 144 [Inch] on the second row read 54in x 144in at '
      '3.33',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        await edit(bloc, bloc.state.sizeTable!.rows[1], [
          '54 Inch',
          '144 Inch',
        ]);
        await bloc.stream.firstWhere(
          (state) => rows(state)[1].startsWith('54in x 144in'),
        );
      },
      verify: (bloc) {
        expect(rows(bloc.state), [
          '48in x 96in 5.63',
          '54in x 144in 3.33',
          '48in x 120in 4.50',
        ]);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a size the store refuses is answered "Size not added" and the row '
      'stays as it was; Update again once the store takes it rewrites '
      'the row (rows 505 and 525)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        final row = bloc.state.sizeTable!.rows.first;
        stores.writeFailure = const CalculatorFailure(
          errorType: CalculatorErrorType.storageError,
        );
        expect(
          await edit(bloc, row, ['48 Inch', '100 Inch']),
          const CalculatorSizeNotAddedToast(),
        );
        expect(rows(bloc.state).first, '48in x 96in 5.63');
        expect(bloc.state.toast, isNull);
        stores.writeFailure = null;
        expect(await edit(bloc, row, ['48 Inch', '100 Inch']), isNull);
        await bloc.stream.firstWhere(
          (state) => rows(state).first == '48in x 100in 5.40',
        );
      },
      verify: (bloc) {
        expect(rows(bloc.state).first, '48in x 100in 5.40');
        expect(bloc.state.toastsRaised, 0);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'an Update the store refuses after its editor closed raises the '
      'page\'s red Alert "Size not added" and answers the editor with '
      'nothing, the row stays, and the next editor closes the Alert (rows '
      '505, 525 and 683)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        stores.writeFailure = const CalculatorFailure(
          errorType: CalculatorErrorType.storageError,
        );
        expect(
          await editFromAClosedEditor(bloc, bloc.state.sizeTable!.rows.first, [
            '48 Inch',
            '100 Inch',
          ]),
          isNull,
        );
        expect(bloc.state.toast, const CalculatorSizeNotAddedToast());
        expect(bloc.state.toastClosed, isFalse);
        expect(bloc.state.toastsRaised, 1);
        expect(rows(bloc.state).first, '48in x 96in 5.63');
        bloc.add(const CalculatorSizeEditorOpened());
        await bloc.stream.firstWhere((state) => !state.sizeNotAdded);
      },
      verify: (bloc) => expect(bloc.state.toast, isNull),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'an Update the store takes after its editor closed rewrites the row '
      'and raises nothing (row 683)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        final rewritten = bloc.stream.firstWhere(
          (state) => rows(state).first == '48in x 100in 5.40',
        );
        expect(
          await editFromAClosedEditor(bloc, bloc.state.sizeTable!.rows.first, [
            '48 Inch',
            '100 Inch',
          ]),
          isNull,
        );
        await rewritten;
      },
      verify: (bloc) {
        expect(bloc.state.toast, isNull);
        expect(bloc.state.toastsRaised, 0);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a store that throws on an Update after its editor closed raises the '
      'same page Alert, and the error is reported on the bloc (row 683)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        stores.writeError = StateError('the store broke');
        expect(
          await editFromAClosedEditor(bloc, bloc.state.sizeTable!.rows.first, [
            '48 Inch',
            '100 Inch',
          ]),
          isNull,
        );
      },
      verify: (bloc) {
        expect(bloc.state.toast, const CalculatorSizeNotAddedToast());
        expect(rows(bloc.state).first, '48in x 96in 5.63');
      },
      errors: () => [isA<StateError>()],
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'with nobody signed in a closed editor\'s Update raises no Alert: the '
      'sign-in screen answers it (row 505)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        stores.signedIn = false;
        expect(
          await editFromAClosedEditor(bloc, bloc.state.sizeTable!.rows.first, [
            '48 Inch',
            '100 Inch',
          ]),
          isNull,
        );
      },
      verify: (bloc) {
        expect(bloc.state.toast, isNull);
        expect(bloc.state.sizeNotAdded, isFalse);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'with nobody signed in Update is answered with nothing to say, since '
      'the sign-in screen answers it, and the row stays (row 505)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        stores.signedIn = false;
        expect(
          await edit(bloc, bloc.state.sizeTable!.rows.first, [
            '48 Inch',
            '100 Inch',
          ]),
          isNull,
        );
      },
      verify: (bloc) {
        expect(rows(bloc.state).first, '48in x 96in 5.63');
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'the Imperial default 48in x 96in rewritten to 48in x 100in becomes '
      'the user\'s size: under Metric its row reads 1219mm x 2540mm '
      'after the metric defaults, and back under Imperial it reads 48in '
      'x 100in in its place (row 632)',
      build: signedInBloc,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        await edit(bloc, bloc.state.sizeTable!.rows.first, [
          '48 Inch',
          '100 Inch',
        ]);
        await bloc.stream.firstWhere(
          (state) => rows(state).first == '48in x 100in 5.40',
        );
        bloc
          ..add(const CalculatorResetRequested())
          ..add(const CalculatorUnitSystemChanged(UnitSystem.metric));
        type180SquareFeet(bloc);
        final metric = await bloc.stream.firstWhere(
          (state) =>
              state.tape.preferences.system == MeasurementSystem.metric &&
              state.materialCounts.isNotEmpty,
        );
        expect(
          [for (final row in metric.sizeTable!.rows) row.sizeText],
          [
            '1200mm x 2400mm',
            '1200mm x 2700mm',
            '1200mm x 3000mm',
            '1219mm x 2540mm',
          ],
        );
        bloc
          ..add(const CalculatorResetRequested())
          ..add(const CalculatorUnitSystemChanged(UnitSystem.imperial));
        type180SquareFeet(bloc);
        await bloc.stream.firstWhere(
          (state) =>
              state.tape.preferences.system == MeasurementSystem.imperial &&
              state.materialCounts.isNotEmpty,
        );
      },
      verify: (bloc) {
        expect(rows(bloc.state), [
          '48in x 100in 5.40',
          '48in x 108in 5.00',
          '48in x 120in 4.50',
        ]);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'fields that spell no size, a size too long to keep, three fields, one '
      'field and no fields are each answered "Size not added" and nothing is '
      'rewritten',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        final row = bloc.state.sizeTable!.rows.first;
        for (final fields in [
          ['0Inch', '100 Inch'],
          ['48', '100 Inch'],
          ['99999999999999Inch', '100 Inch'],
          ['48 Inch', '100 Inch', '12 Inch'],
          ['48 Inch'],
          <String>[],
        ]) {
          expect(
            await edit(bloc, row, fields),
            const CalculatorSizeNotAddedToast(),
            reason: '$fields',
          );
        }
      },
      verify: (bloc) async {
        expect(rows(bloc.state), [
          '48in x 96in 5.63',
          '48in x 108in 5.00',
          '48in x 120in 4.50',
        ]);
        expect(
          await stores
              .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
              .first,
          hasLength(3),
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Update with the fields as the editor opened them writes nothing: '
      'under Metric the user\'s 48in x 96in opens on 1219 MM and 2438 MM, '
      'and Update leaves it 48in x 96in, not 47.99in x 95.98in',
      build: signedInBloc,
      act: (bloc) async {
        bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
        await stores.addSize(
          const StoredSize(
            store: SizeStore.sheet,
            width: Length(48 * Length.ticksPerInch, unit: Unit.inch),
            height: Length(96 * Length.ticksPerInch, unit: Unit.inch),
            position: 0,
          ),
        );
        type180SquareFeet(bloc);
        await counted(bloc);
        final row = bloc.state.sizeTable!.rows.last;
        expect(row.editorFields, ['1219 MM', '2438 MM']);
        expect(await edit(bloc, row, row.editorFields), isNull);
      },
      verify: (bloc) async {
        final kept =
            (await stores
                    .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                    .first)
                .last;
        expect(
          (kept.width, kept.height),
          (
            const Length(48 * Length.ticksPerInch, unit: Unit.inch),
            const Length(96 * Length.ticksPerInch, unit: Unit.inch),
          ),
        );
      },
    );

    StoredSize userSize(int widthInches, int heightInches) => StoredSize(
      store: SizeStore.sheet,
      width: Length(widthInches * Length.ticksPerInch, unit: Unit.inch),
      height: Length(heightInches * Length.ticksPerInch, unit: Unit.inch),
      position: 0,
    );

    Future<StoredSize> lastStoredSheet() async =>
        (await stores
                .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                .first)
            .last;

    blocTest<CalculatorBloc, CalculatorState>(
      'under Metric only the retyped field is read: the user\'s 48in x '
      '96in opens on 1219 MM and 2438 MM, and with Width retyped as 2540 '
      '[MM] it is stored as 48in x 100in, its Length kept as stored, not '
      'read back from 1219 MM as 47.99in',
      build: signedInBloc,
      act: (bloc) async {
        bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
        await stores.addSize(userSize(48, 96));
        type180SquareFeet(bloc);
        await counted(bloc);
        final row = bloc.state.sizeTable!.rows.last;
        expect(row.editorFields, ['1219 MM', '2438 MM']);
        expect(await edit(bloc, row, ['1219 MM', '2540MM']), isNull);
      },
      verify: (bloc) async {
        final kept = await lastStoredSheet();
        expect(
          kept.width,
          const Length(48 * Length.ticksPerInch, unit: Unit.inch),
        );
        expect(kept.height.inches, const Rational(100));
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'under Metric a retyped Length alone is read: the user\'s 48in x '
      '96in with Length retyped as 1300 [MM] keeps its Width as stored, '
      '96in, not read back from 2438 MM as 95.98in',
      build: signedInBloc,
      act: (bloc) async {
        bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
        await stores.addSize(userSize(48, 96));
        type180SquareFeet(bloc);
        await counted(bloc);
        final row = bloc.state.sizeTable!.rows.last;
        expect(await edit(bloc, row, ['1300MM', '2438 MM']), isNull);
      },
      verify: (bloc) async {
        final kept = await lastStoredSheet();
        expect(
          kept.height,
          const Length(96 * Length.ticksPerInch, unit: Unit.inch),
        );
        expect(kept.width.inches.toDouble(), closeTo(51.18, 0.01));
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a side too large to spell under Metric opens on a face the editor '
      'refuses as too large, and Update with nothing changed writes '
      'nothing: the user\'s 19999999.99in x 96in opens on 508000000 MM',
      build: signedInBloc,
      act: (bloc) async {
        bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
        await stores.addSize(
          userSize(48, 96).copyWith(
            width: const SizeEntryParser().lengthOf(
              '19999999.99Inch',
              MeasurementSystem.imperial,
            ),
          ),
        );
        type180SquareFeet(bloc);
        await counted(bloc);
        final row = bloc.state.sizeTable!.rows.last;
        expect(row.editorFields.first, '508000000 MM');
        expect(
          bloc.state.sizeEntry(row.editorFields.first),
          const SizeEntryRefused(SizeEntryRefusal.tooLarge),
        );
        expect(await edit(bloc, row, row.editorFields), isNull);
      },
      verify: (bloc) async {
        final kept = await lastStoredSheet();
        expect(kept.width.inches.toDouble(), 19999999.99);
        expect(
          kept.height,
          const Length(96 * Length.ticksPerInch, unit: Unit.inch),
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'the pencil on a changed default shown under the other system opens '
      'on it, and Update rewrites that stored row, not a new one: the '
      'Imperial 48in x 96in edited to 48in x 100in reads 1219mm x 2540mm '
      'under Metric, its Width retyped there as 2600 [MM] reads 1219mm x '
      '2600mm, and back under Imperial it reads 48in x 102.36in in the '
      'default\'s place (row 632)',
      build: signedInBloc,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        await edit(bloc, bloc.state.sizeTable!.rows.first, [
          '48 Inch',
          '100 Inch',
        ]);
        await bloc.stream.firstWhere(
          (state) => rows(state).first == '48in x 100in 5.40',
        );
        bloc
          ..add(const CalculatorResetRequested())
          ..add(const CalculatorUnitSystemChanged(UnitSystem.metric));
        type180SquareFeet(bloc);
        final metric = await bloc.stream.firstWhere(
          (state) =>
              state.tape.preferences.system == MeasurementSystem.metric &&
              state.materialCounts.isNotEmpty,
        );
        final changedDefault = metric.sizeTable!.rows.last;
        expect(changedDefault.sizeText, '1219mm x 2540mm');
        expect(changedDefault.editorFields, ['1219 MM', '2540 MM']);
        expect(await edit(bloc, changedDefault, ['1219 MM', '2600MM']), isNull);
        final rewritten = await bloc.stream.firstWhere(
          (state) => state.sizeTable!.rows.last.sizeText != '1219mm x 2540mm',
        );
        expect(
          [for (final row in rewritten.sizeTable!.rows) row.sizeText],
          [
            '1200mm x 2400mm',
            '1200mm x 2700mm',
            '1200mm x 3000mm',
            '1219mm x 2600mm',
          ],
        );
        bloc
          ..add(const CalculatorResetRequested())
          ..add(const CalculatorUnitSystemChanged(UnitSystem.imperial));
        type180SquareFeet(bloc);
        await bloc.stream.firstWhere(
          (state) =>
              state.tape.preferences.system == MeasurementSystem.imperial &&
              state.materialCounts.isNotEmpty,
        );
      },
      verify: (bloc) async {
        expect(
          [for (final row in bloc.state.sizeTable!.rows) row.sizeText],
          ['48in x 102.36in', '48in x 108in', '48in x 120in'],
        );
        expect(
          await stores
              .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
              .first,
          hasLength(3),
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Update with nothing changed on a row deleted while its editor was '
      'open adds it back as a new row after the last, at the size it '
      'was: 48in x 96in at 5.63 (row 409)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        final row = bloc.state.sizeTable!.rows.first;
        bloc.add(CalculatorSizeRowDeleted(row.id));
        await bloc.stream.firstWhere(
          (state) => state.sizeTable!.rows.length == 2,
        );
        final addedBack = bloc.stream.firstWhere(
          (state) => state.sizeTable!.rows.length == 3,
        );
        expect(await edit(bloc, row, row.editorFields), isNull);
        await addedBack;
      },
      verify: (bloc) async {
        expect(rows(bloc.state), [
          '48in x 108in 5.00',
          '48in x 120in 4.50',
          '48in x 96in 5.63',
        ]);
        expect(
          await stores
              .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
              .first,
          hasLength(3),
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Update with nothing changed on a default another phone edited '
      'while its editor was open writes nothing, so the other edit '
      'stands: 48in x 144in at 3.75, no 48in x 96in added back (row 409)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        final row = bloc.state.sizeTable!.rows.first;
        final stored = await stores
            .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
            .first;
        final editedElsewhere = bloc.stream.firstWhere(
          (state) => state.sizeTable!.rowById(row.id) == null,
        );
        await stores.updateSize(
          stored.first.copyWith(
            height: Length(144 * Length.ticksPerInch, unit: Unit.inch),
          ),
        );
        await editedElsewhere;
        expect(await edit(bloc, row, row.editorFields), isNull);
      },
      verify: (bloc) async {
        expect(rows(bloc.state), [
          '48in x 144in 3.75',
          '48in x 108in 5.00',
          '48in x 120in 4.50',
        ]);
        expect(
          await stores
              .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
              .first,
          hasLength(3),
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Update with nothing changed on a default writes nothing, so the '
      'default does not become the user\'s size: under Metric the sheets '
      'stay the three metric defaults (row 632)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        final row = bloc.state.sizeTable!.rows.first;
        expect(await edit(bloc, row, row.editorFields), isNull);
      },
      verify: (bloc) async {
        expect(
          await stores
              .watchSizes(SizeStore.sheet, MeasurementSystem.metric)
              .first,
          TradeStoreSeeds.sizes(SizeStore.sheet, MeasurementSystem.metric),
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a store that throws instead of answering an Update still answers '
      'the editor "Size not added", the row stays, and the error is '
      'reported on the bloc (row 505)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        stores.writeError = StateError('the store broke');
        expect(
          await edit(bloc, bloc.state.sizeTable!.rows.first, [
            '48 Inch',
            '100 Inch',
          ]),
          const CalculatorSizeNotAddedToast(),
        );
      },
      verify: (bloc) => expect(rows(bloc.state).first, '48in x 96in 5.63'),
      errors: () => [isA<StateError>()],
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a row deleted while its editor was open is added back by Update '
      'as a new row after the last, 48in x 100in at 5.40 (row 409)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await counted(bloc);
        final row = bloc.state.sizeTable!.rows.first;
        bloc.add(CalculatorSizeRowDeleted(row.id));
        await bloc.stream.firstWhere(
          (state) => state.sizeTable!.rows.length == 2,
        );
        final addedBack = bloc.stream.firstWhere(
          (state) => state.sizeTable!.rows.length == 3,
        );
        expect(await edit(bloc, row, ['48 Inch', '100 Inch']), isNull);
        await addedBack;
      },
      verify: (bloc) => expect(rows(bloc.state), [
        '48in x 108in 5.00',
        '48in x 120in 4.50',
        '48in x 100in 5.40',
      ]),
    );
  });
}
