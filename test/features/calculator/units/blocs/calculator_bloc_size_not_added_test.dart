import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/calculator_test_harness.dart';

class ErrorSignalObserver extends BlocObserver {
  ErrorSignalObserver(this._inner);

  final BlocObserver _inner;

  final _firstError = Completer<Object>();

  Future<Object> get firstError => _firstError.future;

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    if (!_firstError.isCompleted) _firstError.complete(error);
    super.onError(bloc, error, stackTrace);
    _inner.onError(bloc, error, stackTrace);
  }
}

void main() {
  late FakeTradeStoresRepository stores;
  late ErrorSignalObserver errorSignal;

  setUp(() => stores = FakeTradeStoresRepository());

  tearDown(() => stores.dispose());

  CalculatorBloc blocOverStores() => calculatorBlocForTests(stores: stores);

  const appendixBRows = [
    '48in x 96in 5.63',
    '48in x 108in 5.00',
    '48in x 120in 4.50',
  ];

  List<String> rows(CalculatorState state) => [
    for (final row in state.sizeTable!.rows) '${row.sizeText} ${row.countText}',
  ];

  Future<List<StoredSize>> storedSheets() =>
      stores.watchSizes(SizeStore.sheet, MeasurementSystem.imperial).first;

  void type180SquareFeet(CalculatorBloc bloc) => bloc
    ..add(const CalculatorDigitPressed('1'))
    ..add(const CalculatorDigitPressed('8'))
    ..add(const CalculatorDigitPressed('0'))
    ..add(const CalculatorUnitSelected(Unit.foot))
    ..add(const CalculatorUnitSelected(Unit.foot));

  Future<CalculatorToast?> submit(CalculatorBloc bloc, List<String> fields) {
    final answer = Completer<CalculatorToast?>();
    bloc.add(CalculatorSizeSubmitted(fields, answer));
    return answer.future;
  }

  Future<CalculatorToast?> submitFromAClosedEditor(
    CalculatorBloc bloc,
    List<String> fields,
  ) {
    final answer = Completer<CalculatorToast?>();
    bloc.add(
      CalculatorSizeSubmitted(fields, answer, isEditorOpen: () => false),
    );
    return answer.future;
  }

  group('A delete the store throws on (Section 1.4)', () {
    blocTest<CalculatorBloc, CalculatorState>(
      'a delete the store throws on instead of answering puts the row back '
      'as a refusal does, and the error is reported on the bloc',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        );
        stores.writeError = StateError('the store broke');
        bloc.add(const CalculatorSizeRowDeleted('sheet_48x108in'));
      },
      expect: () => predicate<List<CalculatorState>>(
        (states) => equals([
          ['48in x 96in 5.63', '48in x 120in 4.50'],
          appendixBRows,
        ]).matches(states.skip(states.length - 2).map(rows).toList(), {}),
        'ends with the row taken off, then put back',
      ),
      errors: () => [isA<StateError>()],
      verify: (bloc) async {
        expect(await storedSheets(), hasLength(3));
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a delete the store throws on after newer counts arrived leaves the '
      'newer counts as they are: the swiped row does not come back over '
      'them',
      build: () {
        // The observer answers the first error the bloc reports, so the
        // test waits for the handler that ends in addError without the
        // clock; every error still goes on to the observer blocTest
        // collects its errors with.
        final previousObserver = Bloc.observer;
        addTearDown(() => Bloc.observer = previousObserver);
        Bloc.observer = errorSignal = ErrorSignalObserver(previousObserver);
        return blocOverStores();
      },
      act: (bloc) async {
        type180SquareFeet(bloc);
        final arrived = (await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        )).stores;
        final storeAnswers = Completer<void>();
        stores
          ..writeGate = storeAnswers.future
          ..writeError = StateError('the store broke');
        bloc.add(const CalculatorSizeRowDeleted('sheet_48x108in'));
        await bloc.stream.firstWhere(
          (state) => state.materialCounts.length == 2,
        );
        bloc.add(
          CalculatorTradeStoresArrived(
            arrived.copyWith(sheetSizes: [arrived.sheetSizes.first]),
          ),
        );
        await bloc.stream.firstWhere(
          (state) => state.materialCounts.length == 1,
        );
        storeAnswers.complete();
        await errorSignal.firstError;
      },
      errors: () => [isA<StateError>()],
      verify: (bloc) => expect(rows(bloc.state), [appendixBRows.first]),
    );
  });

  group('A size the store refuses in the size editor (term 2.16; decision '
      'tree rows 505, 525 and 683; CA-1538)', () {
    blocTest<CalculatorBloc, CalculatorState>(
      'a size the store refuses answers the editor "Size not added", the '
      'page shows no Alert of its own, no row is added, and Add again '
      'once the store takes it closes the editor (rows 505 and 525; '
      'CA-1538)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        );
        stores.writeFailure = const CalculatorFailure(
          errorType: CalculatorErrorType.storageError,
        );
        expect(
          await submit(bloc, ['4Feet', '12Feet']),
          const CalculatorSizeNotAddedToast(),
        );
        expect(bloc.state.toast, isNull);
        expect(bloc.state.toastsRaised, 0);
        expect(rows(bloc.state), hasLength(3));
        stores.writeFailure = null;
        final added = bloc.stream.firstWhere(
          (state) => state.materialCounts.length == 4,
        );
        expect(await submit(bloc, ['4Feet', '12Feet']), isNull);
        await added;
      },
      verify: (bloc) async {
        expect(rows(bloc.state).last, '48in x 144in 3.75');
        expect(await storedSheets(), hasLength(4));
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a store that throws instead of answering still answers the editor '
      '"Size not added", so its Add key is not held for ever, and the '
      'error is reported on the bloc (row 505)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        );
        stores.writeError = StateError('the store broke');
        expect(
          await submit(bloc, ['4Feet', '12Feet']),
          const CalculatorSizeNotAddedToast(),
        );
      },
      verify: (bloc) => expect(rows(bloc.state), hasLength(3)),
      errors: () => [isA<StateError>()],
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'with nobody signed in the add says nothing of its own and the '
      'editor closes: the app answers that with the sign-in screen (N2)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        );
        stores.signedIn = false;
        expect(await submit(bloc, ['4Feet', '12Feet']), isNull);
      },
      verify: (bloc) {
        expect(bloc.state.toast, isNull);
        expect(rows(bloc.state), hasLength(3));
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a size the store refuses after its editor closed raises the page\'s '
      'red Alert "Size not added" and answers the editor with nothing, '
      'and the next key closes the Alert (row 683)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        );
        stores.writeFailure = const CalculatorFailure(
          errorType: CalculatorErrorType.storageError,
        );
        expect(
          await submitFromAClosedEditor(bloc, ['4Feet', '12Feet']),
          isNull,
        );
        expect(bloc.state.toast, const CalculatorSizeNotAddedToast());
        expect(bloc.state.toastClosed, isFalse);
        expect(bloc.state.toastsRaised, 1);
        expect(rows(bloc.state), hasLength(3));
        bloc.add(const CalculatorOperatorPressed(Operator.add));
        await bloc.stream.firstWhere((state) => !state.sizeNotAdded);
      },
      verify: (bloc) => expect(bloc.state.toast, isNull),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a key the tape refuses while the page says "Size not added" closes '
      'that Alert and says its own refusal instead (row 683)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        );
        stores.writeFailure = const CalculatorFailure(
          errorType: CalculatorErrorType.storageError,
        );
        await submitFromAClosedEditor(bloc, ['4Feet', '12Feet']);
        expect(bloc.state.toast, const CalculatorSizeNotAddedToast());
        bloc.add(const CalculatorKeySelected('lbs'));
        await bloc.stream.firstWhere((state) => state.refusal != null);
      },
      verify: (bloc) {
        expect(bloc.state.sizeNotAdded, isFalse);
        expect(bloc.state.toast, isNot(const CalculatorSizeNotAddedToast()));
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a store that throws after the editor closed raises the same page '
      'Alert, and the error is reported on the bloc (row 683)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        );
        stores.writeError = StateError('the store broke');
        expect(
          await submitFromAClosedEditor(bloc, ['4Feet', '12Feet']),
          isNull,
        );
      },
      verify: (bloc) =>
          expect(bloc.state.toast, const CalculatorSizeNotAddedToast()),
      errors: () => [isA<StateError>()],
    );

    blocTest<CalculatorBloc, CalculatorState>(
      '"+ Add size" closes the page\'s "Size not added" Alert, and a size '
      'the store takes after the editor closed raises nothing (row 683)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        );
        stores.writeFailure = const CalculatorFailure(
          errorType: CalculatorErrorType.storageError,
        );
        await submitFromAClosedEditor(bloc, ['4Feet', '12Feet']);
        expect(bloc.state.sizeNotAdded, isTrue);
        bloc.add(const CalculatorSizeEditorOpened());
        await bloc.stream.firstWhere((state) => !state.sizeNotAdded);
        stores.writeFailure = null;
        final added = bloc.stream.firstWhere(
          (state) => state.materialCounts.length == 4,
        );
        expect(
          await submitFromAClosedEditor(bloc, ['4Feet', '12Feet']),
          isNull,
        );
        await added;
      },
      verify: (bloc) {
        expect(bloc.state.toast, isNull);
        expect(bloc.state.toastsRaised, 1);
        expect(rows(bloc.state), hasLength(4));
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      '"+ Add size" closes "Size not added" and does not bring back the '
      'Alert that was closed before it (row 683)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        );
        bloc.add(const CalculatorPercentPressed());
        await bloc.stream.firstWhere((state) => state.toast != null);
        bloc.add(const CalculatorToastClosed());
        await bloc.stream.firstWhere((state) => state.toastClosed);
        stores.writeFailure = const CalculatorFailure(
          errorType: CalculatorErrorType.storageError,
        );
        await submitFromAClosedEditor(bloc, ['4Feet', '12Feet']);
        expect(bloc.state.toast, const CalculatorSizeNotAddedToast());
        expect(bloc.state.toastClosed, isFalse);
        bloc.add(const CalculatorSizeEditorOpened());
        await bloc.stream.firstWhere((state) => !state.sizeNotAdded);
      },
      verify: (bloc) => expect(bloc.state.toastClosed, isTrue),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      '"+ Add size" leaves an Alert of the tape open when no size was '
      'refused',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        );
        bloc.add(const CalculatorPercentPressed());
        await bloc.stream.firstWhere((state) => state.toast != null);
        bloc
          ..add(const CalculatorSizeEditorOpened())
          ..add(const CalculatorKeypadFoldChanged(true));
        await bloc.stream.firstWhere((state) => state.isKeypadFolded);
      },
      verify: (bloc) => expect(bloc.state.toastClosed, isFalse),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'an Alert the user closed stays closed when "+ Add size" opens its '
      'editor and no size was refused: 180 Feet Feet, %, ✕ (row 457)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        );
        bloc.add(const CalculatorPercentPressed());
        await bloc.stream.firstWhere((state) => state.toast != null);
        bloc
          ..add(const CalculatorToastClosed())
          ..add(const CalculatorSizeEditorOpened())
          ..add(const CalculatorKeypadFoldChanged(true));
        await bloc.stream.firstWhere((state) => state.isKeypadFolded);
      },
      verify: (bloc) => expect(bloc.state.toastClosed, isTrue),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'with nobody signed in a closed editor\'s add raises no Alert: the '
      'app answers that with the sign-in screen (N2)',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        );
        stores.signedIn = false;
        expect(
          await submitFromAClosedEditor(bloc, ['4Feet', '12Feet']),
          isNull,
        );
      },
      verify: (bloc) {
        expect(bloc.state.toast, isNull);
        expect(bloc.state.sizeNotAdded, isFalse);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a size with three fields, one field or none is answered as not '
      'added',
      build: blocOverStores,
      act: (bloc) async {
        type180SquareFeet(bloc);
        await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        );
        expect(
          await submit(bloc, ['4Feet', '8Feet', '1Feet']),
          const CalculatorSizeNotAddedToast(),
        );
        expect(
          await submit(bloc, ['4Feet']),
          const CalculatorSizeNotAddedToast(),
        );
        expect(await submit(bloc, []), const CalculatorSizeNotAddedToast());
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
  });
}
