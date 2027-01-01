import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/domain/entities/history_entry.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('U2 (CA-1098): the history stage reads the store back (Section '
        '1.6, rule 4.13)', () {
      CalculatorBloc watching() {
        history.watchesChanges = true;
        return Modular.get<CalculatorBloc>();
      }

      Future<CalculatorState> historyOf(
        CalculatorBloc bloc,
        bool Function(List<HistoryEntry> history) test,
      ) => bloc.stream.firstWhere((state) => test(state.history));

      void type(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            '×' => const CalculatorOperatorPressed(Operator.multiply),
            '+' => const CalculatorOperatorPressed(Operator.add),
            '=' => const CalculatorEqualsPressed(),
            'C' => const CalculatorControlActioned(ControlAction.clearAll),
            _ when key.startsWith('[') => CalculatorKeySelected(
              key.substring(1, key.length - 1),
            ),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'the sessions history holds arrive newest first with their tapes '
        'restored, dated Today when banked on the day they are read '
        '(walkthrough 13.3)',
        setUp: () async {
          await history.bankSession(pressed('1 + 1 ='));
          await history.bankSession(pressed('1 2 ft × 5 ft ='));
        },
        build: watching,
        skip: 1,
        expect: () => [
          CalculatorState(
            history: [
              HistoryEntry(
                session: history.sessions[0],
                tape: pressed('1 2 ft × 5 ft ='),
                isToday: true,
              ),
              HistoryEntry(
                session: history.sessions[1],
                tape: pressed('1 + 1 ='),
                isToday: true,
              ),
            ],
          ),
        ],
        verify: (bloc) {
          final entries = bloc.state.history;
          expect(
            [for (final entry in entries) entry.session.id],
            ['session-2', 'session-1'],
          );
          expect(entries.first.session.resultText, '60ft²');
          expect(entries.first.isToday, isTrue);
          expect(entries.first.session.lastCalculationAt, history.now);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a tape banked on another day is dated by day, not Today',
        build: () {
          clock.set(DateTime.utc(2026, 1, 2, 9));
          return watching();
        },
        act: (bloc) async {
          await history.bankSession(pressed('2 + 3 ='));
          await historyOf(bloc, (history) => history.isNotEmpty);
        },
        verify: (bloc) {
          expect(bloc.state.history.single.isToday, isFalse);
          expect(
            bloc.state.history.single.session.lastCalculationAt,
            history.now,
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a tape a key banks joins the history behind its card, and Undo takes '
        'it out of the history again (walkthrough 13.2)',
        build: watching,
        act: (bloc) async {
          final arrived = historyOf(bloc, (history) => history.isNotEmpty);
          final carded = bloc.stream.firstWhere(
            (state) => state.bankedTape != null,
          );
          type(bloc, '2 + 3 = 9');
          await arrived;
          await carded;
          expect(bloc.state.history.single.tape, pressed('2 + 3 ='));
          expect(bloc.state.history.single.session.resultText, '5');
          bloc.add(const CalculatorUndoPressed());
          // Read before blocTest closes the bloc: leaving the calculator banks
          // the open tape, so the tape Undo brought back joins history again.
          await historyOf(bloc, (history) => history.isEmpty);
        },
        verify: (bloc) => expect(bloc.state.tape, pressed('2 + 3 =')),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'C keeps the cards: the history stage shows the past sessions above '
        'the empty tape',
        setUp: () async {
          await history.bankSession(pressed('2 + 3 ='));
        },
        build: watching,
        act: (bloc) async {
          await historyOf(bloc, (history) => history.isNotEmpty);
          type(bloc, '7 C');
        },
        verify: (bloc) {
          expect(bloc.state.tape, const Tape());
          expect(bloc.state.history, hasLength(1));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the history is read again under the preferences in force: Metric '
        'chosen on the empty tape restores every stored tape under Metric '
        '(rule 4.14)',
        setUp: () async {
          await history.bankSession(pressed('1 2 ft × 1 ft ='));
        },
        build: watching,
        act: (bloc) async {
          await historyOf(bloc, (history) => history.isNotEmpty);
          expect(
            bloc.state.history.single.tape.preferences.system,
            MeasurementSystem.imperial,
          );
          bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
          await historyOf(
            bloc,
            (history) =>
                history.isNotEmpty &&
                history.single.tape.preferences.system ==
                    MeasurementSystem.metric,
          );
        },
        verify: (bloc) => expect(
          bloc.state.history.single.tape.preferences,
          bloc.state.tape.preferences,
        ),
      );

      test('the history is watched as soon as the calculator opens, before any '
          'store has answered', () {
        final opened = watching();
        addTearDown(opened.close);

        expect(history.liveWatches, 1);
      });

      test('a change of the preferences leaves one watch open, the one '
          'under the preferences in force, and closing the bloc closes it '
          '(rule 4.14)', () async {
        await history.bankSession(pressed('1 2 ft × 1 ft ='));
        final watched = watching();
        await historyOf(watched, (history) => history.isNotEmpty);
        expect(history.liveWatches, 1);

        watched.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
        await historyOf(
          watched,
          (history) =>
              history.isNotEmpty &&
              history.single.tape.preferences.system ==
                  MeasurementSystem.metric,
        );
        expect(history.liveWatches, 1);

        await watched.close();
        expect(history.liveWatches, 0);
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'an error on the watch is not thrown, and the stage keeps the cards '
        'it showed',
        setUp: () async {
          await history.bankSession(pressed('2 + 3 ='));
          history.watchError = StateError('the store went away');
        },
        build: watching,
        act: (bloc) async {
          await historyOf(bloc, (history) => history.isNotEmpty);
          type(bloc, '4');
          await bloc.stream.firstWhere((state) => state.valueText == '4');
        },
        verify: (bloc) => expect(bloc.state.history, hasLength(1)),
      );

      test('two states that differ only in their history are not equal, so '
          'the stage redraws when a session comes or goes', () async {
        await history.bankSession(pressed('2 + 3 ='));
        final entry = HistoryEntry(
          session: history.sessions.single,
          tape: pressed('2 + 3 ='),
          isToday: true,
        );
        expect(
          CalculatorState(history: [entry]),
          isNot(equals(const CalculatorState())),
        );
      });

      for (final stage in const [
        DisplayAreaStage.expandedCurrent,
        DisplayAreaStage.expandedPrevious,
        DisplayAreaStage.fullScreen,
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'C at the ${stage.name} stage puts the display back to its closed '
          'stage, then banks the finished tape and clears it as it always '
          'does (row 607)',
          build: watching,
          act: (bloc) async {
            bloc.add(CalculatorHistoryStageChanged(stage));
            type(bloc, '2 + 3 = C');
            await bloc.stream.firstWhere((state) => state.bankedTape != null);
          },
          verify: (bloc) {
            expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
            expect(bloc.state.historyStageResets, 1);
            expect(bloc.state.tape, const Tape());
            expect(bloc.state.bankedTape, pressed('2 + 3 ='));
            expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
          },
        );
      }

      for (final stage in const [
        DisplayAreaStage.expandedCurrent,
        DisplayAreaStage.expandedPrevious,
        DisplayAreaStage.fullScreen,
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'Undo on the "Saved to history" card at the ${stage.name} stage '
          'puts the display back to its closed stage, then brings the tape '
          'back and takes it out of history (row 607)',
          build: watching,
          act: (bloc) async {
            type(bloc, '2 + 3 = 9');
            await bloc.stream.firstWhere(
              (state) => state.bankedTape != null && state.history.isNotEmpty,
            );
            bloc
              ..add(CalculatorHistoryStageChanged(stage))
              ..add(const CalculatorUndoPressed());
            await historyOf(bloc, (history) => history.isEmpty);
          },
          verify: (bloc) {
            expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
            expect(bloc.state.historyStageResets, 1);
            expect(bloc.state.tape, pressed('2 + 3 ='));
            expect(bloc.state.bankedTape, isNull);
          },
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'a reset at the fullScreen stage puts the display back to its closed '
        'stage with the empty tape, as C does (row 607)',
        build: watching,
        act: (bloc) async {
          bloc.add(
            const CalculatorHistoryStageChanged(DisplayAreaStage.fullScreen),
          );
          type(bloc, '2');
          await bloc.stream.firstWhere((state) => !state.tape.isEmpty);
          bloc.add(const CalculatorResetRequested());
          await bloc.stream.firstWhere((state) => state.tape.isEmpty);
        },
        verify: (bloc) {
          expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
          expect(bloc.state.historyStageResets, 1);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'every close counts: C at a stage, a pull down again and C again '
        'leave two resets, so the display is drawn anew each time (row 607)',
        build: watching,
        act: (bloc) async {
          bloc.add(
            const CalculatorHistoryStageChanged(
              DisplayAreaStage.expandedCurrent,
            ),
          );
          type(bloc, '2 C');
          await bloc.stream.firstWhere(
            (state) => state.historyStageResets == 1,
          );
          bloc.add(
            const CalculatorHistoryStageChanged(
              DisplayAreaStage.expandedPrevious,
            ),
          );
          type(bloc, '3 C');
          await bloc.stream.firstWhere(
            (state) => state.historyStageResets == 2,
          );
        },
        verify: (bloc) =>
            expect(bloc.state.historyStage, DisplayAreaStage.collapsed),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'C on the closed display leaves the stage and its count as they '
        'were: there is nothing pulled down to close (row 607)',
        build: watching,
        act: (bloc) async {
          type(bloc, '2');
          await bloc.stream.firstWhere((state) => !state.tape.isEmpty);
          type(bloc, 'C');
          await bloc.stream.firstWhere((state) => state.tape.isEmpty);
        },
        verify: (bloc) {
          expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
          expect(bloc.state.historyStageResets, 0);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a session banked while the earlier session peeks leaves the stage '
        'where it was: C, Undo and reset close it (row 607)',
        setUp: () async {
          await history.bankSession(pressed('1 + 1 ='));
        },
        build: watching,
        act: (bloc) async {
          await historyOf(bloc, (history) => history.isNotEmpty);
          bloc.add(
            const CalculatorHistoryStageChanged(
              DisplayAreaStage.expandedPrevious,
            ),
          );
          type(bloc, '2 + 3 = 9');
          await historyOf(bloc, (history) => history.length == 2);
        },
        verify: (bloc) {
          expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
          expect(bloc.state.historyStageResets, 0);
          expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a tap on the System of units switch leaves the "Saved to history" '
        'card up: only a keypad key closes it (row 609)',
        build: watching,
        act: (bloc) async {
          type(bloc, '1 2 ft × 5 ft = 9');
          await bloc.stream.firstWhere((state) => state.bankedTape != null);
          bloc
            ..add(const CalculatorUnitSystemChanged(UnitSystem.metric))
            ..add(const CalculatorGroupSelected(1));
          await bloc.stream.firstWhere((state) => state.currentGroupIndex == 1);
          expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
          type(bloc, '8');
          await bloc.stream.firstWhere((state) => state.valueText == '98');
        },
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a strip chip lands on the new tape and leaves the "Saved to '
        'history" card up, and the keypad key after it closes the card '
        '(rows 56 and 609)',
        build: watching,
        act: (bloc) async {
          type(bloc, '1 2 ft × 5 ft = 9 ft');
          await bloc.stream.firstWhere((state) => state.bankedTape != null);
          final raised = bloc.state.toastsRaised;
          bloc.add(CalculatorSuggestionAccepted(bloc.state.conversions.first));
          await bloc.stream.firstWhere((state) => state.valueText == '108in');
          expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
          expect(bloc.state.bankedTape, pressed('1 2 ft × 5 ft ='));
          expect(bloc.state.toastsRaised, raised);
          type(bloc, '+');
          await bloc.stream.firstWhere((state) => state.bankedTape == null);
        },
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(bloc.state.bankedSessionId, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a strip chip after the user closed the "Saved to history" card '
        'leaves it closed: the strip raises no card (row 609)',
        build: watching,
        act: (bloc) async {
          type(bloc, '1 2 ft × 5 ft = 9 ft');
          await bloc.stream.firstWhere((state) => state.bankedTape != null);
          bloc
            ..add(const CalculatorToastClosed())
            ..add(CalculatorSuggestionAccepted(bloc.state.conversions.first));
          await bloc.stream.firstWhere((state) => state.valueText == '108in');
        },
        verify: (bloc) {
          expect(bloc.state.toastClosed, isTrue);
          expect(bloc.state.bankedTape, pressed('1 2 ft × 5 ft ='));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '= that lands the answer the strip leads with is a keypad key: it '
        'closes the "Saved to history" card (row 56)',
        build: watching,
        act: (bloc) async {
          type(bloc, '1 + 1 = [Length] 2 0 ft [Width] 1 0 ft');
          await bloc.stream.firstWhere((state) => state.bankedTape != null);
          expect(bloc.state.equalsLands, isNotNull);
          type(bloc, '=');
          await bloc.stream.firstWhere((state) => state.bankedTape == null);
        },
        verify: (bloc) {
          expect(bloc.state.valueText, '200ft²');
          expect(bloc.state.toast, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Undo after a units change brings the tape back in the newer unit '
        'setting (rule 4.14; row 609)',
        build: watching,
        act: (bloc) async {
          type(bloc, '1 2 ft × 5 ft = C');
          await bloc.stream.firstWhere((state) => state.bankedTape != null);
          bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
          await bloc.stream.firstWhere(
            (state) => state.currentUnitSystem == UnitSystem.metric,
          );
          expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
          bloc.add(const CalculatorUndoPressed());
          await bloc.stream.firstWhere((state) => state.bankedTape == null);
        },
        verify: (bloc) {
          expect(bloc.state.currentUnitSystem, UnitSystem.metric);
          expect(
            bloc.state.tape,
            pressed('1 2 ft × 5 ft =').withPreferences(
              const CalculatorPreferences(system: MeasurementSystem.metric),
            ),
          );
        },
      );

      test('a closed display is the same state closed again, and a pulled '
          'down one closes with one more reset to draw it anew by', () {
        const closed = CalculatorState();
        expect(closed.withHistoryClosed(), same(closed));
        const peeking = CalculatorState(
          historyStage: DisplayAreaStage.expandedPrevious,
          historyStageResets: 2,
        );
        expect(
          peeking.withHistoryClosed(),
          const CalculatorState(historyStageResets: 3),
        );
        expect(
          const CalculatorState(historyStageResets: 1),
          isNot(equals(closed)),
        );
        expect(closed.copyWith(historyStageResets: 4).historyStageResets, 4);
        expect(peeking.copyWith().historyStageResets, 2);
      });
    });

    group('U2 2/2 (CA-1098): the history cards the display area draws '
        '(Section 1.6, "Session card")', () {
      CalculatorBloc watching() {
        history.watchesChanges = true;
        return Modular.get<CalculatorBloc>();
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'the cards go oldest first, so the display area peeks at the newest '
        'and lists it beside the tape, and a card reads its session: the '
        'chips as the display draws a tape with nothing open, the result it '
        'was banked with, Today and when it was banked (walkthrough 13.3; '
        'row 322)',
        setUp: () async {
          await history.bankSession(pressed('1 + 1 ='));
          await history.bankSession(pressed('1 2 ft × 5 ft ='));
        },
        build: watching,
        verify: (bloc) {
          final cards = bloc.state.historyCards;
          expect(
            [for (final card in cards) card.id],
            ['session-1', 'session-2'],
          );
          expect(
            [
              for (final chip in cards.last.chips)
                '${chip.label} ${chip.value}',
            ],
            ['null 12ft', 'null ×5ft', 'Calc 60ft²'],
          );
          expect(
            [for (final chip in cards.last.chips) chip.type],
            [
              CoreCalculatorChipType.editable,
              CoreCalculatorChipType.editable,
              CoreCalculatorChipType.result,
            ],
          );
          expect(cards.last.resultText, '60ft²');
          expect(cards.last.isToday, isTrue);
          expect(cards.last.bankedAt, history.now);
        },
      );

      test('the cards are built once per history that lands: a state that '
          'keeps the history, copied or made anew as C makes it, keeps the '
          'very cards, and a new history builds new ones', () async {
        await history.bankSession(pressed('1 2 ft'));
        final entries = [
          HistoryEntry(
            session: history.sessions.single,
            tape: pressed('1 2 ft'),
            isToday: true,
          ),
        ];
        final landed = const CalculatorState().copyWith(history: entries);

        final typed = landed.copyWith(tape: pressed('5'));

        expect(identical(typed.historyCards, landed.historyCards), isTrue);
        expect(
          identical(
            CalculatorState(history: entries).historyCards,
            landed.historyCards,
          ),
          isTrue,
        );
        expect(typed.copyWith(history: const []).historyCards, isEmpty);
        expect(landed.historyCards.single.chips.single.value, '12ft');
      });

      test('a card of a tape banked on another day is not dated Today, and a '
          'tape banked without a result has no result text', () async {
        await history.bankSession(pressed('1 2 ft'));
        final card = CalculatorState(
          history: [
            HistoryEntry(
              session: history.sessions.single,
              tape: pressed('1 2 ft'),
              isToday: false,
            ),
          ],
        ).historyCards.single;

        expect(card.isToday, isFalse);
        expect(card.resultText, isNull);
        expect(card.chips.single.value, '12ft');
        expect(card.bankedAt, history.now);
      });

      test('two cards are the same card only when the session, its day, its '
          'chips and its result are the same', () {
        final chips = CalculatorState(tape: pressed('1 2 ft')).chipsList;
        final today = history.now;
        CalculatorHistoryCard card({
          required DateTime bankedAt,
          required List<CoreCalculatorChip> chips,
          String id = 'session-1',
          bool isToday = true,
          String? resultText = '12ft',
        }) => CalculatorHistoryCard(
          id: id,
          isToday: isToday,
          bankedAt: bankedAt,
          chips: chips,
          resultText: resultText,
        );
        final shown = card(bankedAt: today, chips: chips);

        expect(card(bankedAt: today, chips: chips), shown);
        expect(
          card(bankedAt: today, chips: chips, id: 'session-2'),
          isNot(shown),
        );
        expect(
          card(bankedAt: today, chips: chips, isToday: false),
          isNot(shown),
        );
        expect(
          card(bankedAt: today.add(const Duration(days: 1)), chips: chips),
          isNot(shown),
        );
        expect(card(bankedAt: today, chips: const []), isNot(shown));
        expect(
          card(bankedAt: today, chips: chips, resultText: null),
          isNot(shown),
        );
      });
    });
  });
}
