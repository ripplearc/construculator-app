import 'dart:async';

import 'package:auto_injector/auto_injector.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/calculator_module.dart';
import 'package:construculator/features/calculator/domain/repositories/group_order_repository.dart';
import 'package:construculator/features/calculator/domain/repositories/trade_stores_repository.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier.dart';
import 'package:construculator/libraries/calculation/domain/entities/calculation_session.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
import 'package:construculator/libraries/calculation/domain/repositories/unsaved_tape_repository.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/start_test_session.dart';
import '../../utils/calculator_test_harness.dart';

class _RefusableHistory extends FakeCalculationSessionRepository {
  Completer<void>? gate;

  Completer<void>? deleteGate;

  final saveAnswers = <Future<void>>[];

  final deleteAnswers = <Future<void>>[];

  @override
  Stream<List<CalculationSession>> watchSessions() =>
      Stream.value(List.unmodifiable(sessions));

  @override
  Future<Either<Failure, CalculationSession>> bankSession(
    Tape tape, {
    String? title,
  }) {
    final answer = _saveOnceOpen(tape, title);
    saveAnswers.add(answer);
    return answer;
  }

  @override
  Future<Either<Failure, void>> deleteSession(String id) {
    final answer = _deleteOnceOpen(id);
    deleteAnswers.add(answer);
    return answer;
  }

  Future<Either<Failure, CalculationSession>> _saveOnceOpen(
    Tape tape,
    String? title,
  ) async {
    await gate?.future;
    return super.bankSession(tape, title: title);
  }

  Future<Either<Failure, void>> _deleteOnceOpen(String id) async {
    await deleteGate?.future;
    return super.deleteSession(id);
  }
}

