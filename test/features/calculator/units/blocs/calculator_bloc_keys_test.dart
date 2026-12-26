import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('walkthrough 11.1: Length 22ft then Width 18ft 8in', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'produces the engine\'s tape step by step, every key a state',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Length'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorUnitSelected(Unit.inch)),
        expect: () => [
          tapeState(pressed('[Length]')),
          tapeState(pressed('[Length] 2')),
          tapeState(pressed('[Length] 2 2')),
          tapeState(pressed('[Length] 2 2 ft')),
          tapeState(pressed('[Length] 2 2 ft [Width]')),
          tapeState(pressed('[Length] 2 2 ft [Width] 1')),
          tapeState(pressed('[Length] 2 2 ft [Width] 1 8')),
          tapeState(pressed('[Length] 2 2 ft [Width] 1 8 ft')),
          tapeState(pressed('[Length] 2 2 ft [Width] 1 8 ft 8')),
          tapeState(pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in')),
        ],
      );

      test('and the state reads the tape back for the display', () {
        final state = tapeState(pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in'));
        expect(state.tape.beingTyped, isNotNull);
        expect(state.labelKeyId, 'Width');
        expect(state.valueText, '18ft 8in');
        expect(
          [for (final chip in state.chipsList) '${chip.label}${chip.value}'],
          ['Length22ft', 'Width18ft 8in'],
        );
        expect(state.chipsList.first.type, CoreCalculatorChipType.editable);
        expect(state.chipsList.last.type, CoreCalculatorChipType.active);
      });
    });

    group('each key reaches its tape method', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'a decimal point, a fraction and an operator',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('.'))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorFractionPressed())
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.inch)),
        skip: 8,
        expect: () => [tapeState(pressed('1 . 5 ft + 1 / 2 in'))],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'equals lands the running total: 2ft × 3 = is Calc 6ft 0in',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.multiply))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorEqualsPressed()),
        skip: 4,
        expect: () => [tapeState(pressed('2 ft × 3 ='))],
        verify: (bloc) {
          expect(bloc.state.labelKeyId, Tape.calcKey);
          expect(bloc.state.valueText, '6ft 0in');
          expect(bloc.state.tape.beingTyped, isNull);
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['2ft', '×3', '6ft 0in'],
          );
          expect(bloc.state.chipsList.last.type, CoreCalculatorChipType.result);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ removes the last token and C clears the tape',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.clearAll)),
        skip: 2,
        expect: () => [tapeState(pressed('2 4 ⌫')), CalculatorState.initial()],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the bracket key opens a bracket and closes it, as one chip',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorOperatorPressed(Operator.multiply))
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorControlActioned(ControlAction.paren)),
        skip: 6,
        expect: () => [tapeState(pressed('2 + ( 3 × 4 ('))],
        verify: (bloc) {
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['2', '3×4'],
          );
          final bracket = bloc.state.chipsList.last;
          expect(bracket.type, CoreCalculatorChipType.bracketClosed);
          expect(bracket.factor, CoreIcons.addOperator);
          expect(
            [for (final chip in bloc.state.chipsList) chip.inert],
            [false, false],
          );
          expect(bloc.state.labelKeyId, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an open bracket reads as one with no closing parenthesis',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3')),
        skip: 1,
        expect: () => [tapeState(pressed('( 3'))],
        verify: (bloc) {
          final bracket = bloc.state.chipsList.single;
          expect(bracket.value, '3');
          expect(bracket.type, CoreCalculatorChipType.bracketOpen);
          expect(bracket.factor, isNull);
          expect(bracket.label, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'typing inside a bracket reads as typing: the label and the value '
        'row read the chip inside, the tape the whole bracket',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorOperatorPressed(Operator.multiply))
          ..add(const CalculatorDigitPressed('4')),
        skip: 5,
        expect: () => [tapeState(pressed('2 + ( 3 × 4'))],
        verify: (bloc) {
          expect(bloc.state.tape.beingTyped, isNotNull);
          expect(bloc.state.labelKeyId, isNull);
          expect(bloc.state.valueText, '4');
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['2', '3×4'],
          );
          expect(
            [for (final chip in bloc.state.chipsList) chip.type],
            [
              CoreCalculatorChipType.editable,
              CoreCalculatorChipType.bracketOpen,
            ],
          );
          expect(bloc.state.chipsList.last.factor, CoreIcons.addOperator);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the chips before an open bracket are inert until it closes (term '
        '2.22: dimmed and cannot be tapped)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorControlActioned(ControlAction.paren)),
        skip: 3,
        expect: () => [
          tapeState(pressed('2 + ( 3')),
          tapeState(pressed('2 + ( 3 (')),
        ],
        verify: (bloc) {
          expect(
            [for (final chip in bloc.state.chipsList) chip.inert],
            [false, false],
          );
        },
      );

      test('while a bracket is open every chip before it is inert, and the '
          'bracket itself is not', () {
        final open = tapeState(pressed('2 + ( 3'));
        expect([for (final chip in open.chipsList) chip.inert], [true, false]);
        expect(open.chipsList.last.type, CoreCalculatorChipType.bracketOpen);
      });
    });

    group('what the tape says comes with the state', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'a refused key keeps the tape and carries the refusal; the next '
        'taken key clears it',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorDigitPressed('5')),
        expect: () => [
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.nothingToCompute),
          ),
          tapeState(pressed('5')),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the same refusal twice in a row is one state',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorEqualsPressed()),
        expect: () => [
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.nothingToCompute),
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a refused unit, an unfinished fraction and a zero under the fraction '
        'line each carry their own reason',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorFractionPressed())
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorDigitPressed('0')),
        expect: () => [
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.typeANumberFirst),
            refusedUnit: Unit.foot,
          ),
          tapeState(pressed('1')),
          tapeState(pressed('1 /')),
          tapeState(pressed('1 /')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 1,
          ),
          tapeState(pressed('1 /')).copyWith(
            refusal: () => const TapeEntryRefused(EntryRefusal.zeroDenominator),
            toastsRaised: 1,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a notice rides with the change that caused it and goes with the next',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3')),
        skip: 3,
        expect: () => [
          tapeState(pressed('2 +'), notice: TapeNotice.emptyBracketsRemoved),
          tapeState(pressed('2 + 3')),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an error chip is read as its error for the label and no value',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('7'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorOperatorPressed(Operator.divide))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorEqualsPressed()),
        skip: 7,
        expect: () => [
          tapeState(
            pressed('7 8 lbs ÷ 1 2 ft ='),
          ).copyWith(toastsRaised: 1, landedAnError: true),
        ],
        verify: (bloc) {
          expect(bloc.state.labelKeyId, CalculationError.dimensionError.name);
          expect(bloc.state.valueText, '');
          final chip = bloc.state.chipsList.last;
          expect(chip.label, CalculationError.dimensionError.name);
          expect(chip.value, isNull);
          expect(chip.type, CoreCalculatorChipType.error);
        },
      );
    });

    group('a unit under a length-only key (Section 3, "Takes: A length")', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'a weight unit from the Unit group or the unit column is refused '
        'under Width and Height, and the number stays typed for a length '
        'unit to finish',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorKeySelected('Height'))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSelected(Unit.kilogram)),
        skip: 2,
        expect: () => [
          tapeState(pressed('[Width] 5')).copyWith(
            refusal: () => const TapeEntryRefused(EntryRefusal.needsLength),
            refusedUnit: () => Unit.pound,
            toastsRaised: 1,
          ),
          tapeState(pressed('[Width] 5 ft')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Width] 5 ft [Height]')).copyWith(toastsRaised: 1),
          tapeState(
            pressed('[Width] 5 ft [Height] 5'),
          ).copyWith(toastsRaised: 1),
          tapeState(pressed('[Width] 5 ft [Height] 5')).copyWith(
            refusal: () => const TapeEntryRefused(EntryRefusal.needsLength),
            refusedUnit: () => Unit.kilogram,
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) => expect(bloc.state.valueText, '5'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a weight unit after a finished length under Width is refused and '
        'the tail stays typed (Width 18 [Feet] 8 [Lbs]), and a unit pressed '
        'again under Width keeps the length instead of raising it to an area',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorUnitSelected(Unit.inch))
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 5,
        expect: () => [
          tapeState(pressed('[Width] 1 8 ft 8')).copyWith(
            refusal: () => const TapeEntryRefused(EntryRefusal.tailNeedsLength),
            refusedUnit: () => Unit.pound,
            toastsRaised: 1,
          ),
          tapeState(pressed('[Width] 1 8 ft 8 in')).copyWith(toastsRaised: 1),
          const CalculatorState(toastsRaised: 1),
          tapeState(pressed('[Width]')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Width] 5')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Width] 5 ft')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Width] 5 ft')).copyWith(
            refusal: () => const TapeUnitRefused(
              UnitKeyRefused(UnitKeyRefusal.keepsLength),
            ),
            refusedUnit: () => Unit.foot,
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) => expect(bloc.state.valueText, '5ft'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a bare number and a chip inside a bracket hold any unit: the flag '
        'is read off the chip being typed, not the key before the bracket',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorKeySelected('lbs')),
        skip: 9,
        expect: () => [tapeState(pressed('5 lbs + [Width] 5 ft + ( 3 lbs'))],
        verify: (bloc) => expect(bloc.state.valueText, '3lbs'),
      );
    });

    group('S1a 2/2: the keys the bloc tells apart', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'a trig key presses its function, after its number (38 [SIN]) or '
        'before it ([ATAN] 16)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('SIN'))
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(const CalculatorKeySelected('ATAN'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('6')),
        skip: 2,
        expect: () => [
          tapeState(pressed('3 8 [SIN]')),
          CalculatorState.initial(),
          tapeState(pressed('[ATAN]')),
          tapeState(pressed('[ATAN] 1')),
          tapeState(pressed('[ATAN] 1 6')),
          // C banked the sine tape, and its card follows the keys typed
          // while the store took it (U1)
          tapeState(pressed('[ATAN] 1 6')).copyWith(
            bankedTape: () => pressed('3 8 [SIN]'),
            bankedSessionId: () => 'session-1',
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.labelKeyId, TrigFunction.arctangent.key);
          expect(bloc.state.valueText, '16');
          expect(bloc.state.tape.beingTyped, isNotNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        "the keyboard's SIN id reaches the engine's sine: 38 [SIN] answers "
        'Sine 0.615661 on the tape',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('SIN')),
        skip: 2,
        expect: () => [tapeState(pressed('3 8 [SIN]'))],
        verify: (bloc) {
          expect(bloc.state.labelKeyId, TrigFunction.sine.key);
          expect(bloc.state.valueText, '0.615661');
          expect(bloc.state.tape.beingTyped, isNull);
          expect(bloc.state.chipsList.last.label, TrigFunction.sine.key);
          expect(bloc.state.chipsList.last.value, '0.615661');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        "the keyboard's ATAN id reaches the engine's arctangent: [ATAN] 1 6 "
        'offers Arctangent 86.42°',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('ATAN'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('6')),
        skip: 2,
        expect: () => [tapeState(pressed('[ATAN] 1 6'))],
        verify: (bloc) {
          expect(bloc.state.labelKeyId, TrigFunction.arctangent.key);
          expect(bloc.state.valueText, '16');
          expect(
            bloc.state.tape.trigAnswer,
            isA<Answer>().having(
              (answer) => const QuantityFormatter().format(answer.value),
              'text',
              '86.42°',
            ),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the D:M:S key types a segment: 38 [DMS] 30 [DMS] 45',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('DMS'))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorDigitPressed('0'))
          ..add(const CalculatorKeySelected('DMS'))
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorDigitPressed('5')),
        skip: 7,
        expect: () => [tapeState(pressed('3 8 [DMS] 3 0 [DMS] 4 5'))],
        verify: (bloc) => expect(bloc.state.valueText, '38°30\'45"'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Pitch, Slope and Sides take a plain number, so an operator leaves '
        'the bare number as complete',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Pitch'))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorDigitPressed('0'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorKeySelected('Sides'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorOperatorPressed(Operator.add)),
        skip: 3,
        expect: () => [
          tapeState(pressed('[Pitch] 3 0 +')),
          tapeState(pressed('[Pitch] 3 0 + [Sides]')),
          tapeState(pressed('[Pitch] 3 0 + [Sides] 6')),
          tapeState(pressed('[Pitch] 3 0 + [Sides] 6 +')),
        ],
        verify: (bloc) {
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['30°', '+6', '+'],
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a length unit under Slope is refused with the tape\'s own reason',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Slope'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 2,
        expect: () => [
          tapeState(pressed('[Slope] 6')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.slopeTakesAGrade),
            refusedUnit: () => Unit.foot,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Slope takes a % grade, so a weight or board '
        'feet under it is refused and the 6 stays: Slope 6 [Lbs], a second '
        '[Lbs] and [Bd Ft] never read 6lbs or 6bf',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Slope'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorKeySelected('bf')),
        verify: (bloc) {
          expect(bloc.state.tape, pressed('[Slope] 6'));
          expect(
            bloc.state.refusal,
            const TapeRefused(TapeRefusal.slopeTakesAGrade),
          );
          expect(bloc.state.valueText, '6%');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Sides takes a count, so every unit under '
        'it is refused and the 6 stays: Sides 6 [Feet], a second [Feet] and '
        '[Lbs] never read 6ft, 6ft² or 6lbs',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Sides'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorKeySelected('lbs')),
        verify: (bloc) {
          expect(bloc.state.tape, pressed('[Sides] 6'));
          expect(
            bloc.state.refusal,
            const TapeRefused(TapeRefusal.sidesTakesACount),
          );
          expect(bloc.state.valueText, '6');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Pitch holds a length only: a unit pressed again under it keeps the '
        'length instead of raising it to an area (Pitch 6 [Inch] [Inch] stays '
        'Pitch 6in), and a weight under it is refused with the number kept',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Pitch'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorUnitSelected(Unit.inch))
          ..add(const CalculatorUnitSelected(Unit.inch))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(const CalculatorKeySelected('Pitch'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorKeySelected('lbs')),
        skip: 3,
        expect: () => [
          tapeState(pressed('[Pitch] 6 in')).copyWith(
            refusal: () => const TapeUnitRefused(
              UnitKeyRefused(UnitKeyRefusal.keepsLength),
            ),
            refusedUnit: () => Unit.inch,
            toastsRaised: 1,
          ),
          tapeState(pressed('[Pitch] 6 in ft')).copyWith(toastsRaised: 1),
          const CalculatorState(toastsRaised: 1),
          tapeState(pressed('[Pitch]')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Pitch] 6')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Pitch] 6')).copyWith(
            refusal: () => const TapeEntryRefused(EntryRefusal.needsLength),
            refusedUnit: () => Unit.pound,
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) => expect(bloc.state.tape.active!.entry.text, '6'),
      );

      for (final id in const ['SIN', 'COS', 'TAN', 'ASIN', 'ACOS', 'ATAN']) {
        blocTest<CalculatorBloc, CalculatorState>(
          'a trig key after a Sides count is refused with the Sides message '
          'and the tape stays Sides 12: [Sides] 12 [$id]',
          build: () => bloc,
          act: (bloc) => bloc
            ..add(const CalculatorKeySelected('Sides'))
            ..add(const CalculatorDigitPressed('1'))
            ..add(const CalculatorDigitPressed('2'))
            ..add(CalculatorKeySelected(id)),
          skip: 3,
          expect: () => [
            tapeState(pressed('[Sides] 1 2')).copyWith(
              refusal: () => const TapeRefused(TapeRefusal.sidesIsNotAnAngle),
            ),
          ],
          verify: (bloc) {
            expect(bloc.state.labelKeyId, PlainNumberKeys.sides);
            expect(bloc.state.valueText, '12');
          },
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ after the operator makes the Sides count the chip being typed '
        'again, so a trig key is still refused: [Sides] 6 + ⌫ [SIN]',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Sides'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorKeySelected('SIN')),
        skip: 4,
        expect: () => [
          tapeState(pressed('[Sides] 6 + ⌫')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.sidesIsNotAnAngle),
          ),
        ],
        verify: (bloc) => expect(bloc.state.valueText, '6'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the D:M:S key after a Sides count is refused with the same Sides '
        'message as a trig key: [Sides] 12 [DMS]',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Sides'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorKeySelected('DMS')),
        skip: 3,
        expect: () => [
          tapeState(pressed('[Sides] 1 2')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.sidesIsNotAnAngle),
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ steps back through 8, ft, 8 and 1, the + waits again and the new '
        'value lands: 2 ft + 18 ft 8 ⌫ ⌫ ⌫ ⌫ 5 ft = is 7ft 0in',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorEqualsPressed()),
        skip: 10,
        expect: () => [
          tapeState(pressed('2 ft +')),
          tapeState(pressed('2 ft + 5')),
          tapeState(pressed('2 ft + 5 ft')),
          tapeState(pressed('2 ft + 5 ft =')),
        ],
        verify: (bloc) => expect(
          const QuantityFormatter().format(
            (bloc.state.tape.chips.last as ResultChip).value,
          ),
          '7ft 0in',
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ empties a named chip and keeps it under its key: [Width] 18 ft 8 '
        '⌫ ⌫ ⌫ ⌫ leaves an empty Width, and 5 ft reads Width 5ft',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 8,
        expect: () => [
          tapeState(pressed('[Width]')),
          tapeState(pressed('[Width] 5')),
          tapeState(pressed('[Width] 5 ft')),
        ],
        verify: (bloc) {
          expect(bloc.state.labelKeyId, 'Width');
          expect(bloc.state.valueText, '5ft');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'after a weight under Width is refused, ⌫ takes the 5 back and 5 ft '
        'reads Width 5ft: [Width] 5 [Lbs] ⌫ 5 ft',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 2,
        expect: () => [
          tapeState(pressed('[Width] 5')).copyWith(
            refusal: () => const TapeEntryRefused(EntryRefusal.needsLength),
            refusedUnit: () => Unit.pound,
            toastsRaised: 1,
          ),
          tapeState(pressed('[Width]')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Width] 5')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Width] 5 ft')).copyWith(toastsRaised: 1),
        ],
      );
    });

    test(
      'the initial state is an empty imperial tape with the first group',
      () {
        final state = CalculatorState.initial();
        expect(state.tape, const Tape());
        expect(state.currentGroupIndex, 0);
        expect(state.groupOrder, CalculatorGroupId.defaultOrder);
        expect(state.currentUnitSystem, UnitSystem.imperial);
        expect(state.tape.beingTyped, isNull);
        expect(state.labelKeyId, isNull);
        expect(state.valueText, '');
        expect(state.chipsList, isEmpty);
        expect(state.notice, isNull);
        expect(state.refusal, isNull);
      },
    );
  });
}
