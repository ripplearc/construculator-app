import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/domain/entities/history_entry.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculation/domain/entities/calculation_session.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../utils/calculator_test_harness.dart';
import '../../utils/unreadable_history.dart';

class _SlowHistory extends FakeCalculationSessionRepository {
  Completer<void>? gate;

  @override
  Future<Either<Failure, CalculationSession>> bankSession(
    Tape tape, {
    String? title,
  }) async {
    await gate?.future;
    return super.bankSession(tape, title: title);
  }
}

void main() {
  late _SlowHistory history;
  late CalculatorBloc bloc;

  setUp(() {
    // ignore: no_direct_instantiation
    history = _SlowHistory();
    bloc = calculatorBlocForTests(history: history);
  });

  tearDown(() async {
    // leaving banks the open tape, so history outlives the bloc
    await bloc.close();
    history.dispose();
  });

  Tape pressed(String keys) => keys
      .split(' ')
      .fold(
        const Tape(),
        (tape, key) => switch (switch (key) {
          '+' => tape.pressOperator(Operator.add),
          '=' => tape.pressEquals(),
          _ => tape.typeDigit(key),
        }) {
          TapeChanged(:final tape) => tape,
          _ => tape,
        },
      );

  CalculatorState tapeState(Tape tape) => CalculatorState(tape: tape);

  void type(CalculatorBloc bloc, String keys) {
    for (final key in keys.split(' ')) {
      bloc.add(switch (key) {
        '×' => const CalculatorOperatorPressed(Operator.multiply),
        '+' => const CalculatorOperatorPressed(Operator.add),
        '=' => const CalculatorEqualsPressed(),
        'C' => const CalculatorControlActioned(ControlAction.clearAll),
        _ => CalculatorDigitPressed(key),
      });
    }
  }

  Future<CalculatorState> reached(
    bool Function(CalculatorState state) test,
  ) async => test(bloc.state) ? bloc.state : await bloc.stream.firstWhere(test);

  group('the bloc owns the stage of the display (CA-1594)', () {
    for (final stage in DisplayAreaStage.values) {
      test('the History button opens the full list from the ${stage.name} '
          'stage, with nothing in history yet, and leaves the tape and the '
          'fold as they are (row 608)', () async {
        type(bloc, '2 + 3');
        bloc
          ..add(const CalculatorKeypadFoldChanged(true))
          ..add(CalculatorHistoryStageChanged(stage));
        await reached(
          (state) => state.isKeypadFolded && state.historyStage == stage,
        );

        bloc.add(
          const CalculatorHistoryStageChanged(DisplayAreaStage.fullScreen),
        );
        final open = await reached(
          (state) => state.historyStage == DisplayAreaStage.fullScreen,
        );

        expect(open.tape, pressed('2 + 3'));
        expect(open.isKeypadFolded, isTrue);
        expect(open.history, isEmpty);
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'View on the "Saved to history" card opens the full list from the '
        '${stage.name} stage, with the banked tape in it, and closes the '
        'card (Section 1.7)',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '2 + 3 = 9');
          await bloc.stream.firstWhere(
            (state) => state.bankedTape != null && state.history.isNotEmpty,
          );
          bloc
            ..add(CalculatorHistoryStageChanged(stage))
            ..add(const CalculatorHistoryViewPressed());
          await bloc.stream.firstWhere((state) => state.toast == null);
        },
        verify: (bloc) {
          expect(bloc.state.historyStage, DisplayAreaStage.fullScreen);
          expect(bloc.state.toast, isNull);
          expect(bloc.state.history.single.tape, pressed('2 + 3 ='));
          expect(bloc.state.tape, pressed('9'));
        },
      );
    }

    for (final sessionId in ['session-1', null]) {
      blocTest<CalculatorBloc, CalculatorState>(
        'a tape history refuses just before View on a card '
        '${sessionId == null ? 'with no Undo' : 'with Undo'} is still named '
        'in its Alert over the open list: nobody has read it yet (row 600)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(
            CalculatorSessionBanked(pressed('2 + 3 ='), sessionId: sessionId),
          )
          ..add(CalculatorSessionNotBanked(pressed('7 + 8 =')))
          ..add(const CalculatorHistoryViewPressed()),
        verify: (bloc) {
          expect(bloc.state.historyStage, DisplayAreaStage.fullScreen);
          expect(bloc.state.unsavedTape, pressed('7 + 8 ='));
          expect(bloc.state.toast, isA<CalculatorNotSavedToHistoryToast>());
          expect(bloc.state.toastClosed, isFalse);
        },
      );
    }

    test('Undo on a later card keeps the Alert that names a tape history '
        'refused before it (row 600)', () async {
      type(bloc, '9');
      bloc
        ..add(CalculatorSessionNotBanked(pressed('7 + 8 =')))
        ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
        ..add(const CalculatorUndoPressed());

      final undone = await reached((state) => state.tape == pressed('2 + 3 ='));

      expect(undone.bankedTape, isNull);
      expect(undone.unsavedTape, pressed('7 + 8 ='));
      expect(undone.toast, isA<CalculatorNotSavedToHistoryToast>());
    });

    test('a newer session in the list leaves a card that is on screen where '
        'it is', () async {
      type(bloc, '2 + 3 = 9');
      await reached(
        (state) => state.bankedTape != null && state.history.isNotEmpty,
      );
      await history.bankSession(pressed('1 + 1 ='));

      final arrived = await reached((state) => state.history.length == 2);

      expect(arrived.toast, isA<CalculatorSavedToHistoryToast>());
      expect(arrived.bankedTape, pressed('2 + 3 ='));
    });

    blocTest<CalculatorBloc, CalculatorState>(
      'the display pulled down and pushed back, and the keypad folded and '
      'unfolded, are states; the panel shows only with the keypad folded '
      'under a collapsed display',
      build: () => bloc,
      act: (bloc) => bloc
        ..add(const CalculatorKeypadFoldChanged(true))
        ..add(
          const CalculatorHistoryStageChanged(DisplayAreaStage.expandedCurrent),
        )
        ..add(const CalculatorHistoryStageChanged(DisplayAreaStage.collapsed))
        ..add(const CalculatorKeypadFoldChanged(false)),
      expect: () => [
        const CalculatorState(isKeypadFolded: true),
        const CalculatorState(
          isKeypadFolded: true,
          historyStage: DisplayAreaStage.expandedCurrent,
        ),
        const CalculatorState(isKeypadFolded: true),
        const CalculatorState(),
      ],
      verify: (bloc) => expect(bloc.state.showsDetailPanel, isFalse),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'C keeps the fold, as it keeps the group order, and puts the '
      'display back to its closed stage (row 607)',
      build: () => bloc,
      seed: () => tapeState(pressed('2 + 3 =')).copyWith(
        isKeypadFolded: true,
        historyStage: DisplayAreaStage.expandedCurrent,
      ),
      act: (bloc) =>
          bloc.add(const CalculatorControlActioned(ControlAction.clearAll)),
      verify: (bloc) {
        expect(bloc.state.tape.chips, isEmpty);
        expect(bloc.state.isKeypadFolded, isTrue);
        expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
      },
    );

    for (final stage in const [
      DisplayAreaStage.expandedCurrent,
      DisplayAreaStage.expandedPrevious,
      DisplayAreaStage.fullScreen,
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        'Undo on the "Saved to history" card at the ${stage.name} stage '
        'puts the display back to its closed stage, then brings the tape '
        'back and takes it out of history (row 607)',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '2 + 3 = 9');
          await bloc.stream.firstWhere(
            (state) => state.bankedTape != null && state.history.isNotEmpty,
          );
          bloc
            ..add(CalculatorHistoryStageChanged(stage))
            ..add(const CalculatorUndoPressed());
          await reached((state) => state.history.isEmpty);
        },
        verify: (bloc) {
          expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
          expect(bloc.state.tape, pressed('2 + 3 ='));
          expect(bloc.state.bankedTape, isNull);
        },
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'View closes the card and opens the history full screen; a new bank '
      'replaces the card',
      build: () => bloc,
      act: (bloc) => bloc
        ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
        ..add(CalculatorSessionBanked(pressed('4 + 5 ='), carriedForward: true))
        ..add(const CalculatorHistoryViewPressed()),
      expect: () => [
        CalculatorState(bankedTape: pressed('2 + 3 ='), toastsRaised: 1),
        CalculatorState(
          bankedTape: pressed('4 + 5 ='),
          bankedCarriedForward: true,
          toastsRaised: 2,
        ),
        const CalculatorState(
          historyStage: DisplayAreaStage.fullScreen,
          toastsRaised: 2,
        ),
      ],
      verify: (bloc) {
        expect(bloc.state.toast, isNull);
        expect(bloc.state.bankedCarriedForward, isFalse);
      },
    );

    test('two cards that name different sessions are different states', () {
      expect(
        const CalculatorState(bankedSessionId: 'session-1'),
        isNot(const CalculatorState(bankedSessionId: 'session-2')),
      );
      expect(
        const CalculatorState(bankedSessionId: 'session-1'),
        const CalculatorState(bankedSessionId: 'session-1'),
      );
    });
  });

  group('the "Saved to history" card View closed shows again once the history '
      'is closed with nothing changed (CA-1629)', () {
    Future<void> viewed(String keys) async {
      type(bloc, keys);
      await reached(
        (state) => state.bankedTape != null && state.history.isNotEmpty,
      );
      // the card calls its close straight after its action
      bloc
        ..add(const CalculatorHistoryViewPressed())
        ..add(CalculatorToastClosed(raised: bloc.state.toastsRaised));
      final open = await reached((state) => state.toastClosed);
      expect(open.toast, isNull);
      expect(open.historyStage, DisplayAreaStage.fullScreen);
    }

    Future<CalculatorState> movedTo(DisplayAreaStage stage) {
      bloc.add(CalculatorHistoryStageChanged(stage));
      return reached((state) => state.historyStage == stage);
    }

    Future<CalculatorState> closed() => movedTo(DisplayAreaStage.collapsed);

    test('its Undo then brings the tape back and takes the session out of '
        'history', () async {
      await viewed('2 + 3 = 9');
      final raised = bloc.state.toastsRaised;

      final back = await closed();
      expect(back.toast, isA<CalculatorSavedToHistoryToast>());
      expect(back.toastClosed, isFalse);
      expect(back.toastsRaised, raised + 1);
      expect(back.tape, pressed('9'));

      bloc.add(const CalculatorUndoPressed());
      final undone = await reached((state) => state.bankedTape == null);
      expect(undone.tape, pressed('2 + 3 ='));
      await reached((state) => state.history.isEmpty);
      expect(history.sessions, isEmpty);
    });

    test('a card that says "carried forward" says so again', () async {
      await viewed('2 + 3 = × 4');

      final back = await closed();

      expect(back.bankedCarriedForward, isTrue);
      expect(back.toast, isA<CalculatorSavedToHistoryToast>());
    });

    test('it waits at every stage above the closed one, where Undo does '
        'nothing', () async {
      await viewed('2 + 3 = 9');
      for (final stage in [
        DisplayAreaStage.expandedPrevious,
        DisplayAreaStage.expandedCurrent,
      ]) {
        expect((await movedTo(stage)).toast, isNull, reason: stage.name);
      }
      bloc.add(const CalculatorUndoPressed());
      type(bloc, '4');
      final typed = await reached((state) => state.valueText == '94');

      expect(typed.tape, pressed('9 4'));
      expect(history.sessions, hasLength(1));
    });

    test('a second View leaves it waiting, and it comes back once', () async {
      await viewed('2 + 3 = 9');
      bloc.add(const CalculatorHistoryViewPressed());
      expect((await closed()).toast, isA<CalculatorSavedToHistoryToast>());

      bloc.add(const CalculatorToastClosed());
      await reached((state) => state.toastClosed);
      await movedTo(DisplayAreaStage.expandedCurrent);
      expect((await closed()).toastClosed, isTrue);
    });

    test('a key ends it', () async {
      await viewed('2 + 3 = 9');
      type(bloc, '4');
      await reached((state) => state.valueText == '94');

      expect((await closed()).toast, isNull);
    });

    test('C ends it', () async {
      await viewed('2 + 3 = 9');
      type(bloc, 'C');
      await reached((state) => state.tape.isEmpty);

      expect((await closed()).toast, isNull);
    });

    test('its session deleted from the list ends it', () async {
      await viewed('2 + 3 = × 4');
      await history.deleteSession('session-1');
      await reached((state) => state.history.isEmpty);

      final after = await closed();
      expect(after.toast, isNull);
      expect(after.bankedSessionId, isNull);
      expect(after.bankedCarriedForward, isFalse);
    });

    test('an older session deleted from the list ends it', () async {
      await history.bankSession(pressed('1 + 1 ='));
      type(bloc, '2 + 3 = 9');
      await reached(
        (state) => state.bankedTape != null && state.history.length == 2,
      );
      bloc.add(const CalculatorHistoryViewPressed());
      await reached((state) => state.toast == null);
      await history.deleteSession('session-1');
      await reached((state) => state.history.length == 1);

      expect((await closed()).toast, isNull);
    });

    test('a newer session in the list ends it', () async {
      await viewed('2 + 3 = 9');
      await history.bankSession(pressed('1 + 1 ='));
      await reached((state) => state.history.length == 2);

      expect((await closed()).toast, isNull);
    });

    test('the user signing out ends it', () async {
      await viewed('2 + 3 = 9');
      history.signedIn = false;
      await reached((state) => state.history.isEmpty);

      expect((await closed()).toast, isNull);
    });

    test('a units change, which renders the list again, keeps it', () async {
      await viewed('2 + 3 = C');
      bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
      await reached(
        (state) =>
            state.history.single.tape.preferences.system ==
            MeasurementSystem.metric,
      );

      expect((await closed()).toast, isA<CalculatorSavedToHistoryToast>());
    });

    test('a list that reaches the calculator after View is no '
        'change', () async {
      final finished = pressed('2 + 3 =');
      await history.bankSession(finished);
      final waiting = tapeState(pressed('9')).copyWith(
        bankedTape: () => finished,
        bankedSessionId: () => 'session-1',
        viewedSessionId: () => 'session-1',
        historyStage: DisplayAreaStage.fullScreen,
      );

      final back = waiting
          .withHistory([
            HistoryEntry(
              session: history.sessions.single,
              tape: finished,
              isToday: true,
            ),
          ])
          .copyWith(historyStage: DisplayAreaStage.collapsed)
          .withTheCardBack;

      expect(back.toast, isA<CalculatorSavedToHistoryToast>());
      expect(
        waiting
            .copyWith(bankedSessionId: () => 'session-2')
            .copyWith(viewedSessionId: () => 'session-2')
            .withHistory([
              HistoryEntry(
                session: history.sessions.single,
                tape: finished,
                isToday: true,
              ),
            ])
            .withTheCardBack
            .toast,
        isNull,
        reason: 'the first list to arrive has another session on top',
      );
    });

    test('an Alert on screen when the history closes ends it, and one '
        'closed before that does not', () async {
      await viewed('2 + 3 = 9');
      bloc.add(CalculatorSessionNotBanked(pressed('5 +')));
      await reached((state) => state.toast != null);
      final over = await closed();
      expect(over.toast, isA<CalculatorNotSavedToHistoryToast>());
      expect(over.bankedTape, isNull);

      type(bloc, 'C 2 + 3 = 9');
      await reached((state) => state.bankedTape != null);
      bloc.add(const CalculatorHistoryViewPressed());
      await reached((state) => state.toast == null);
      bloc.add(CalculatorSessionNotBanked(pressed('5 +')));
      await reached((state) => state.toast != null);
      bloc.add(const CalculatorToastClosed());
      await reached((state) => state.toast == null);
      expect((await closed()).toast, isA<CalculatorSavedToHistoryToast>());
    });

    for (final (name, event) in [
      ('View', const CalculatorHistoryViewPressed()),
      ('Undo', const CalculatorUndoPressed()),
    ]) {
      test('an Alert the user closed before a slow history answered is not '
          'drawn again when $name takes the card away (row 457)', () async {
        final gate = history.gate = Completer<void>();
        type(bloc, '5 + 3 = 7');
        bloc.add(const CalculatorPercentPressed());
        await reached(
          (state) => state.toast is CalculatorPercentNeedsAnOperatorToast,
        );
        bloc.add(const CalculatorToastClosed());
        await reached((state) => state.toastClosed);
        gate.complete();
        await reached((state) => state.toast is CalculatorSavedToHistoryToast);

        bloc.add(event);
        final gone = await reached(
          (state) => state.toast is! CalculatorSavedToHistoryToast,
        );

        expect(gone.toast, isNull);
      });
    }
  });

  test('the C key clears the tape and keeps the cards of the list', () async {
    await history.bankSession(pressed('2 + 3 ='));
    await reached((state) => state.history.isNotEmpty);
    type(bloc, '7');
    await reached((state) => state.valueText == '7');
    type(bloc, 'C');

    final cleared = await reached((state) => state.tape == const Tape());

    expect(cleared.history, hasLength(1));
  });

  group('a history that cannot be read (Section 1.6; CA-1629)', () {
    late UnreadableHistory unreadable;
    late CalculatorBloc failing;

    setUp(() {
      // ignore: no_direct_instantiation
      unreadable = UnreadableHistory();
      failing = calculatorBlocForTests(history: unreadable);
    });

    tearDown(() async {
      await failing.close();
      unreadable.dispose();
    });

    Future<CalculatorState> failed() async => failing.state.historyLoadFailed
        ? failing.state
        : await failing.stream.firstWhere((state) => state.historyLoadFailed);

    test('a new calculator has not failed to load it', () {
      expect(CalculatorState.initial().historyLoadFailed, isFalse);
    });

    test(
      'the state keeps the failure, and nothing else of it changes',
      () async {
        expect(await failed(), const CalculatorState(historyLoadFailed: true));
      },
    );

    test('the C key clears the tape and keeps the failure', () async {
      await failed();
      type(failing, '2 + 3');
      await failing.stream.firstWhere((state) => state.valueText == '3');
      type(failing, 'C');
      final cleared = await failing.stream.firstWhere(
        (state) => state.tape == const Tape(),
      );

      expect(cleared.historyLoadFailed, isTrue);
    });

    for (final sessions in [0, 1]) {
      test('the failure is over once a list of $sessions sessions '
          'arrives', () async {
        if (sessions == 1) await unreadable.bankSession(pressed('2 + 3 ='));
        await failed();

        unreadable.recover();
        final read = await failing.stream.firstWhere(
          (state) => !state.historyLoadFailed,
        );

        expect(read.history, hasLength(sessions));
      });
    }

    test('two states that differ only in the failure are not equal, so the '
        'list is drawn again', () {
      expect(
        const CalculatorState(historyLoadFailed: true),
        isNot(const CalculatorState()),
      );
    });
  });
}
