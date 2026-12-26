import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('S1c 3/5: a tap on a chip of the tape (rule 4.8)', () {
      Tape lengthWidthArea() {
        final typed = pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in');
        final area = const DeterministicRules()
            .answersFor(typed.namedValues)
            .firstWhere((answer) => answer.key == 'Area');
        return (typed.landAnswer('Area', area.value) as TapeChanged).tape;
      }

      test('the equals key reads Update while a chip is edited and the tape '
          'has a result, and the = sign while it has none, where the press '
          'still lands what the strip offers (B1; product decision of 13 '
          'November 2026)', () {
        final landed = lengthWidthArea();
        expect(CalculatorState(tape: landed).equalsKeyId, isNull);
        final edited = (landed.tapChip(1) as TapeChanged).tape;
        expect(
          CalculatorState(tape: edited).equalsKeyId,
          CalculatorState.updateKey,
        );
        final typed = pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in');
        expect(
          CalculatorState(tape: typed).equalsKeyId,
          DeterministicRules.areaKey,
        );
        final editedFirst = (typed.tapChip(0) as TapeChanged).tape;
        final state = CalculatorState(tape: editedFirst);
        expect(state.equalsKeyId, isNull);
        expect(state.equalsLands, isNotNull);
        expect(
          state.equalsLands!.key,
          DeterministicRules.areaKey,
          reason: '= still lands Area while the key shows the = sign',
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a tapped chip reaches the tape as tapChip, and nothing else',
        build: () => bloc,
        seed: () => CalculatorState(tape: lengthWidthArea()),
        act: (bloc) => bloc.add(const CalculatorChipTapped(0)),
        expect: () => [
          tapeState((lengthWidthArea().tapChip(0) as TapeChanged).tape),
        ],
        verify: (bloc) {
          expect(bloc.state.tape.editing!.index, 0);
          expect(bloc.state.labelKeyId, 'Length');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a tap the tape refuses is carried as the refusal',
        build: () => bloc,
        seed: () => CalculatorState(tape: lengthWidthArea()),
        act: (bloc) => bloc.add(const CalculatorChipTapped(2)),
        // the Area stays on the display, so the store's answer for it
        // follows the refusal (S2a 2/2)
        expect: () {
          final refused = CalculatorState(
            tape: lengthWidthArea(),
            refusal: const TapeRefused(TapeRefusal.chipCannotBeEdited),
          );
          return [refused, refused.copyWith(stores: storesOf(refused))];
        },
      );

      test('while a chip is edited the results after it are drawn dashed, '
          'the edited chip active, and the results before it stay results', () {
        final tape = pressed('3 × 4 = × 2 =');
        expect(tape.chips, hasLength(5));
        final editing = (tape.tapChip(3) as TapeChanged).tape;

        final faces = [
          for (final chip in CalculatorState(tape: editing).chipsList)
            chip.type,
        ];
        expect(faces, [
          CoreCalculatorChipType.editable,
          CoreCalculatorChipType.editable,
          CoreCalculatorChipType.result,
          CoreCalculatorChipType.active,
          CoreCalculatorChipType.dashed,
        ]);

        final sealed = (editing.pressEquals() as TapeChanged).tape;
        expect([
          for (final chip in CalculatorState(tape: sealed).chipsList) chip.type,
        ], everyElement(isNot(CoreCalculatorChipType.dashed)));
      });

      test('the editing guard reads as a toast with the incomplete number, or '
          'with no number for an empty chip (Section 5, "Finish this value '
          'first")', () {
        final dangling = CalculatorState(
          tape: pressed('[Length] 1 8'),
          refusal: const TapeRefused(TapeRefusal.finishThisValueFirst),
        );
        expect(dangling.toast, const CalculatorFinishValueToast(value: '18'));

        final emptied = pressed(
          '⌫ ⌫ ⌫ ⌫ ⌫',
          tape: (lengthWidthArea().tapChip(1) as TapeChanged).tape,
        );
        final empty = CalculatorState(
          tape: emptied,
          refusal: const TapeRefused(TapeRefusal.finishThisValueFirst),
        );
        expect(empty.toast, const CalculatorFinishValueToast(value: ''));
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'the bracket key inside an edit is refused with "Finish the edit '
        'first", also on a complete value, and the edit stays open; a second '
        'tap on the chip closes the edit and the key then banks the tape and '
        'opens a bracket on a new one (Section 5.5, "Edit cannot be '
        'abandoned"; CA-1514; row 319, case 2)',
        build: () => bloc,
        seed: () => tapeState(pressed('2 + 3 × 4 =')),
        act: (bloc) => bloc
          ..add(const CalculatorChipTapped(1))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorChipTapped(1))
          ..add(const CalculatorControlActioned(ControlAction.paren)),
        expect: () => [
          tapeState(pressed('2 + 3 × 4 = tap:1')),
          tapeState(pressed('2 + 3 × 4 = tap:1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.noBracketInsideAnEdit),
            toastsRaised: 1,
          ),
          tapeState(
            pressed('2 + 3 × 4 = tap:1 tap:1'),
          ).copyWith(toastsRaised: 1),
          tapeState(pressed('(')).copyWith(toastsRaised: 1),
          CalculatorState(
            tape: pressed('('),
            bankedTape: pressed('2 + 3 × 4 = tap:1 tap:1'),
            bankedSessionId: 'session-1',
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) => expect(bloc.state.tape.openBracket, isNotNull),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the bracket key twice inside the same edit raises "Finish the edit '
        'first" twice over, and the edit and the chips stay as they were '
        '(rule 4.12; CA-1514)',
        build: () => bloc,
        seed: () => tapeState(pressed('2 + 3 × 4 =')),
        act: (bloc) => bloc
          ..add(const CalculatorChipTapped(1))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorControlActioned(ControlAction.paren)),
        expect: () => [
          tapeState(pressed('2 + 3 × 4 = tap:1')),
          tapeState(pressed('2 + 3 × 4 = tap:1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.noBracketInsideAnEdit),
            toastsRaised: 1,
          ),
          tapeState(pressed('2 + 3 × 4 = tap:1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.noBracketInsideAnEdit),
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, const CalculatorFinishTheEditToast());
          expect(bloc.state.tape.editing, isNotNull);
          expect(bloc.state.tape.openBracket, isNull);
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['2', '+3', '×4', '20'],
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ right after "Finish the edit first" edits the chip, closes the '
        'Alert, and the edit stays open (CA-1514)',
        build: () => bloc,
        seed: () => tapeState(pressed('2 + 3 × 4 =')),
        act: (bloc) => bloc
          ..add(const CalculatorChipTapped(1))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorControlActioned(ControlAction.delete)),
        expect: () => [
          tapeState(pressed('2 + 3 × 4 = tap:1')),
          tapeState(pressed('2 + 3 × 4 = tap:1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.noBracketInsideAnEdit),
            toastsRaised: 1,
          ),
          tapeState(pressed('2 + 3 × 4 = tap:1 ⌫')).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(
            bloc.state.tape.editing,
            isA<({int index, ValueChip chip})>().having(
              (editing) => editing.index,
              'index',
              1,
            ),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the bracket key while the chip right after a closed bracket is '
        'being edited is refused with "Finish the edit first" too, and the '
        'closed bracket is not reopened (CA-1514)',
        build: () => bloc,
        seed: () => tapeState(pressed('( 2 + 3 ( × 4 =')),
        act: (bloc) => bloc
          ..add(const CalculatorChipTapped(1))
          ..add(const CalculatorControlActioned(ControlAction.paren)),
        expect: () => [
          tapeState(pressed('( 2 + 3 ( × 4 = tap:1')),
          tapeState(pressed('( 2 + 3 ( × 4 = tap:1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.noBracketInsideAnEdit),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, const CalculatorFinishTheEditToast());
          expect(bloc.state.tape.editing, isNotNull);
          expect(bloc.state.tape.editing!.index, 1);
          expect(bloc.state.tape.openBracket, isNull);
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['2+3', '×4', '20'],
          );
        },
      );

      test('the bracket refusal inside an edit reads as the "Finish the edit '
          'first" toast (CA-1514)', () {
        final editing = pressed('2 + 3 × 4 = tap:1');
        expect(
          CalculatorState(
            tape: editing,
            refusal: editing.openNewBracket(),
          ).toast,
          const CalculatorFinishTheEditToast(),
        );
        expect(
          [
            for (final chip in CalculatorState(tape: editing).chipsList)
              chip.value,
          ],
          ['2', '+3', '×4', '20'],
        );
      });

      test('⌫ again on the emptied first chip of a chain reads "Type a new '
          'first value" (rule 4.8)', () {
        final chain = pressed('2 + 3 =');
        final reopened = (chain.tapChip(0) as TapeChanged).tape;
        final emptied = (reopened.backspace() as TapeChanged).tape;
        final refusal = emptied.backspace();
        expect(refusal, const TapeRefused(TapeRefusal.typeANewFirstValue));
        expect(
          CalculatorState(tape: emptied, refusal: refusal).toast,
          const CalculatorTypeNewFirstValueToast(),
        );
      });

      test('a refusal with no words yet reads as no toast, and so does the '
          'tape\'s refusal of a tap on a result, which the page never sends '
          'since a result chip takes no tap', () {
        expect(
          CalculatorState(
            tape: lengthWidthArea(),
            refusal: const TapeRefused(TapeRefusal.chipCannotBeEdited),
          ).toast,
          isNull,
        );
        expect(
          CalculatorState(
            tape: lengthWidthArea(),
            refusal: const TapeRefused(TapeRefusal.typeANumberFirst),
          ).toast,
          isNull,
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a result an edit removes is named in the state for its message, and '
        'the next key clears it',
        build: () => bloc,
        seed: () => CalculatorState(
          tape: (pressed('0 . 5 [ASIN]').tapChip(0) as TapeChanged).tape,
        ),
        act: (bloc) => bloc
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorChipTapped(0))
          ..add(const CalculatorDigitPressed('3')),
        skip: 4,
        verify: (bloc) {
          expect(bloc.state.removedResults, isEmpty);
          expect(bloc.state.toast, isNull);
          expect(bloc.state.valueText, '23');
        },
        expect: () {
          final retyped =
              (pressed('0 . 5 [ASIN]').tapChip(0) as TapeChanged).tape;
          final edited = pressed('⌫ ⌫ ⌫ 2', tape: retyped);
          final sealed = edited.tapChip(0) as TapeChanged;
          expect(sealed.removed, ['Arcsine']);
          return [
            CalculatorState(
              tape: sealed.tape,
              notice: TapeNotice.resultRemoved,
              removedResults: const ['Arcsine'],
              toastsRaised: 1,
            ),
            tapeState(
              pressed('3', tape: sealed.tape),
            ).copyWith(toastsRaised: 1),
          ];
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the Alert\'s ✕ marks the message closed, and the next key taken or '
        'refused opens the way for the next one (Section 5: ✕ or the next '
        'key closes it)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Length'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorToastClosed())
          ..add(const CalculatorGroupSelected(2))
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorToastClosed())
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 2,
        expect: () => [
          tapeState(pressed('[Length] 1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 1,
          ),
          tapeState(pressed('[Length] 1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 1,
            toastClosed: true,
          ),
          tapeState(
            pressed('[Length] 1'),
          ).copyWith(toastsRaised: 1, toastClosed: true, currentGroupIndex: 2),
          tapeState(pressed('[Length] 1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 2,
            currentGroupIndex: 2,
          ),
          tapeState(pressed('[Length] 1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 2,
            toastClosed: true,
            currentGroupIndex: 2,
          ),
          tapeState(
            pressed('[Length] 1 ft'),
          ).copyWith(toastsRaised: 2, currentGroupIndex: 2),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a key the tape refuses clears a removed result too, so the toast is '
        'not shown twice',
        build: () => bloc,
        seed: () => CalculatorState(
          tape: pressed('[Length] 1 8'),
          removedResults: const ['Arcsine'],
        ),
        act: (bloc) => bloc.add(const CalculatorKeySelected('Width')),
        expect: () => [
          CalculatorState(
            tape: pressed('[Length] 1 8'),
            refusal: const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 1,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the same guard raised twice is counted twice, so the page shows its '
        'toast twice, and a key that says nothing leaves the count alone',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Length'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 3,
        expect: () => [
          tapeState(pressed('[Length] 1 8')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 1,
          ),
          tapeState(pressed('[Length] 1 8')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 2,
          ),
          tapeState(pressed('[Length] 1 8 ft')).copyWith(toastsRaised: 2),
        ],
      );

      Tape widthReopened(String keys) => pressed(
        keys,
        tape: (lengthWidthArea().tapChip(1) as TapeChanged).tape,
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a unit the reopened compound cannot take is kept with the refusal, '
        'and the toast names it (S65: "Can\'t append yards here")',
        build: () => bloc,
        seed: () => CalculatorState(tape: widthReopened('7 8')),
        act: (bloc) => bloc.add(const CalculatorUnitSelected(Unit.yard)),
        expect: () => [
          CalculatorState(
            tape: widthReopened('7 8'),
            refusal: const TapeEntryRefused(EntryRefusal.cannotAppendUnit),
            refusedUnit: Unit.yard,
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorCannotAppendUnitToast(
            value: '18ft 8in 78',
            unit: Unit.yard,
          ),
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a weight key under a dimension key names the key and the unit, the '
        'same message after a finished length (S69; B2, product decision of '
        '13 November 2026)',
        build: () => bloc,
        seed: () => CalculatorState(tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 5')),
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('kg')),
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorNeedsLengthToast(key: 'Width', unit: Unit.kilogram),
        ),
        expect: () => [
          CalculatorState(
            tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 5'),
            refusal: const TapeEntryRefused(EntryRefusal.needsLength),
            refusedUnit: Unit.pound,
            toastsRaised: 1,
          ),
          CalculatorState(
            tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 5 ft'),
            toastsRaised: 1,
          ),
          CalculatorState(
            tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 5 ft 8'),
            toastsRaised: 1,
          ),
          CalculatorState(
            tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 5 ft 8'),
            refusal: const TapeEntryRefused(EntryRefusal.tailNeedsLength),
            refusedUnit: Unit.kilogram,
            toastsRaised: 2,
          ),
        ],
      );

      for (final (unitKey, unit) in const [
        ('lbs', Unit.pound),
        ('bf', Unit.boardFoot),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'a weight or board feet under Pitch is refused in the Pitch words, '
          'never the length words: Pitch 30 then $unitKey (B3; rule 4.10)',
          build: () => bloc,
          act: (bloc) => bloc
            ..add(const CalculatorKeySelected('Pitch'))
            ..add(const CalculatorDigitPressed('3'))
            ..add(const CalculatorDigitPressed('0'))
            ..add(CalculatorKeySelected(unitKey)),
          skip: 3,
          expect: () => [
            isA<CalculatorState>()
                .having((s) => s.valueText, 'valueText', '30°')
                .having(
                  (s) => s.refusal,
                  'refusal',
                  const TapeEntryRefused(EntryRefusal.needsLength),
                )
                .having(
                  (s) => s.toast,
                  'toast',
                  CalculatorPitchUnitToast(unit: unit, value: '30'),
                ),
          ],
        );
      }

      for (final (name, digits) in const [
        ('1/4, where = is refused', ['1', '4']),
        ('6/12, where = gives 26.57°', ['6', '1', '2']),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'a weight under a fraction typed under Pitch is refused with no '
          'words, since the Pitch body would name a = that is not true: '
          'Pitch $name (B4; rule 4.10)',
          build: () => bloc,
          act: (bloc) {
            bloc
              ..add(const CalculatorKeySelected('Pitch'))
              ..add(CalculatorDigitPressed(digits.first))
              ..add(const CalculatorFractionPressed());
            for (final digit in digits.skip(1)) {
              bloc.add(CalculatorDigitPressed(digit));
            }
            bloc.add(const CalculatorKeySelected('lbs'));
          },
          skip: digits.length + 2,
          expect: () => [
            isA<CalculatorState>()
                .having(
                  (s) => s.refusal,
                  'refusal',
                  const TapeEntryRefused(EntryRefusal.needsLength),
                )
                .having((s) => s.toast, 'toast', isNull),
          ],
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'a weight after a rise already typed under Pitch is refused with no '
        'words, since the doc has none for it and the length words would '
        'send the user to Feet (B3)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Pitch'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorUnitSelected(Unit.inch))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorKeySelected('lbs')),
        skip: 4,
        expect: () => [
          isA<CalculatorState>()
              .having(
                (s) => s.refusal,
                'refusal',
                const TapeEntryRefused(EntryRefusal.tailNeedsLength),
              )
              .having((s) => s.toast, 'toast', isNull),
        ],
      );

      test('the first refusal reads as "Width takes a length", the words the '
          'tail order gets', () {
        final state = CalculatorState(
          tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 5'),
          refusal: const TapeEntryRefused(EntryRefusal.needsLength),
          refusedUnit: Unit.pound,
        );
        expect(
          state.toast,
          const CalculatorNeedsLengthToast(key: 'Width', unit: Unit.pound),
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'Inch again on [Pitch] 6/12 [Inch] gives the row 456 Alert, '
        '"Pitch keeps 6in", never a silent refusal (Section 5, "at any time '
        'under Pitch"; rows 456 and 622; CA-1541)',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('[Pitch] 6 / 1 2 in')),
        act: (bloc) => bloc.add(const CalculatorUnitSelected(Unit.inch)),
        expect: () => [
          CalculatorState(
            tape: pressed('[Pitch] 6 / 1 2 in'),
            refusal: const TapeUnitRefused(
              UnitKeyRefused(UnitKeyRefusal.keepsLength),
            ),
            refusedUnit: Unit.inch,
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorKeepsLengthToast(
            key: 'Pitch',
            unit: Unit.inch,
            value: '6in',
          ),
        ),
      );
      blocTest<CalculatorBloc, CalculatorState>(
        'the first Inch on [Pitch] 6/12 is accepted with no Alert: the chip '
        'stays 6in/12in (row 622)',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('[Pitch] 6 / 1 2')),
        act: (bloc) => bloc.add(const CalculatorUnitSelected(Unit.inch)),
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(bloc.state.valueText, '6in/12in');
        },
      );
      blocTest<CalculatorBloc, CalculatorState>(
        'Inch again on [Pitch] 6 [Inch] names the rise, "Pitch keeps 6in", '
        'never 6in/12in (row 456)',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('[Pitch] 6 in')),
        act: (bloc) => bloc.add(const CalculatorUnitSelected(Unit.inch)),
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorKeepsLengthToast(
            key: 'Pitch',
            unit: Unit.inch,
            value: '6in',
          ),
        ),
      );
      blocTest<CalculatorBloc, CalculatorState>(
        'a unit pressed again under a dimension key is kept with the refusal, '
        'and the toast says what it would make (S65: "would make this 4in²")',
        build: () => bloc,
        seed: () => CalculatorState(tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 4 in')),
        act: (bloc) => bloc.add(const CalculatorUnitSelected(Unit.inch)),
        expect: () => [
          CalculatorState(
            tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 4 in'),
            refusal: const TapeUnitRefused(
              UnitKeyRefused(UnitKeyRefusal.keepsLength),
            ),
            refusedUnit: Unit.inch,
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorKeepsLengthToast(
            key: 'Width',
            unit: Unit.inch,
            value: '4in',
          ),
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a unit key on a result that would raise it is refused with no '
        'message: the "keeps" message speaks only under a dimension key '
        '(B1; Section 5.2)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.multiply))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('0'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 8,
        expect: () => [
          tapeState(pressed('1 2 ft × 1 0 ft =')).copyWith(
            refusal: () => const TapeUnitRefused(
              UnitKeyRefused(UnitKeyRefusal.keepsLength),
            ),
            refusedUnit: () => Unit.foot,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(bloc.state.toastsRaised, 0);
        },
      );

      test('a unit that is not a length under a dimension key is named for '
          'the unit pressed: Width 8 [Bd Ft] (B2; product decision of 13 '
          'November 2026); Width 18 [Feet] 8 [Bd Ft] has words of its own '
          '(decision tree row 620)', () {
        const toast = CalculatorNeedsLengthToast(
          key: 'Width',
          unit: Unit.boardFoot,
        );
        expect(
          CalculatorState(
            tape: pressed('[Width] 8'),
            refusal: const TapeEntryRefused(EntryRefusal.needsLength),
            refusedUnit: Unit.boardFoot,
          ).toast,
          toast,
        );
        expect(
          CalculatorState(
            tape: pressed('[Width] 1 8 ft 8'),
            refusal: const TapeEntryRefused(EntryRefusal.tailNeedsLength),
            refusedUnit: Unit.boardFoot,
          ).toast,
          isA<CalculatorPartNeedsItsLengthUnitToast>(),
        );
        expect(
          CalculatorState(
            tape: pressed('[Width] 1 8 ft 7 / 1 6'),
            refusal: const TapeEntryRefused(EntryRefusal.tailNeedsLength),
            refusedUnit: Unit.pound,
          ).toast,
          const CalculatorNeedsLengthToast(key: 'Width', unit: Unit.pound),
        );
      });

      test(
        'a refusal that is not a unit\'s, or a unit refusal the bloc did not '
        'name, has no unit toast',
        () {
          expect(
            CalculatorState(
              tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 4 in'),
              refusal: const TapeUnitRefused(
                UnitKeyRefused(UnitKeyRefusal.keepsLength),
              ),
            ).toast,
            isNull,
          );
          expect(
            CalculatorState(
              tape: widthReopened('7 8'),
              refusal: const TapeEntryRefused(EntryRefusal.secondDecimalPoint),
              refusedUnit: Unit.yard,
            ).toast,
            isNull,
          );
        },
      );

      test('removed results read as their message, all of them named', () {
        expect(
          const CalculatorState(removedResults: ['Arcsine']).toast,
          const CalculatorResultRemovedToast(keys: ['Arcsine']),
        );
        expect(
          const CalculatorState(removedResults: ['Diagonal', 'Calc']).toast,
          const CalculatorResultRemovedToast(keys: ['Diagonal', 'Calc']),
        );
      });

      test(
        'while a bracket is reopened in the middle every other chip waits, '
        'and a result after it keeps its label but reads a dash (Section 7)',
        () {
          final open = pressed('2 + ( 3 × 4 ( × 5 = tap:1');
          final chips = CalculatorState(tape: open).chipsList;

          expect(
            [for (final chip in chips) chip.inert],
            [true, false, true, true],
          );
          expect(chips[1].type, CoreCalculatorChipType.bracketOpen);
          expect(chips[3].label, Tape.calcKey);
          expect(chips[3].value, '—');
          expect(chips[3].type, CoreCalculatorChipType.result);

          final closed = CalculatorState(
            tape: pressed('2 + ( 3 × 4 ( × 5 = tap:1 ('),
          );
          expect([
            for (final chip in closed.chipsList) chip.inert,
          ], everyElement(isFalse));
          expect(closed.chipsList[3].value, '70');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the "Editing this group" toast shows the first three times a bracket '
        'is reopened, and no more (Section 5.6)',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('2 + ( 3 × 4 (')),
        act: (bloc) {
          for (var reopened = 1; reopened <= 4; reopened++) {
            bloc
              ..add(const CalculatorChipTapped(1))
              ..add(const CalculatorControlActioned(ControlAction.paren));
          }
        },
        verify: (bloc) => expect(bloc.state.groupEditsNoticed, 4),
        expect: () {
          final closed = pressed('2 + ( 3 × 4 (');
          final open = pressed('2 + ( 3 × 4 ( tap:1');
          // The first three reopenings raise the toast; the fourth does not.
          int raised(int reopened) =>
              reopened < CalculatorState.groupEditToastsShown
              ? reopened
              : CalculatorState.groupEditToastsShown;
          return [
            for (var reopened = 1; reopened <= 4; reopened++) ...[
              CalculatorState(
                tape: open,
                notice: TapeNotice.editingThisGroup,
                groupEditsNoticed: reopened,
                toastsRaised: raised(reopened),
              ),
              CalculatorState(
                tape: closed,
                groupEditsNoticed: reopened,
                toastsRaised: raised(reopened),
              ),
            ],
          ];
        },
      );

      test(
        'the toast reads only while the count is within the first three',
        () {
          final open = pressed('2 + ( 3 × 4 ( tap:1');
          expect(
            CalculatorState(
              tape: open,
              notice: TapeNotice.editingThisGroup,
              groupEditsNoticed: 3,
            ).toast,
            const CalculatorEditingGroupToast(),
          );
          expect(
            CalculatorState(
              tape: open,
              notice: TapeNotice.editingThisGroup,
              groupEditsNoticed: 4,
            ).toast,
            isNull,
          );
          expect(
            CalculatorState(tape: open, groupEditsNoticed: 1).toast,
            isNull,
            reason: 'the next key clears the notice and with it the toast',
          );
        },
      );

      test('a chip being typed at the end leaves no result dashed', () {
        final tape = pressed('3 × 4 = × 2');
        expect([
          for (final chip in CalculatorState(tape: tape).chipsList) chip.type,
        ], isNot(contains(CoreCalculatorChipType.dashed)));
      });
    });

    group('S1c bracket edit: the count of reopenings (Section 5.6)', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'C starts a fresh tape, not a fresh screen: the reopenings already '
        'counted stay counted, so the toast does not come back',
        build: () => bloc,
        seed: () => CalculatorState(
          tape: pressed('2 + ( 3 × 4 ('),
          groupEditsNoticed: CalculatorState.groupEditToastsShown,
          toastsRaised: 3,
        ),
        act: (bloc) => bloc
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorChipTapped(1)),
        skip: 6,
        verify: (bloc) => expect(bloc.state.toast, isNull),
        expect: () => [
          tapeState(
            pressed('2 + ( 3 ( tap:1'),
            notice: TapeNotice.editingThisGroup,
          ).copyWith(
            groupEditsNoticed: CalculatorState.groupEditToastsShown + 1,
            toastsRaised: 3,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ straight after ) reopens the bracket and counts as a reopening, '
        'with the toast raised, as a tap does',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('2 + ( 3 × 4 (')),
        act: (bloc) =>
            bloc.add(const CalculatorControlActioned(ControlAction.delete)),
        verify: (bloc) =>
            expect(bloc.state.toast, const CalculatorEditingGroupToast()),
        expect: () => [
          tapeState(
            pressed('2 + ( 3 × 4 ( ⌫'),
            notice: TapeNotice.editingThisGroup,
          ).copyWith(groupEditsNoticed: 1, toastsRaised: 1),
        ],
      );

      test('a result before the reopened bracket keeps its number; only the '
          'results after it read a dash', () {
        final tape = pressed('2 + ( 3 ( = + ( 4 ( tap:3');
        expect(tape.openBracketIndex, 3);

        final chips = CalculatorState(tape: tape).chipsList;
        expect(chips[2].value, '5');
        expect(chips[2].inert, isTrue);
        expect(chips[3].inert, isFalse);
      });
    });
  });
}
