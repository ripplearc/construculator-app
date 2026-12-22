import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('S2b: the history stage and the keypad fold live in the bloc '
        '(Sections 1.4 and 1.6; CA-1091)', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'the display pulled down and pushed back, and the keypad folded and '
        'unfolded, are states; the panel shows only with the keypad folded '
        'under a collapsed display',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeypadFoldChanged(true))
          ..add(
            const CalculatorHistoryStageChanged(
              DisplayAreaStage.expandedCurrent,
            ),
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
        'the display settling on the same stage twice, and the keypad folded '
        'twice over, are one state each: the next key is the next state',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(
            const CalculatorHistoryStageChanged(
              DisplayAreaStage.expandedCurrent,
            ),
          )
          ..add(
            const CalculatorHistoryStageChanged(
              DisplayAreaStage.expandedCurrent,
            ),
          )
          ..add(const CalculatorKeypadFoldChanged(true))
          ..add(const CalculatorKeypadFoldChanged(true))
          ..add(const CalculatorDigitPressed('9')),
        expect: () => [
          const CalculatorState(historyStage: DisplayAreaStage.expandedCurrent),
          const CalculatorState(
            historyStage: DisplayAreaStage.expandedCurrent,
            isKeypadFolded: true,
          ),
          tapeState(pressed('9')).copyWith(
            historyStage: DisplayAreaStage.expandedCurrent,
            isKeypadFolded: true,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the keypad folded under a full-screen display shows no panel; the '
        'panel comes when the display is pushed back',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(
            const CalculatorHistoryStageChanged(DisplayAreaStage.fullScreen),
          )
          ..add(const CalculatorKeypadFoldChanged(true)),
        expect: () => [
          const CalculatorState(historyStage: DisplayAreaStage.fullScreen),
          const CalculatorState(
            historyStage: DisplayAreaStage.fullScreen,
            isKeypadFolded: true,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.showsDetailPanel, isFalse);
          expect(
            bloc.state
                .copyWith(historyStage: DisplayAreaStage.collapsed)
                .showsDetailPanel,
            isTrue,
          );
        },
      );

      test('the panel shows under no pulled-down display, full screen '
          'included, however the keypad stands', () {
        for (final stage in const [
          DisplayAreaStage.expandedCurrent,
          DisplayAreaStage.expandedPrevious,
          DisplayAreaStage.fullScreen,
        ]) {
          expect(
            CalculatorState(
              isKeypadFolded: true,
              historyStage: stage,
            ).showsDetailPanel,
            isFalse,
            reason: '$stage, folded',
          );
          expect(
            CalculatorState(historyStage: stage).showsDetailPanel,
            isFalse,
            reason: '$stage, unfolded',
          );
        }
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a reset keeps the fold and, as C does, puts the display back to '
        'its closed stage (row 607)',
        build: () => bloc,
        seed: () => tapeState(pressed('2 + 3 =')).copyWith(
          isKeypadFolded: true,
          historyStage: DisplayAreaStage.expandedCurrent,
        ),
        act: (bloc) => bloc.add(const CalculatorResetRequested()),
        expect: () => [const CalculatorState(isKeypadFolded: true)],
        verify: (bloc) {
          expect(bloc.state.tape.chips, isEmpty);
          expect(bloc.state.showsDetailPanel, isTrue);
        },
      );

      test('the panel shows under a collapsed display with the keypad '
          'folded, and not otherwise', () {
        expect(
          const CalculatorState(isKeypadFolded: true).showsDetailPanel,
          isTrue,
        );
        expect(const CalculatorState().showsDetailPanel, isFalse);
        expect(
          const CalculatorState(
            isKeypadFolded: true,
            historyStage: DisplayAreaStage.expandedPrevious,
          ).showsDetailPanel,
          isFalse,
        );
        expect(
          const CalculatorState(
            historyStage: DisplayAreaStage.collapsed,
          ).showsDetailPanel,
          isFalse,
        );
      });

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
    });

    group('S2b 2/2: the "Saved to history" card and the pending Undo '
        '(Section 1.7, term 2.19, rule 4.9; CA-1091)', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'a banked tape shows the card with its result, and the next key '
        'closes the card and still does its job',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(const CalculatorDigitPressed('9')),
        expect: () => [
          CalculatorState(bankedTape: pressed('2 + 3 ='), toastsRaised: 1),
          tapeState(pressed('9')).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      test('the card names the key and the result the tape rendered, and '
          'says carried forward when an operator took it', () {
        expect(
          CalculatorState(bankedTape: pressed('2 + 3 =')).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: 'Calc',
            resultText: '5',
            carriedForward: false,
          ),
        );
        expect(
          CalculatorState(
            bankedTape: pressed('2 + 3 ='),
            bankedCarriedForward: true,
          ).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: 'Calc',
            resultText: '5',
            carriedForward: true,
          ),
        );
        expect(
          CalculatorState(bankedTape: pressed('[Length] 2 2 ft')).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: null,
            resultText: null,
            carriedForward: false,
          ),
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'Undo brings the banked tape back exactly and closes the card; Undo '
        'with no card does nothing',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('[Length] 2 2 ft × 2 =')))
          ..add(const CalculatorUndoPressed())
          ..add(const CalculatorUndoPressed()),
        expect: () => [
          CalculatorState(
            bankedTape: pressed('[Length] 2 2 ft × 2 ='),
            toastsRaised: 1,
          ),
          tapeState(pressed('[Length] 2 2 ft × 2 =')).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) {
          expect(bloc.state.tape, pressed('[Length] 2 2 ft × 2 ='));
          expect(bloc.state.toast, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'View closes the card and opens the history full screen; a new bank '
        'replaces the card',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(
            CalculatorSessionBanked(pressed('4 × 5 ='), carriedForward: true),
          )
          ..add(const CalculatorHistoryViewPressed()),
        expect: () => [
          CalculatorState(bankedTape: pressed('2 + 3 ='), toastsRaised: 1),
          CalculatorState(
            bankedTape: pressed('4 × 5 ='),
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

      blocTest<CalculatorBloc, CalculatorState>(
        'Undo and the next key each close a carried-forward card with its '
        '"carried forward" mark, so a later card never inherits it',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(
            CalculatorSessionBanked(pressed('2 + 3 ='), carriedForward: true),
          )
          ..add(const CalculatorDigitPressed('9'))
          ..add(
            CalculatorSessionBanked(pressed('4 × 5 ='), carriedForward: true),
          )
          ..add(const CalculatorUndoPressed()),
        expect: () => [
          CalculatorState(
            bankedTape: pressed('2 + 3 ='),
            bankedCarriedForward: true,
            toastsRaised: 1,
          ),
          tapeState(pressed('9')).copyWith(toastsRaised: 1),
          tapeState(pressed('9')).copyWith(
            bankedTape: () => pressed('4 × 5 ='),
            bankedCarriedForward: true,
            toastsRaised: 2,
          ),
          tapeState(pressed('4 × 5 =')).copyWith(toastsRaised: 2),
        ],
        verify: (bloc) => expect(bloc.state.bankedCarriedForward, isFalse),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'banking an empty tape shows the card with no result',
        build: () => bloc,
        act: (bloc) => bloc.add(const CalculatorSessionBanked(Tape())),
        expect: () => [
          const CalculatorState(bankedTape: Tape(), toastsRaised: 1),
        ],
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorSavedToHistoryToast(
            resultKey: null,
            resultText: null,
            carriedForward: false,
          ),
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a tape that ended in an error banks with the card naming the keys '
        'and the error: 9999999 ft × 9999999 = (decision tree rows 35 and '
        '153)',
        build: () => bloc,
        act: (bloc) => bloc.add(
          CalculatorSessionBanked(
            pressed('9 9 9 9 9 9 9 ft × 9 9 9 9 9 9 9 ='),
          ),
        ),
        verify: (bloc) {
          expect(bloc.state.bankedTape!.chips.last, isA<ErrorChip>());
          expect(
            bloc.state.toast,
            const CalculatorSavedToHistoryToast(
              resultKey: null,
              resultText: '9999999ft × 9999999',
              error: CalculationError.outOfRange,
              carriedForward: false,
            ),
          );
        },
      );

      test('an error tape that went on from a result names that result and '
          'the steps after it, not the steps before it', () {
        expect(
          CalculatorState(
            bankedTape: pressed(
              '2 ft + 3 ft = × 2 = × 9 9 9 9 9 9 9 × 9 9 9 9 9 9 9 =',
            ),
          ).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: 'Calc',
            resultText: '10ft 0in × 9999999 × 9999999',
            error: CalculationError.outOfRange,
            carriedForward: false,
          ),
        );
      });

      test('a tape that ended in a dimension error names its keys with '
          'their units', () {
        expect(
          CalculatorState(bankedTape: pressed('7 lbs ÷ 1 2 ft =')).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: null,
            resultText: '7lbs ÷ 12ft',
            error: CalculationError.dimensionError,
            carriedForward: false,
          ),
        );
      });

      test('an error tape names a bracket in its chain as the tape spells '
          'it, with its operator once', () {
        expect(
          CalculatorState(
            bankedTape: pressed('9 9 9 9 9 9 9 ft × ( 9 9 9 9 9 9 9 ( ='),
          ).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: null,
            resultText: '9999999ft × (9999999)',
            error: CalculationError.outOfRange,
            carriedForward: false,
          ),
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'the bank goes after the key that banked: that key leaves the card '
        'showing and the next key closes it, while a bank sent before its key '
        'is closed by that same key',
        build: () => bloc,
        seed: () => tapeState(pressed('2 + 3')),
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('9'))
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(const CalculatorDigitPressed('8'))
          ..add(CalculatorSessionBanked(pressed('2 + 3 9 8')))
          ..add(const CalculatorDigitPressed('7')),
        skip: 1,
        expect: () => [
          tapeState(
            pressed('2 + 3 9'),
          ).copyWith(bankedTape: () => pressed('2 + 3 ='), toastsRaised: 1),
          tapeState(pressed('2 + 3 9 8')).copyWith(toastsRaised: 1),
          tapeState(
            pressed('2 + 3 9 8'),
          ).copyWith(bankedTape: () => pressed('2 + 3 9 8'), toastsRaised: 2),
          tapeState(pressed('2 + 3 9 8 7')).copyWith(toastsRaised: 2),
        ],
      );

      test('the card names the last chip of the banked tape, the answer the '
          'tape ended on, not the Calc before it: 1 ÷ 2 = [ASIN] reads '
          'Arcsine 30°', () {
        expect(
          CalculatorState(bankedTape: pressed('1 ÷ 2 = [ASIN]')).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: 'Arcsine',
            resultText: '30°',
            carriedForward: false,
          ),
        );
      });

      test('the card reads a length, an angle and the largest number, '
          '19,999,999.99, as the tape\'s own chip does', () {
        for (final (keys, key, text) in const [
          ('5 ft + 7 ft =', 'Calc', '12ft 0in'),
          ('1 ÷ 2 = [ASIN]', 'Arcsine', '30°'),
          ('1 9 9 9 9 9 9 8 . 9 9 + 1 =', 'Calc', '19,999,999.99'),
        ]) {
          final banked = pressed(keys);
          expect(
            CalculatorState(bankedTape: banked).toast,
            CalculatorSavedToHistoryToast(
              resultKey: key,
              resultText: text,
              carriedForward: false,
            ),
            reason: keys,
          );
          expect(
            CalculatorState(tape: banked).chipsList.last.value,
            text,
            reason: keys,
          );
        }
      });

      test('the card renders a result with its unit as the tape did', () {
        expect(
          CalculatorState(
            bankedTape: pressed('[Length] 1 2 ft × 5 ft ='),
          ).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: 'Calc',
            resultText: '60ft²',
            carriedForward: false,
          ),
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'Undo after the next key closed the card does nothing: the typed key '
        'stays',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(const CalculatorDigitPressed('9'))
          ..add(const CalculatorUndoPressed()),
        expect: () => [
          CalculatorState(bankedTape: pressed('2 + 3 ='), toastsRaised: 1),
          tapeState(pressed('9')).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) {
          expect(bloc.state.tape, pressed('9'));
          expect(bloc.state.bankedTape, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'View twice is one state: the next key is the next state',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(const CalculatorHistoryViewPressed())
          ..add(const CalculatorHistoryViewPressed())
          ..add(const CalculatorDigitPressed('9')),
        expect: () => [
          CalculatorState(bankedTape: pressed('2 + 3 ='), toastsRaised: 1),
          const CalculatorState(
            historyStage: DisplayAreaStage.fullScreen,
            toastsRaised: 1,
          ),
          tapeState(pressed('9')).copyWith(
            historyStage: DisplayAreaStage.fullScreen,
            toastsRaised: 1,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'C after a bank closes the card with the tape, and a reset does too',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(CalculatorSessionBanked(pressed('4 × 5 =')))
          ..add(const CalculatorResetRequested()),
        expect: () => [
          CalculatorState(bankedTape: pressed('2 + 3 ='), toastsRaised: 1),
          const CalculatorState(toastsRaised: 1),
          CalculatorState(bankedTape: pressed('4 × 5 ='), toastsRaised: 2),
          const CalculatorState(toastsRaised: 2),
        ],
        verify: (bloc) {
          expect(bloc.state.bankedTape, isNull);
          expect(bloc.state.toast, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the close the card sends after its Undo or View hides the card and '
        'leaves the banked tape as it is',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(const CalculatorToastClosed()),
        expect: () => [
          CalculatorState(bankedTape: pressed('2 + 3 ='), toastsRaised: 1),
          CalculatorState(
            bankedTape: pressed('2 + 3 ='),
            toastsRaised: 1,
            toastClosed: true,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.toastClosed, isTrue);
          expect(bloc.state.bankedTape, pressed('2 + 3 ='));
        },
      );

      test('a bank while an edit\'s removed result is still to be said shows '
          'the removed-result Alert, not the card', () {
        expect(
          CalculatorState(
            bankedTape: pressed('2 + 3 ='),
            removedResults: const ['Arcsine'],
          ).toast,
          const CalculatorResultRemovedToast(keys: ['Arcsine']),
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a bank arriving while the removed-result Alert shows keeps that '
        'Alert, holds the tape for Undo behind it, and raises no new message, '
        'so the Alert is not said again',
        build: () => bloc,
        seed: () => const CalculatorState(removedResults: ['Arcsine']),
        act: (bloc) => bloc.add(CalculatorSessionBanked(pressed('2 + 3 ='))),
        expect: () => [
          CalculatorState(
            removedResults: const ['Arcsine'],
            bankedTape: pressed('2 + 3 ='),
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.bankedTape, pressed('2 + 3 ='));
          expect(
            bloc.state.toast,
            const CalculatorResultRemovedToast(keys: ['Arcsine']),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a refused key after a bank closes the card too, and its Alert shows',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 1,
        verify: (bloc) {
          expect(bloc.state.bankedTape, isNull);
          expect(bloc.state.refusal, isNotNull);
          expect(bloc.state.toast, isNot(isA<CalculatorSavedToHistoryToast>()));
        },
      );
    });

    group('U1 1/2 (CA-1097): the card names the session history keeps its '
        'tape under, and Undo takes that session out again (walkthrough '
        '13.2)', () {
      List<String> sessionIds() => [
        for (final session in history.sessions) session.id,
      ];

      blocTest<CalculatorBloc, CalculatorState>(
        'Undo brings the tape back and takes the session the card names out '
        'of history; the other sessions stay',
        build: () => bloc,
        act: (bloc) async {
          await history.bankSession(pressed('1 + 1 ='));
          await history.bankSession(pressed('2 + 3 ='));
          bloc
            ..add(
              CalculatorSessionBanked(
                pressed('2 + 3 ='),
                sessionId: 'session-2',
              ),
            )
            ..add(const CalculatorUndoPressed());
        },
        expect: () => [
          CalculatorState(
            bankedTape: pressed('2 + 3 ='),
            bankedSessionId: 'session-2',
            toastsRaised: 1,
          ),
          tapeState(pressed('2 + 3 =')).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) {
          expect(sessionIds(), contains('session-1'));
          expect(sessionIds(), isNot(contains('session-2')));
          expect(history.tapes.keys, isNot(contains('session-2')));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a card that names no session undoes the tape and takes nothing out '
        'of history',
        build: () => bloc,
        act: (bloc) async {
          await history.bankSession(pressed('2 + 3 ='));
          bloc
            ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
            ..add(const CalculatorUndoPressed());
        },
        skip: 1,
        expect: () => [tapeState(pressed('2 + 3 =')).copyWith(toastsRaised: 1)],
        verify: (bloc) => expect(sessionIds(), contains('session-1')),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an Undo after View, with the history open, takes nothing out of '
        'history',
        build: () => bloc,
        act: (bloc) async {
          await history.bankSession(pressed('2 + 3 ='));
          bloc
            ..add(
              CalculatorSessionBanked(
                pressed('2 + 3 ='),
                sessionId: 'session-1',
              ),
            )
            ..add(const CalculatorHistoryViewPressed())
            ..add(const CalculatorUndoPressed());
        },
        skip: 1,
        expect: () => [
          CalculatorState(
            historyStage: DisplayAreaStage.fullScreen,
            bankedTape: pressed('2 + 3 ='),
            bankedSessionId: 'session-1',
            viewedSessionId: 'session-1',
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) => expect(sessionIds(), contains('session-1')),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Undo on a card that arrived behind a refusal takes the refusal away '
        'with the tape it was about, so no Alert is left with an empty body',
        build: () => bloc,
        seed: () => tapeState(pressed('2 in in')),
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Length'))
          ..add(
            CalculatorSessionBanked(pressed('2 + 3 ='), sessionId: 'session-1'),
          )
          ..add(const CalculatorUndoPressed()),
        verify: (bloc) {
          expect(bloc.state.tape, pressed('2 + 3 ='));
          expect(bloc.state.refusal, isNull);
          expect(bloc.state.toast, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the next key forgets the session with the card, and so does a key '
        'the tape refuses',
        build: () => bloc,
        act: (bloc) async {
          await history.bankSession(pressed('2 + 3 ='));
          bloc
            ..add(
              CalculatorSessionBanked(
                pressed('2 + 3 ='),
                sessionId: 'session-1',
              ),
            )
            ..add(const CalculatorDigitPressed('9'))
            ..add(
              CalculatorSessionBanked(
                pressed('2 + 3 ='),
                sessionId: 'session-1',
              ),
            )
            ..add(const CalculatorEqualsPressed())
            ..add(const CalculatorUndoPressed());
        },
        skip: 1,
        verify: (bloc) {
          expect(bloc.state.refusal, isNotNull);
          expect(bloc.state.bankedTape, isNull);
          expect(bloc.state.bankedSessionId, isNull);
          expect(sessionIds(), contains('session-1'));
        },
        expect: () => [
          tapeState(pressed('9')).copyWith(toastsRaised: 1),
          tapeState(pressed('9')).copyWith(
            bankedTape: () => pressed('2 + 3 ='),
            bankedSessionId: () => 'session-1',
            toastsRaised: 2,
          ),
          isA<CalculatorState>()
              .having((state) => state.tape, 'tape', pressed('9'))
              .having((state) => state.refusal, 'refusal', isNotNull)
              .having((state) => state.bankedTape, 'card', isNull)
              .having((state) => state.bankedSessionId, 'session', isNull),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Undo still brings the tape back when the session is gone from '
        'history already',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(
            CalculatorSessionBanked(pressed('2 + 3 ='), sessionId: 'session-9'),
          )
          ..add(const CalculatorUndoPressed()),
        skip: 1,
        expect: () => [tapeState(pressed('2 + 3 =')).copyWith(toastsRaised: 1)],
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
  });
}