void main() {
  late CalculatorTestHarness harness;
  late FakeTradeStoresRepository stores;
  late _RefusableHistory history;
  late FakeClockImpl clock;
  late CalculatorBloc bloc;
  AutoInjector? modularRoot;

  // The real chain from the module: the bloc over the settings repository
  // over the auth fakes, with the harness's fakes in place of the
  // bootstrap's so a test can sign a profile in and announce changes.
  setUp(() {
    // ignore: no_direct_instantiation
    harness = CalculatorTestHarness();
    Modular.init(CalculatorModule(FakeAppBootstrapFactory.create()));
    modularRoot ??= Modular.get<AutoInjector>();
    startTestSession();
    Modular.replaceInstance<AuthNotifier>(harness.authNotifier);
    Modular.replaceInstance<AuthManager>(harness.authManager);
    Modular.replaceInstance<ActiveUserProvider>(harness.activeUserProvider);
    stores = FakeTradeStoresRepository();
    // TODO: [CA-1536] Build the bloc over the real TradeStoresRepositoryImpl
    // and a fake database, as the use case tests do.
    // https://ripplearc.youtrack.cloud/issue/CA-1536
    Modular.replaceInstance<TradeStoresRepository>(stores);
    // ignore: no_direct_instantiation
    history = _RefusableHistory();
    Modular.replaceInstance<CalculationSessionRepository>(history);
    clock = FakeClockImpl(history.now);
    Modular.replaceInstance<Clock>(clock);
    Modular.replaceInstance<GroupOrderRepository>(harness.groupOrder);
    bloc = Modular.get<CalculatorBloc>();
  });

  tearDown(() async {
    // leaving banks the open tape, so history outlives the bloc
    await bloc.close();
    stores.dispose();
    history.dispose();
    Modular.destroy();
    // Modular.destroy() empties this test's module injector but leaves it in
    // the root, and every later lookup walks all of them: without this the
    // file slows with each test (104 s instead of 5 s at 325 tests).
    (modularRoot as dynamic)?.injectorsList.clear();
    harness.dispose();
  });

  /// The tape after [keys] pressed on the engine directly, the expectation
  /// every bloc test is held to: the bloc adds nothing of its own.
  Tape pressed(String keys, {Tape tape = const Tape()}) {
    var current = tape;
    for (final key in keys.split(' ')) {
      if (key.isEmpty) continue;
      if (key == 'C') {
        current = const Tape();
        continue;
      }
      final outcome = switch (key) {
        'ft' => current.pressUnit(Unit.foot),
        'in' => current.pressUnit(Unit.inch),
        'yd' => current.pressUnit(Unit.yard),
        'm' => current.pressUnit(Unit.metre),
        'mm' => current.pressUnit(Unit.millimetre),
        'lbs' => current.pressUnit(Unit.pound),
        'bf' => current.pressUnit(Unit.boardFoot),
        'ton' => current.pressUnit(Unit.ton),
        '/' => current.typeFraction(),
        '×' => current.pressOperator(Operator.multiply),
        '÷' => current.pressOperator(Operator.divide),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '=' => current.pressEquals(),
        '%' => current.pressPercent(),
        '⌫' => current.backspace(),
        '(' => current.pressBracket(),
        '[DMS]' => current.pressDmsKey(),
        'pill' => current.reInput(),
        '[SIN]' => current.pressTrigKey(TrigFunction.sine),
        '[COS]' => current.pressTrigKey(TrigFunction.cosine),
        '[TAN]' => current.pressTrigKey(TrigFunction.tangent),
        '[ASIN]' => current.pressTrigKey(TrigFunction.arcsine),
        '[ACOS]' => current.pressTrigKey(TrigFunction.arccosine),
        '[ATAN]' => current.pressTrigKey(TrigFunction.arctangent),
        // the key names an area for its trade, or does what every
        // function key does
        '[Drywal]' => switch (current.pressTradeKey(Trade.drywall)) {
          final named? => named,
          null => current.pressFunctionKey('Drywal'),
        },
        _ when key.startsWith('tap:') => current.tapChip(
          int.parse(key.substring(4)),
        ),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
          keyWantsUnit: !PlainNumberKeys.all.contains(
            key.substring(1, key.length - 1),
          ),
          readsDegrees: key == '[${PlainNumberKeys.pitch}]',
        ),
        _ => current.typeDigit(key),
      };
      if (outcome case TapeChanged(:final tape)) current = tape;
    }
    return current;
  }

  CalculatorState tapeState(Tape tape, {TapeNotice? notice}) =>
      CalculatorState(tape: tape, notice: notice);

  /// The tape an operator opens after the result [finished] ends on (rule
  /// 4.9): the result carried forward as a Calc chip, then [keys].
  Tape carriedForward(String finished, String keys) => pressed(
    keys,
    tape: Tape(
      chips: [
        switch (pressed(finished).chips.last) {
          ResultChip(:final value) => ResultChip(
            key: Tape.calcKey,
            value: value,
          ),
          final chip => chip,
        },
      ],
    ),
  );

  void type(CalculatorBloc bloc, String keys) {
    for (final key in keys.split(' ')) {
      bloc.add(switch (key) {
        'ft' => const CalculatorUnitSelected(Unit.foot),
        'in' => const CalculatorUnitSelected(Unit.inch),
        'yd' => const CalculatorUnitSelected(Unit.yard),
        'lbs' => const CalculatorKeySelected('lbs'),
        '×' => const CalculatorOperatorPressed(Operator.multiply),
        '÷' => const CalculatorOperatorPressed(Operator.divide),
        '+' => const CalculatorOperatorPressed(Operator.add),
        '−' => const CalculatorOperatorPressed(Operator.subtract),
        '=' => const CalculatorEqualsPressed(),
        '(' => const CalculatorControlActioned(ControlAction.paren),
        '⌫' => const CalculatorControlActioned(ControlAction.delete),
        'C' => const CalculatorControlActioned(ControlAction.clearAll),
        'SIN' || 'COS' || 'ATAN' => CalculatorKeySelected(key),
        _ when key.startsWith('tap:') => CalculatorChipTapped(
          int.parse(key.substring(4)),
        ),
        _ when key.startsWith('[') => CalculatorKeySelected(
          key.substring(1, key.length - 1),
        ),
        _ => CalculatorDigitPressed(key),
      });
    }
  }

  Future<void> cardShows(CalculatorBloc bloc) =>
      bloc.stream.firstWhere((state) => state.bankedTape != null);

  blocTest<CalculatorBloc, CalculatorState>(
    'a tape the store refuses shows no card: the key still does its job '
    'and nothing claims to be saved; the red Alert "Not saved to '
    'history" says so once the store has answered (CA-1555)',
    build: () => bloc,
    setUp: () => history.writeFailure = const CalculatorFailure(
      errorType: CalculatorErrorType.storageError,
    ),
    act: (bloc) => type(bloc, '2 + 3 = 9 C'),
    skip: 4,
    expect: () => [
      tapeState(pressed('9')),
      CalculatorState.initial(),
      CalculatorState.initial().copyWith(
        unsavedTape: () => pressed('2 + 3 ='),
        toastsRaised: 1,
      ),
    ],
    verify: (bloc) {
      expect(history.bankCallCount, 1);
      expect(history.sessions, isEmpty);
      expect(bloc.state.toast, isA<CalculatorNotSavedToHistoryToast>());
    },
  );

  group('CA-1555: history refuses a save, or refuses to take a session '
      'back out (decision tree row 600)', () {
    const refused = CalculatorFailure(
      errorType: CalculatorErrorType.storageError,
    );

    Future<void> alertShows(CalculatorBloc bloc) =>
        bloc.stream.firstWhere((state) => state.unsavedTape != null);

    Future<void> tapeStays(CalculatorBloc bloc) =>
        bloc.stream.firstWhere((state) => state.tapeLeftInHistory != null);

    Future<void> tapeShows(CalculatorBloc bloc, Tape tape) =>
        bloc.stream.firstWhere((state) => state.tape == tape);

    /// Types [keys] and waits until the display reads [value].
    Future<void> typeUntil(CalculatorBloc bloc, String keys, String value) {
      type(bloc, keys);
      return bloc.stream.firstWhere((state) => state.valueText == value);
    }

    /// History has answered the last save it was asked for. The bloc waits
    /// for the same answer and asked first, so it has it already.
    Future<void> saveAnswered() => history.saveAnswers.last;

    /// History has answered the last delete it was asked for, and the bloc
    /// has that answer already, as in [saveAnswered].
    Future<void> deleteAnswered() => history.deleteAnswers.last;

    /// The calculator opened again in the same session of the app.
    CalculatorBloc reopened() {
      final next = Modular.get<CalculatorBloc>();
      addTearDown(next.close);
      return next;
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'Case A on a key after a result: the key does its job, the Alert '
      'shows, and Undo has nothing to bring back',
      build: () => bloc,
      setUp: () => history.writeFailure = refused,
      act: (bloc) async {
        type(bloc, '5 + 5 = 9');
        await alertShows(bloc);
        bloc.add(const CalculatorUndoPressed());
      },
      skip: 4,
      expect: () => [
        tapeState(pressed('9')),
        tapeState(
          pressed('9'),
        ).copyWith(unsavedTape: () => pressed('5 + 5 ='), toastsRaised: 1),
      ],
      verify: (_) => expect(history.sessions, isEmpty),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Case A on an operator after a result: the result is carried on '
      'and the Alert shows',
      build: () => bloc,
      setUp: () => history.writeFailure = refused,
      act: (bloc) async {
        type(bloc, '5 + 5 = ×');
        await alertShows(bloc);
      },
      skip: 5,
      expect: () => [
        tapeState(
          carriedForward('5 + 5 =', '×'),
        ).copyWith(unsavedTape: () => pressed('5 + 5 ='), toastsRaised: 1),
      ],
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Case A on C: the tape clears and the Alert shows',
      build: () => bloc,
      setUp: () => history.writeFailure = refused,
      act: (bloc) async {
        type(bloc, '5 + 5 = C');
        await alertShows(bloc);
      },
      skip: 4,
      expect: () => [
        CalculatorState.initial(),
        CalculatorState.initial().copyWith(
          unsavedTape: () => pressed('5 + 5 ='),
          toastsRaised: 1,
        ),
      ],
    );

    for (final (key, after) in const [('4', '9 4'), ('C', '')]) {
      blocTest<CalculatorBloc, CalculatorState>(
        'the next key, $key, closes "Not saved to history" and forgets '
        'the refused tape',
        build: () => bloc,
        setUp: () => history.writeFailure = refused,
        act: (bloc) async {
          type(bloc, '2 + 3 = 9');
          await alertShows(bloc);
          type(bloc, key);
        },
        skip: 6,
        expect: () => [tapeState(pressed(after)).copyWith(toastsRaised: 1)],
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'a refused key closes the Alert too',
      build: () => bloc,
      setUp: () => history.writeFailure = refused,
      act: (bloc) async {
        type(bloc, '2 + 3 = 9');
        await alertShows(bloc);
        type(bloc, '=');
      },
      verify: (bloc) => expect(bloc.state.unsavedTape, isNull),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a strip chip leaves the Alert up and does not say it again, as '
      'it leaves the "Saved to history" card up (row 609)',
      build: () => bloc,
      setUp: () => history.writeFailure = refused,
      act: (bloc) async {
        final gate = history.gate = Completer<void>();
        type(bloc, '5 + 5 = 1 2 ft');
        await bloc.stream.firstWhere((state) => state.valueText == '12ft');
        gate.complete();
        await alertShows(bloc);
        bloc.add(CalculatorSuggestionAccepted(bloc.state.conversions.first));
        await bloc.stream.first;
        expect(bloc.state.toastsRaised, 1);
      },
      verify: (bloc) =>
          expect(bloc.state.toast, isA<CalculatorNotSavedToHistoryToast>()),
    );

    test('✕ on 5 + 5 = that history refuses: the Alert shows the next '
        'time the calculator opens, over an empty tape, and only '
        'once', () async {
      history.writeFailure = refused;
      type(bloc, '5 + 5 =');
      bloc.add(const CalculatorCloseRequested());
      await bloc.stream.firstWhere((state) => state.closesCalculator);
      await bloc.close();

      final next = reopened();
      await alertShows(next);
      expect(
        next.state,
        CalculatorState.initial().copyWith(
          unsavedTape: () => pressed('5 + 5 ='),
          toastsRaised: 1,
        ),
      );
      await next.close();

      final third = reopened();
      await typeUntil(third, '9', '9');
      expect(third.state.toastsRaised, 0);
    });

    test('leaving the page with 12 × 5 + that history refuses keeps the '
        'Alert for the next open', () async {
      history.writeFailure = refused;
      type(bloc, '1 2 × 5 +');
      await bloc.stream.firstWhere(
        (state) => state.tape == pressed('1 2 × 5 +'),
      );
      await bloc.close();

      final next = reopened();
      await alertShows(next);
      expect(next.state.unsavedTape, pressed('1 2 × 5 +'));
    });

    test('a save a key asked for that history refuses after the '
        'calculator was left keeps the Alert for the next open', () async {
      final gate = Completer<void>();
      history
        ..writeFailure = refused
        ..gate = gate;
      type(bloc, '2 + 3 = C');
      await bloc.stream.firstWhere((state) => state.tape.chips.isEmpty);
      final left = bloc.close();
      gate.complete();
      await left;

      final next = reopened();
      await alertShows(next);
      expect(next.state.unsavedTape, pressed('2 + 3 ='));
    });

    test('a tape history took leaves no Alert for the next open, nor '
        'does an empty one', () async {
      type(bloc, '5 + 5 =');
      await bloc.stream.firstWhere((state) => state.valueText == '10');
      await bloc.close();
      history.writeFailure = refused;
      await reopened().close();

      expect(Modular.get<UnsavedTapeRepository>().take(), isNull);
    });

    test('a fresh start of the app, or the next user, shows '
        'nothing', () async {
      history.writeFailure = refused;
      type(bloc, '5 + 5 =');
      await bloc.stream.firstWhere((state) => state.valueText == '10');
      await bloc.close();
      startTestSession();

      final next = reopened();
      await typeUntil(next, '9', '9');
      expect(next.state.toastsRaised, 0);
    });

    test('with nobody signed in a tape refused on leaving raises no '
        'Alert: the sign-in screen answers it', () async {
      history.signedIn = false;
      type(bloc, '5 + 5 =');
      await bloc.stream.firstWhere((state) => state.valueText == '10');
      await bloc.close();

      expect(Modular.get<UnsavedTapeRepository>().take(), isNull);
    });

    blocTest<CalculatorBloc, CalculatorState>(
      'Case B: Undo brings the banked tape back, and when history '
      'refuses to take its session out the Alert "Still in history" '
      'shows over the restored tape',
      build: () => bloc,
      act: (bloc) async {
        type(bloc, '5 + 5 = C');
        await cardShows(bloc);
        history.writeFailure = refused;
        bloc.add(const CalculatorUndoPressed());
      },
      skip: 6,
      expect: () => [
        tapeState(pressed('5 + 5 =')).copyWith(toastsRaised: 1),
        tapeState(pressed('5 + 5 =')).copyWith(
          toastsRaised: 2,
          tapeLeftInHistory: () => pressed('5 + 5 ='),
        ),
      ],
      verify: (bloc) {
        expect(bloc.state.toast, isA<CalculatorStillInHistoryToast>());
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Case B: the next save makes a second entry, which is allowed, '
      'and its key closes the Alert',
      build: () => bloc,
      act: (bloc) async {
        type(bloc, '5 + 5 = C');
        await cardShows(bloc);
        history.writeFailure = refused;
        bloc.add(const CalculatorUndoPressed());
        await tapeStays(bloc);
        history.writeFailure = null;
        type(bloc, 'C');
        await cardShows(bloc);
      },
      verify: (bloc) {
        expect(
          [for (final session in history.sessions) session.resultText],
          ['10', '10'],
        );
        expect(bloc.state.tapeLeftInHistory, isNull);
        expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Case B: a key that saves nothing closes the Alert too',
      build: () => bloc,
      act: (bloc) async {
        type(bloc, '5 + 5 = C');
        await cardShows(bloc);
        history.writeFailure = refused;
        bloc.add(const CalculatorUndoPressed());
        await tapeStays(bloc);
        type(bloc, '⌫');
      },
      verify: (bloc) {
        expect(bloc.state.tapeLeftInHistory, isNull);
        expect(bloc.state.toast, isNull);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Case B: a session history no longer has is out of it already, '
      'so Undo raises nothing',
      build: () => bloc,
      act: (bloc) async {
        type(bloc, '2 + 3 = 9');
        await cardShows(bloc);
        history.sessions.clear();
        bloc.add(const CalculatorUndoPressed());
      },
      skip: 6,
      expect: () => [tapeState(pressed('2 + 3 =')).copyWith(toastsRaised: 1)],
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'the card\'s own close, which follows its Undo, leaves the "Still '
      'in history" Alert that Undo raised meanwhile; a close of the '
      'Alert itself closes it',
      build: () => bloc,
      act: (bloc) async {
        type(bloc, '2 + 3 = 9');
        await cardShows(bloc);
        history.writeFailure = refused;
        bloc.add(const CalculatorUndoPressed());
        await tapeStays(bloc);
        // the late close gives no state of its own, so the fold after it,
        // which leaves the Alert up, shows that the close was handled
        bloc
          ..add(const CalculatorToastClosed(raised: 1))
          ..add(const CalculatorKeypadFoldChanged(true));
        await bloc.stream.firstWhere((state) => state.isKeypadFolded);
        expect(bloc.state.toastClosed, isFalse);
        expect(bloc.state.toast, isA<CalculatorStillInHistoryToast>());
        bloc.add(const CalculatorToastClosed(raised: 2));
      },
      skip: 9,
      expect: () => [
        tapeState(
          pressed('2 + 3 ='),
        ).copyWith(toastsRaised: 2, toastClosed: true, isKeypadFolded: true),
      ],
    );

    test('a save still running when the calculator opens again shows its '
        'Alert there once history refuses it, and only once', () async {
      final gate = Completer<void>();
      history
        ..writeFailure = refused
        ..gate = gate;
      type(bloc, '5 + 5 =');
      await bloc.stream.firstWhere((state) => state.valueText == '10');
      final left = bloc.close();

      final next = reopened();
      await typeUntil(next, '9', '9');
      expect(next.state.toastsRaised, 0);
      gate.complete();
      await alertShows(next);
      expect(next.state.unsavedTape, pressed('5 + 5 ='));
      await left;
      await typeUntil(next, '4', '94');
      expect(next.state.toastsRaised, 1);

      await next.close();
      final third = reopened();
      await typeUntil(third, '9', '9');
      expect(third.state.toastsRaised, 0);
    });

    test('a save refused while ✕ is closing the page waits for the next '
        'open: the page that goes says nothing', () async {
      final gate = Completer<void>();
      history
        ..writeFailure = refused
        ..gate = gate;
      type(bloc, '2 + 3 = 9');
      bloc.add(const CalculatorCloseRequested());
      await bloc.stream.firstWhere((state) => state.closesCalculator);
      gate.complete();
      await saveAnswered();
      await typeUntil(bloc, '4', '94');
      expect(bloc.state.toastsRaised, 0);
      await bloc.close();

      final next = reopened();
      await alertShows(next);
      expect(next.state.unsavedTape, pressed('2 + 3 ='));
    });

    test('a save refused while a page Back took away is still moving '
        'out waits for the next open: the page that goes says '
        'nothing', () async {
      final gate = Completer<void>();
      history
        ..writeFailure = refused
        ..gate = gate;
      type(bloc, '5 + 5 = 7');
      await bloc.stream.firstWhere((state) => state.valueText == '7');
      // leaving gives no state of its own, so the key after it shows that
      // the bloc knows the page has left
      bloc.add(const CalculatorPageLeft());
      await typeUntil(bloc, '4', '74');
      gate.complete();
      await saveAnswered();
      await typeUntil(bloc, '2', '742');
      expect(bloc.state.toastsRaised, 0);
      await bloc.close();

      final next = reopened();
      await alertShows(next);
      expect(next.state.unsavedTape, pressed('5 + 5 ='));
    });

    test('a save that answers after its user signed out tells '
        'nobody', () async {
      final gate = Completer<void>();
      history
        ..writeFailure = refused
        ..gate = gate;
      type(bloc, '5 + 5 =');
      await bloc.stream.firstWhere((state) => state.valueText == '10');
      final left = bloc.close();
      startTestSession();
      gate.complete();
      await left;

      final next = reopened();
      await typeUntil(next, '9', '9');
      expect(next.state.toastsRaised, 0);
    });

    group('a message that is over stays over (row 457: "X or the next '
        'key closes it")', () {
      Future<void> editingNoteShows(CalculatorBloc bloc) => bloc.stream
          .firstWhere((state) => state.toast is CalculatorEditingGroupToast);

      Future<void> closeTheMessage(CalculatorBloc bloc) async {
        expect(bloc.state.toast, isNotNull);
        bloc.add(const CalculatorToastClosed());
        await bloc.stream.firstWhere((state) => state.toastClosed);
      }

      test('"Not saved to history", closed before the next tape is '
          'saved, gives way to its card', () async {
        final first = Completer<void>();
        final second = Completer<void>();
        history.gate = first;
        await typeUntil(bloc, '5 + 5 = 9', '9');
        history.gate = second;
        await typeUntil(bloc, '+ 1 = 7', '7');
        history.writeFailure = refused;
        first.complete();
        await alertShows(bloc);
        expect(bloc.state.unsavedTape, pressed('5 + 5 ='));
        await closeTheMessage(bloc);
        history.writeFailure = null;
        second.complete();
        await cardShows(bloc);

        expect(bloc.state.unsavedTape, isNull);
        expect(bloc.state.bankedTape, pressed('9 + 1 ='));
        expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
      });

      test('a history Alert takes the place of the note "Editing this '
          'group", closed or not', () async {
        for (final closed in const [true, false]) {
          final opened = reopened();
          final gate = Completer<void>();
          history
            ..gate = gate
            ..writeFailure = refused;
          type(opened, '5 + 5 = 2 + ( 3 ( tap:1');
          await editingNoteShows(opened);
          if (closed) await closeTheMessage(opened);
          gate.complete();
          await alertShows(opened);

          expect(opened.state.toast, isA<CalculatorNotSavedToHistoryToast>());
          expect(opened.state.toastClosed, isFalse);
          history.writeFailure = null;
        }
      });

      test('"Still in history" takes the place of the note "Editing '
          'this group" the user closed', () async {
        final gate = Completer<void>();
        history.deleteGate = gate;
        type(bloc, '2 + ( 3 ( = 9');
        await cardShows(bloc);
        history.writeFailure = refused;
        bloc.add(const CalculatorUndoPressed());
        type(bloc, 'tap:1');
        await editingNoteShows(bloc);
        await closeTheMessage(bloc);
        gate.complete();
        await tapeStays(bloc);

        expect(bloc.state.toast, isA<CalculatorStillInHistoryToast>());
        expect(bloc.state.toastClosed, isFalse);
      });

      test('"Still in history", closed, does not come back with the next '
          'card', () async {
        type(bloc, '5 + 5 = 9');
        await cardShows(bloc);
        history.writeFailure = refused;
        bloc.add(const CalculatorUndoPressed());
        await tapeStays(bloc);
        history.writeFailure = null;
        await closeTheMessage(bloc);

        expect(bloc.state.tapeLeftInHistory, isNull);
        expect(bloc.state.toast, isNull);
      });

      test('"Not saved to history" stays when history refuses, meanwhile, '
          'to take out the tape Undo brought back', () async {
        final gate = Completer<void>();
        history.deleteGate = gate;
        final refusedTape = pressed('2 + 3 =');
        type(bloc, '5 + 5 = 9');
        await cardShows(bloc);
        bloc.add(const CalculatorUndoPressed());
        await tapeShows(bloc, pressed('5 + 5 ='));
        Modular.get<UnsavedTapeRepository>().keep(refusedTape);
        await alertShows(bloc);
        history.writeFailure = refused;
        gate.complete();
        await deleteAnswered();

        expect(
          bloc.state.toast,
          CalculatorState(unsavedTape: refusedTape).toast,
        );
        type(bloc, '⌫');
        await tapeShows(bloc, pressed('5 + 5 = ⌫'));
        expect(bloc.state.toastsRaised, 2);
      });

      test('a refusal that only a strip note words stays under a '
          'history Alert', () {
        const refusal = TapeRefused(TapeRefusal.pitchHasNoDms);
        const state = CalculatorState(refusal: refusal);
        expect(state.toast, isNull);
        expect(state.withoutMessage.refusal, refusal);
      });

      test('withoutMessage ends every message and leaves the tape', () {
        final tape = pressed('5 + 5 =');
        final said = CalculatorState(
          tape: tape,
          notice: TapeNotice.editingThisGroup,
          refusal: const TapeRefused(TapeRefusal.percentNeedsAnOperator),
          refusedUnit: Unit.foot,
          landedAnError: true,
          removedResults: const ['Area'],
          sizeNotAdded: true,
          unsavedTape: tape,
          tapeLeftInHistory: tape,
          bankedTape: tape,
          bankedSessionId: 'session-1',
          bankedCarriedForward: true,
        );
        expect(said.withoutMessage, CalculatorState(tape: tape));
      });
    });

    for (final (keys, why, afterFour) in const [
      ('C', 'cleared', '4'),
      ('9', 'saved again by the key after its result', '94'),
      ('+', 'saved again by the operator that went on from its result', '4'),
    ]) {
      test('Case B: the tape Undo brought back was $why before history '
          'refused, so nothing says it is back on screen', () async {
        final gate = Completer<void>();
        history.deleteGate = gate;
        type(bloc, '5 + 5 = 7');
        await cardShows(bloc);
        bloc.add(const CalculatorUndoPressed());
        type(bloc, keys);
        await cardShows(bloc);
        history.writeFailure = refused;
        gate.complete();
        await deleteAnswered();

        expect(bloc.state.tapeLeftInHistory, isNull);
        expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
        await typeUntil(bloc, '4', afterFour);
        expect(bloc.state.toastsRaised, 2);
      });
    }

    test('Case B: the tape Undo brought back lost its result to ⌫ and '
        'was cleared before history refused, so nothing says it is back '
        'on screen', () async {
      final gate = Completer<void>();
      history.deleteGate = gate;
      type(bloc, '5 + 5 = 7');
      await cardShows(bloc);
      bloc.add(const CalculatorUndoPressed());
      type(bloc, '⌫ C');
      await tapeShows(bloc, const Tape());
      history.writeFailure = refused;
      gate.complete();
      await deleteAnswered();
      await typeUntil(bloc, '4', '4');

      expect(bloc.state.toastsRaised, 1);
    });

    for (final keys in const ['⌫ C 7', '⌫ ⌫ ⌫ ⌫ 7']) {
      test('Case B: after Undo, $keys left the tape before history '
          'refused, so no Alert says over the 7 that it is back on '
          'screen', () async {
        final gate = Completer<void>();
        history.deleteGate = gate;
        type(bloc, '5 + 5 = 9');
        await cardShows(bloc);
        bloc.add(const CalculatorUndoPressed());
        type(bloc, keys);
        await tapeShows(bloc, pressed('7'));
        history.writeFailure = refused;
        gate.complete();
        await deleteAnswered();
        await typeUntil(bloc, '4', '74');

        expect(bloc.state.toastsRaised, 1);
      });
    }

    test('Case B: after Undo of 5 + 5 = the ⌫ ⌫ ⌫ that leave a lone 5 '
        'took the tape off the screen, so no Alert says over the 5 that '
        'Calc 10 is back (row 600)', () async {
      final gate = Completer<void>();
      history.deleteGate = gate;
      type(bloc, '5 + 5 = 9');
      await cardShows(bloc);
      bloc.add(const CalculatorUndoPressed());
      type(bloc, '⌫ ⌫ ⌫');
      await tapeShows(bloc, pressed('5'));
      expect(bloc.state.valueText, '5');
      expect(bloc.state.chipsList, hasLength(1));
      history.writeFailure = refused;
      gate.complete();
      await deleteAnswered();
      await typeUntil(bloc, '4', '54');

      expect(bloc.state.toastsRaised, 1);
    });

    for (final (typed, keys, stays) in const [
      ('1 8 ft 8', 'in', true),
      ('9', '5', true),
      ('9', '+', true),
      ('9', 'C 7', false),
      ('9', '⌫ 7', false),
      ('1 8 ft', '⌫ ⌫ ⌫ 7', false),
      ('[Length]', '= 3', true),
      ('[Length]', '⌫ 7', false),
      ('9', '+ ⌫', true),
      ('( 3', '+ ⌫', true),
      ('[Length] 1 8 ft', '[Width] ⌫', true),
      ('9', '+ ⌫ ⌫', false),
      ('9', '+ C', false),
    ]) {
      test('Case B: a lone $typed Undo brought back, then $keys before '
          'history refused: ${stays ? '"Still in history" is said' : 'it '
                    'left the screen, so nothing says it is back'} '
          '(rows 600 and 603)', () async {
        final saved = await history.bankSession(pressed(typed));
        final id = saved.fold((_) => '', (session) => session.id);
        bloc.add(CalculatorSessionBanked(pressed(typed), sessionId: id));
        final gate = Completer<void>();
        history.deleteGate = gate;
        bloc.add(const CalculatorUndoPressed());
        await tapeShows(bloc, pressed(typed));
        // one key at a time: a key can give back the tape of a key before
        for (final key in keys.split(' ')) {
          final next = pressed(key, tape: bloc.state.tape);
          type(bloc, key);
          await tapeShows(bloc, next);
        }
        history.writeFailure = refused;
        gate.complete();
        await deleteAnswered();

        expect(
          bloc.state.toast,
          stays ? isA<CalculatorStillInHistoryToast>() : isNull,
        );
        final next = pressed('4', tape: bloc.state.tape);
        type(bloc, '4');
        await tapeShows(bloc, next);
        expect(bloc.state.toastsRaised, stays ? 2 : 1);
      });
    }

    test('Case B: 5 + 5 = that Undo brought back after a lone 9 it had '
        'brought back before, then ⌫ ⌫ ⌫, has left the screen (row '
        '600)', () async {
      final saved = await history.bankSession(pressed('9'));
      final id = saved.fold((_) => '', (session) => session.id);
      bloc
        ..add(CalculatorSessionBanked(pressed('9'), sessionId: id))
        ..add(const CalculatorUndoPressed());
      await tapeShows(bloc, pressed('9'));
      await deleteAnswered();
      type(bloc, 'C 5 + 5 = 9');
      await cardShows(bloc);
      final gate = Completer<void>();
      history.deleteGate = gate;
      bloc.add(const CalculatorUndoPressed());
      type(bloc, '⌫ ⌫ ⌫');
      await tapeShows(bloc, pressed('5'));
      expect(bloc.state.valueText, '5');
      history.writeFailure = refused;
      gate.complete();
      await deleteAnswered();
      await typeUntil(bloc, '4', '54');

      expect(bloc.state.toastsRaised, 2);
    });

    for (final (firstAnswersFirst, refusesSecond) in const [
      (true, false),
      (true, true),
      (false, false),
      (false, true),
    ]) {
      test('Case B: 5 + 5 = that Undo of 6 + 6 = took off the screen is '
          'not said to be back when history refuses its delete, '
          '${firstAnswersFirst ? 'before' : 'after'} history '
          '${refusesSecond ? 'refuses the delete of 6 + 6 = too, '
                    'which is on screen and is said to be back' : 'takes '
                    '6 + 6 = out'} (row 600)', () async {
        final saves = [Completer<void>(), Completer<void>()];
        final deletes = [Completer<void>(), Completer<void>()];
        history.gate = saves.first;
        await typeUntil(bloc, '5 + 5 = 6', '6');
        history.gate = saves.last;
        await typeUntil(bloc, '+ 6 = 7', '7');
        for (final (save, delete, broughtBack) in [
          (saves.first, deletes.first, pressed('5 + 5 =')),
          (saves.last, deletes.last, pressed('6 + 6 =')),
        ]) {
          history.deleteGate = delete;
          save.complete();
          await cardShows(bloc);
          bloc.add(const CalculatorUndoPressed());
          await tapeShows(bloc, broughtBack);
        }
        expect(bloc.state.tape, pressed('6 + 6 ='));
        expect(history.sessions, hasLength(2));

        Future<void> answer(int index) async {
          history.writeFailure = index == 0 || refusesSecond ? refused : null;
          deletes[index].complete();
          await history.deleteAnswers[index];
        }

        await answer(firstAnswersFirst ? 0 : 1);
        await answer(firstAnswersFirst ? 1 : 0);

        expect(bloc.state.tape, pressed('6 + 6 ='));
        expect(
          bloc.state.toast,
          refusesSecond
              ? CalculatorState(tapeLeftInHistory: pressed('6 + 6 =')).toast
              : isNull,
        );
        type(bloc, '⌫');
        await tapeShows(bloc, pressed('6 + 6 = ⌫'));
        expect(bloc.state.toastsRaised, refusesSecond ? 3 : 2);
      });
    }

    test('the refused tape speaks before the card, and each Alert tells '
        'two states apart', () {
      final banked = pressed('5 + 5 =');
      expect(
        CalculatorState(unsavedTape: banked, bankedTape: banked).toast,
        isA<CalculatorNotSavedToHistoryToast>(),
      );
      expect(
        CalculatorState(unsavedTape: banked),
        isNot(const CalculatorState()),
      );
      expect(
        CalculatorState(tapeLeftInHistory: banked),
        isNot(const CalculatorState()),
      );
    });

    final labels = CalculatorLabelFormatter(AppLocalizationsEn());

    for (final (keys, name) in const [
      ('5 + 5 =', 'Calc 10'),
      ('1 2 ft × 5 ft =', 'Calc 60ft²'),
      ('1 2 × 5 +', '12 × 5 +'),
      ('5 0 + ( 5 + 5 ) %', '50 + (5 + 5)%'),
      ('1 8 ft 8', '18ft 8'),
      ('2 ft + 1 8 ft 8', '2ft + 18ft 8'),
      ('2 2 ft + [Length]', '22ft + Length'),
      ('[Length] 1 2 ft [Width] 5 ft', 'Length 12ft Width 5ft'),
      ('2 + ( 3', '2 + (3'),
      ('2 + (', '2 + ('),
      ('2 + ( 3 × 4 ) ×', '2 + (3 × 4) ×'),
      ('2 + ( 3 +', '2 + (3 +'),
    ]) {
      test('$keys is called "$name" in both Alerts', () {
        final tape = pressed(keys.replaceAll(')', '('));
        final notSaved = CalculatorState(unsavedTape: tape).toast;
        final stillIn = CalculatorState(tapeLeftInHistory: tape).toast;
        expect(
          [
            for (final toast in [?notSaved, ?stillIn]) labels.toastBody(toast),
          ],
          [
            '$name is not in history. Write it down if you need it.',
            '$name is back on screen. It is also still in history.',
          ],
        );
      });
    }

    test('an accepted Area is called by its own name, and an error by '
        'the keys that failed, as on the card', () {
      String? titleOf(Tape tape) => switch (CalculatorState(
        unsavedTape: tape,
      ).toast) {
        CalculatorNotSavedToHistoryToast(:final name) => labels.tapeName(name),
        _ => null,
      };
      final area =
          (pressed('[Length] 1 2 ft [Width] 1 0 ft').landAnswer(
                    'Area',
                    const Area(
                      120.0 *
                          Area.squareInchesPerSquareFoot *
                          Area.squareTicksPerSquareInch,
                    ),
                  )
                  as TapeChanged)
              .tape;
      expect(titleOf(area), 'Area 120ft²');
      expect(
        titleOf(pressed('7 8 lbs ÷ 1 2 ft =')),
        '78lbs ÷ 12ft = Dimension Error',
      );
    });
  });
}
