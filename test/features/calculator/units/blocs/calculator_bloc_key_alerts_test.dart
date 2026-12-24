import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('CA-1372 2/2: the red Alerts of an angle\'s parts (rule 4.10; '
        'decision tree rows 172 to 177, 370)', () {
      void type(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'DMS' => const CalculatorKeySelected('DMS'),
            'SIN' => const CalculatorKeySelected('SIN'),
            _ when key.startsWith('[') => CalculatorKeySelected(
              key.substring(1, key.length - 1),
            ),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      blocTest<CalculatorBloc, CalculatorState>(
        '38 [D:M:S] 7 then 5 is refused with "Minutes must be under 60", the '
        'chip stays 38°7′, and the Alert is raised once (rows 172, 177)',
        build: () => bloc,
        act: (bloc) => type(bloc, 'SIN 3 8 DMS 7 5'),
        skip: 5,
        expect: () => [
          tapeState(pressed('[SIN] 3 8 [DMS] 7')).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.partOfSixtyOrMore),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, const CalculatorPartUnderSixtyToast());
          expect(bloc.state.valueText, '38°7\'00"');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the point that would close 89 minutes is refused with the same '
        'words, and 30.89 stays a decimal (row 370; S85)',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Pitch] 3 0 . 8 9 .'),
        skip: 6,
        expect: () => [
          tapeState(pressed('[Pitch] 3 0 . 8 9')).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.partOfSixtyOrMore),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) =>
            expect(bloc.state.toast, const CalculatorPartUnderSixtyToast()),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a third digit in the minutes reads "Minutes have two digits", in the '
        'seconds "Seconds have two digits", and a point after the seconds '
        '"An angle has three parts" (rows 173, 174, 176)',
        build: () => bloc,
        act: (bloc) => type(bloc, 'SIN 3 8 DMS 5 9 0 DMS 1 2 3 .'),
        skip: 6,
        expect: () => [
          tapeState(pressed('[SIN] 3 8 [DMS] 5 9')).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.minutesHaveTwoDigits),
            toastsRaised: 1,
          ),
          tapeState(
            pressed('[SIN] 3 8 [DMS] 5 9 [DMS]'),
          ).copyWith(toastsRaised: 1),
          tapeState(
            pressed('[SIN] 3 8 [DMS] 5 9 [DMS] 1'),
          ).copyWith(toastsRaised: 1),
          tapeState(
            pressed('[SIN] 3 8 [DMS] 5 9 [DMS] 1 2'),
          ).copyWith(toastsRaised: 1),
          tapeState(pressed('[SIN] 3 8 [DMS] 5 9 [DMS] 1 2')).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.secondsHaveTwoDigits),
            toastsRaised: 2,
          ),
          tapeState(pressed('[SIN] 3 8 [DMS] 5 9 [DMS] 1 2')).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.angleHasThreeParts),
            toastsRaised: 3,
          ),
        ],
        verify: (bloc) =>
            expect(bloc.state.toast, const CalculatorAngleThreePartsToast()),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the point or the D:M:S key that would close three decimals as '
        'minutes reads "Minutes have two digits" / "Press ⌫ to remove a '
        'digit.", never naming the key just refused, and 30.059 stays a '
        'decimal ([Pitch] 30.059 then . and D:M:S; rule 4.12)',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Pitch] 3 0 . 0 5 9 . DMS'),
        skip: 7,
        expect: () => [
          tapeState(pressed('[Pitch] 3 0 . 0 5 9')).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.minutesHaveAThirdDigit),
            toastsRaised: 1,
          ),
          tapeState(pressed('[Pitch] 3 0 . 0 5 9')).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.minutesHaveAThirdDigit),
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) =>
            expect(bloc.state.toast, const CalculatorMinutesThirdDigitToast()),
      );

      test('each Alert reads in the words of rule 4.10', () {
        final labels = CalculatorLabelFormatter(AppLocalizationsEn());
        final toasts = {
          const CalculatorPartUnderSixtyToast(): (
            EntryRefusal.partOfSixtyOrMore,
            'Minutes must be under 60',
            'Press ⌫ and type the minutes again.',
          ),
          const CalculatorMinutesTwoDigitsToast(): (
            EntryRefusal.minutesHaveTwoDigits,
            'Minutes have two digits',
            'Press . to type the seconds, or = to finish the angle.',
          ),
          const CalculatorMinutesThirdDigitToast(): (
            EntryRefusal.minutesHaveAThirdDigit,
            'Minutes have two digits',
            'Press ⌫ to remove a digit.',
          ),
          const CalculatorSecondsTwoDigitsToast(): (
            EntryRefusal.secondsHaveTwoDigits,
            'Seconds have two digits',
            'Press = or an operator to finish the angle.',
          ),
          const CalculatorAngleThreePartsToast(): (
            EntryRefusal.angleHasThreeParts,
            'An angle has three parts',
            'Press = or an operator to finish the angle.',
          ),
        };
        for (final MapEntry(key: toast, value: (reason, title, body))
            in toasts.entries) {
          expect(
            CalculatorState(
              tape: pressed('[SIN] 3 8 [DMS] 5 9'),
              refusal: TapeEntryRefused(reason),
            ).toast,
            toast,
          );
          expect(labels.toastTitle(toast), title);
          expect(labels.toastBody(toast), body);
        }
      });
    });

    group('CA-1376 2/3: the % key, its chip and its red Alerts (Section 7, '
        '"Percent"; rule 4.12)', () {
      final labels = CalculatorLabelFormatter(AppLocalizationsEn());

      blocTest<CalculatorBloc, CalculatorState>(
        'the % key presses the percent on the tape',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('5 0 + 1 0')),
        act: (bloc) => bloc.add(const CalculatorPercentPressed()),
        expect: () => [CalculatorState(tape: pressed('5 0 + 1 0 %'))],
      );

      test('the chip reads "+10%", and a bracket "(5+5)%" (row 386)', () {
        expect(
          [
            for (final chip in CalculatorState(
              tape: pressed('1 0 0 0 + 5 0 0 + 1 0 %'),
            ).chipsList)
              chip.value,
          ],
          ['1000', '+500', '+10%'],
        );
        expect(
          CalculatorState(
            tape: pressed('2 0 0 + ( 5 + 5 ( %'),
          ).chipsList.last.value,
          '(5+5)%',
          reason: 'the bracket chip draws its operator as its factor',
        );
        expect(
          CalculatorState(
            tape: pressed('2 0 0 + ( 5 + 5 ( %'),
          ).chipsList.last.type,
          CoreCalculatorChipType.editable,
          reason: 'the closed-bracket chip has no place for a % after its )',
        );
        expect(
          CalculatorState(
            tape: pressed('2 0 0 + ( 5 + 5 ('),
          ).chipsList.last.type,
          CoreCalculatorChipType.bracketClosed,
        );
      });

      test('a reopened percent bracket reads like any open bracket, "5+5" in '
          'the open-bracket chip, and shows its % again once it closes', () {
        final reopened = CalculatorState(
          tape: pressed('2 0 0 + ( 5 + 5 ( % + 3 tap:1'),
        ).chipsList[1];
        expect(reopened.value, '5+5');
        expect(reopened.type, CoreCalculatorChipType.bracketOpen);

        final closedAgain = CalculatorState(
          tape: pressed('2 0 0 + ( 5 + 5 ( % + 3 tap:1 ('),
        ).chipsList[1];
        expect(closedAgain.value, '(5+5)%');
        expect(closedAgain.type, CoreCalculatorChipType.editable);
      });

      test('each refusal raises its red Alert in the words of rule 4.12', () {
        final cases = {
          '1 2 +': (
            TapeRefusal.percentNeedsANumber,
            const CalculatorPercentNeedsANumberToast(operator: '+'),
            'Type a number first',
            'Type the number after +, then press %.',
          ),
          '( 1 2': (
            TapeRefusal.percentNeedsAnOperator,
            const CalculatorPercentNeedsAnOperatorToast(insideABracket: true),
            '% needs an operator first',
            'Press ) and +, −, × or ÷, then the percent.',
          ),
          '1 2': (
            TapeRefusal.percentNeedsAnOperator,
            const CalculatorPercentNeedsAnOperatorToast(insideABracket: false),
            '% needs an operator first',
            'Press +, −, × or ÷, then the percent.',
          ),
          '2 0 0 × 1 0 %': (
            TapeRefusal.alreadyAPercent,
            const CalculatorAlreadyAPercentToast(),
            'Already a percent',
            'Press +, −, × or ÷ to go on, or ⌫ to remove the %.',
          ),
          '5 0 + 1 0 %': (
            TapeRefusal.percentTakesNoUnit,
            const CalculatorPercentTakesNoUnitToast(),
            'That number is a percent',
            'A percent has no unit. Press +, −, × or ÷ to go on.',
          ),
          '5 ft + 1 0 ft': (
            TapeRefusal.percentHasNoUnit,
            const CalculatorPercentHasNoUnitToast(),
            'A percent has no unit',
            'Press ⌫ to remove the unit, then press %.',
          ),
          '5 ÷ ( 2 − 2 (': (
            TapeRefusal.percentDividesByZero,
            const CalculatorPercentDividesByZeroToast(bracket: '(2−2)'),
            'Cannot divide by zero',
            'The bracket (2−2) is 0. Press ⌫ to change the bracket.',
          ),
        };
        for (final MapEntry(key: keys, value: (reason, toast, title, body))
            in cases.entries) {
          final state = CalculatorState(
            tape: pressed(keys),
            refusal: TapeRefused(reason),
          );
          expect(state.toast, toast, reason: keys);
          expect(labels.toastTitle(toast), title, reason: keys);
          expect(labels.toastBody(toast), body, reason: keys);
        }
      });

      blocTest<CalculatorBloc, CalculatorState>(
        '5 ÷ ( 2 − 2 ) then % is refused and the Alert names the bracket',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('5 ÷ ( 2 − 2 (')),
        act: (bloc) => bloc.add(const CalculatorPercentPressed()),
        expect: () => [
          CalculatorState(
            tape: pressed('5 ÷ ( 2 − 2 ('),
            refusal: const TapeRefused(TapeRefusal.percentDividesByZero),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorPercentDividesByZeroToast(bracket: '(2−2)'),
        ),
      );
    });

    group('CA-1551: the red Alert "Calculation can\'t be processed" names '
        'the two values that did not fit with their kinds, then the next step '
        '(Section 5.3; decision tree rows 294, 298 and 598; S18, S73)', () {
      const pounds = Weight(7800, unit: Unit.pound);
      const twelveFeet = Length(12 * Length.ticksPerFoot, unit: Unit.foot);
      final labels = CalculatorLabelFormatter(AppLocalizationsEn());

      void type(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            'in' => const CalculatorUnitSelected(Unit.inch),
            'lbs' => const CalculatorKeySelected('lbs'),
            '×' => const CalculatorOperatorPressed(Operator.multiply),
            '÷' => const CalculatorOperatorPressed(Operator.divide),
            '+' => const CalculatorOperatorPressed(Operator.add),
            '−' => const CalculatorOperatorPressed(Operator.subtract),
            '=' => const CalculatorEqualsPressed(),
            '(' => const CalculatorControlActioned(ControlAction.paren),
            '⌫' => const CalculatorControlActioned(ControlAction.delete),
            'C' => const CalculatorControlActioned(ControlAction.clearAll),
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

      String bodyOf(CalculatorState state) => switch (state.toast) {
        final toast? => labels.toastBody(toast),
        null => '',
      };

      blocTest<CalculatorBloc, CalculatorState>(
        '78 Lbs ÷ 12 Feet = lands the Dimension Error chip and the Alert '
        'reads "78lbs is a weight and 12ft is a length. Tap 12ft to change '
        'it." (row 598, case 3; S18)',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 lbs ÷ 1 2 ft ='),
        skip: 7,
        expect: () => [
          tapeState(
            pressed('7 8 lbs ÷ 1 2 ft ='),
          ).copyWith(toastsRaised: 1, landedAnError: true),
        ],
        verify: (bloc) {
          const landed = CalculatorIncompatibleKindsToast(
            left: pounds,
            leftText: '78lbs',
            right: twelveFeet,
            rightText: '12ft',
            insideABracket: false,
          );
          expect(bloc.state.toast, landed);
          expect(labels.toastTitle(landed), "Calculation can't be processed");
          expect(
            bodyOf(bloc.state),
            '78lbs is a weight and 12ft is a length. Tap 12ft to change it.',
          );
          expect(bloc.state.valueText, '');
          expect(bloc.state.suggestions, isEmpty);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '12 Feet ÷ 78 Lbs = names the same two values the other way round, '
        'the running result first',
        build: () => bloc,
        act: (bloc) => type(bloc, '1 2 ft ÷ 7 8 lbs ='),
        verify: (bloc) => expect(
          bodyOf(bloc.state),
          '12ft is a length and 78lbs is a weight. Tap 78lbs to change it.',
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '( 6 Feet + 2 Lbs then ( ) is refused: the bracket stays open with '
        'everything typed and the Alert reads "6ft is a length and 2lbs is a '
        'weight. Press ⌫ to change 2lbs." (row 598, case 1); ⌫, Feet and ( ) '
        'then close it and the Alert goes',
        build: () => bloc,
        act: (bloc) => type(bloc, '( 6 ft + 2 lbs ( ⌫ ft ('),
        skip: 6,
        expect: () => [
          tapeState(pressed('( 6 ft + 2 lbs')).copyWith(
            refusal: () => pressed('( 6 ft + 2 lbs').pressBracket(),
            toastsRaised: 1,
          ),
          tapeState(pressed('( 6 ft + 2 lbs ⌫')).copyWith(toastsRaised: 1),
          tapeState(pressed('( 6 ft + 2 lbs ⌫ ft')).copyWith(toastsRaised: 1),
          tapeState(pressed('( 6 ft + 2 lbs ⌫ ft (')).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(bloc.state.tape.openBracket, isNull);
          expect(bloc.state.valueText, '8ft 0in');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the bracket Alert names the value just typed and the running result '
        'inside the bracket',
        build: () => bloc,
        act: (bloc) => type(bloc, '( 6 ft + 2 lbs ('),
        verify: (bloc) {
          expect(bloc.state.tape.openBracket, isNotNull);
          expect(
            bodyOf(bloc.state),
            '6ft is a length and 2lbs is a weight. Press ⌫ to change 2lbs.',
          );
        },
      );

      for (final (keys, body) in const [
        (
          '1 + ( 1 ft + 2 (',
          '1ft has a unit and 2 has none. Press ⌫ to change 2.',
        ),
        ('( 1 ft + 2 =', '1ft has a unit and 2 has none. Press ⌫ to change 2.'),
        (
          '( 2 + 3 ft (',
          '2 has no unit and 3ft has a unit. Press ⌫ to change 3ft.',
        ),
        (
          '( 2 + 3 + 3 ft (',
          '5 has no unit and 3ft has a unit. Press ⌫ to change 3ft.',
        ),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          '$keys keeps the bracket open and the Alert says which value has no '
          'unit: "$body" (rows 294 and 598, case 2)',
          build: () => bloc,
          act: (bloc) => type(bloc, keys),
          verify: (bloc) {
            expect(bloc.state.refusal, isA<TapeBracketFailed>());
            expect(bloc.state.tape.openBracket, isNotNull);
            expect(bodyOf(bloc.state), body);
          },
        );
      }

      for (final (keys, body, edge) in const [
        (
          '6 ft + 2 ft + 2 lbs =',
          '8ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a worked-out length drops its 0in part (Q56)',
        ),
        (
          '6 ft + 2 ft 1 0 in + 2 lbs =',
          '8ft 10in is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a worked-out 10in keeps its inches',
        ),
        (
          '7 8 + 1 2 ft =',
          '78 has no unit and 12ft has a unit. Tap 12ft to change it.',
          'a number with no unit first (S73)',
        ),
        (
          '7 8 lbs ÷ 1 2 ft + 3 =',
          '78lbs is a weight and 12ft is a length. Tap 12ft to change it.',
          'the step that failed, not the last value typed',
        ),
        (
          '1 2 ft + ( 2 lbs + 3 lbs ( =',
          '12ft is a length and (2lbs+3lbs) is a weight. Tap (2lbs+3lbs) to '
              'change it.',
          'a closed bracket as the tape writes it',
        ),
        (
          '6 ft 0 in + 2 lbs =',
          '6ft 0in is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a typed 0in stays, as the tape writes it',
        ),
        (
          '2 . 5 ft + 2 lbs =',
          '2.5ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a typed decimal as the tape writes it',
        ),
        (
          '0 ft + 2 lbs =',
          '0ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'zero typed',
        ),
        (
          '6 ft − 6 ft + 2 lbs =',
          '0ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'zero worked out',
        ),
        (
          '2 ft − 6 ft + 2 lbs =',
          '-4ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a negative result',
        ),
        (
          '0 . 0 0 0 1 in + 2 lbs =',
          '0.0001in is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a typed value that shows as 0',
        ),
        (
          '0 . 0 0 0 1 in + 0 . 0 0 0 1 in + 2 lbs =',
          'Under 1/16in is a length and 2lbs is a weight. Tap 2lbs to '
              'change it.',
          'a worked-out value too small for its unit, as the tape writes it',
        ),
        (
          '1 0 0 0 0 0 0 0 ft + 9 9 9 9 9 9 9 ft + 2 lbs =',
          '19,999,999ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a result just under the limit as the tape writes that result',
        ),
        (
          '1 9 9 9 9 9 9 9 . 9 9 lbs ÷ 2 ft =',
          '19999999.99lbs is a weight and 2ft is a length. Tap 2ft to change '
              'it.',
          'the largest number the entry takes',
        ),
        (
          '[Length] 2 2 ft ÷ 2 lbs =',
          '22ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a named value first, written as its chip writes its value',
        ),
        (
          '2 lbs + [Length] 2 2 ft =',
          '2lbs is a weight and 22ft is a length. Tap 22ft to change it.',
          'a named value joined',
        ),
        (
          '[Pitch] 3 0 × 2 ft =',
          '30° is an angle and 2ft is a length. Tap 2ft to change it.',
          'Pitch × length is a Dimension Error (row 301) with the one body of '
              'row 598, not a Run prompt',
        ),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          '$keys reads "$body": $edge',
          build: () => bloc,
          act: (bloc) => type(bloc, keys),
          verify: (bloc) => expect(bodyOf(bloc.state), body),
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        '5 Lbs + ATAN 16 ÷ 12 = names the Arctangent worked out across its ÷ '
        'as an angle: "5lbs is a weight and 53.13° is an angle."',
        build: () => bloc,
        act: (bloc) => type(bloc, '5 lbs + [ATAN] 1 6 ÷ 1 2 ='),
        verify: (bloc) => expect(
          bodyOf(bloc.state),
          startsWith('5lbs is a weight and 53.13° is an angle. '),
        ),
      );

      test('Calc 8ft 0in carried on to + 2 Lbs = reads 8ft too: a result on '
          'the tape is worked out, so its 0in part drops (Q56)', () {
        expect(
          bodyOf(
            tapeState(
              pressed('6 ft + 2 ft = + 2 lbs ='),
            ).copyWith(landedAnError: true),
          ),
          '8ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a second = has nothing more to land, and raises the same Alert again',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 lbs ÷ 1 2 ft = ='),
        skip: 7,
        expect: () => [
          tapeState(
            pressed('7 8 lbs ÷ 1 2 ft ='),
          ).copyWith(toastsRaised: 1, landedAnError: true),
          tapeState(pressed('7 8 lbs ÷ 1 2 ft =')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.nothingToCompute),
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) => expect(
          bodyOf(bloc.state),
          '78lbs is a weight and 12ft is a length. Tap 12ft to change it.',
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ after the error chip removes it and the Alert with it, and C '
        'after it clears the tape and the Alert',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 lbs ÷ 1 2 ft = ⌫ C'),
        skip: 8,
        expect: () => [
          tapeState(pressed('7 8 lbs ÷ 1 2 ft = ⌫')).copyWith(toastsRaised: 1),
          const CalculatorState(toastsRaised: 1),
        ],
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'C straight after the error chip clears the tape and the Alert',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 lbs ÷ 1 2 ft = C'),
        skip: 7,
        expect: () => [
          tapeState(
            pressed('7 8 lbs ÷ 1 2 ft ='),
          ).copyWith(toastsRaised: 1, landedAnError: true),
          const CalculatorState(toastsRaised: 1),
        ],
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'only the key that lands the error chip raises the Alert: 78 Lbs ÷ '
        '12 Feet =, then 5 banks the tape, and Undo brings the error tape '
        'back with no Alert, since no key landed it',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '7 8 lbs ÷ 1 2 ft = 5');
          await bloc.stream.firstWhere((state) => state.bankedTape != null);
          bloc.add(const CalculatorUndoPressed());
        },
        skip: 10,
        expect: () => [
          tapeState(pressed('7 8 lbs ÷ 1 2 ft =')).copyWith(toastsRaised: 2),
        ],
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a strip chip no longer offered, accepted after the error chip, '
        'lands nothing and does not raise the Alert again',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('7'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorOperatorPressed(Operator.divide))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorEqualsPressed())
          ..add(
            const CalculatorSuggestionAccepted(
              CalculatorSuggestion(
                key: Tape.calcKey,
                value: Scalar(5),
                kind: CalculatorSuggestionKind.runningTotal,
                text: '5',
              ),
            ),
          ),
        skip: 8,
        expect: () => [
          tapeState(pressed('7 8 lbs ÷ 1 2 ft =')).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'tapping a chip of the failed step and tapping it again with nothing '
        'changed lands nothing, so the Alert does not come back (S66)',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 lbs ÷ 1 2 ft = tap:0 tap:0 tap:1 tap:1'),
        skip: 7,
        expect: () => [
          for (final keys in ['=', 'tap:0', 'tap:0', 'tap:1', 'tap:1'])
            isA<CalculatorState>().having(
              (state) => state.toastsRaised,
              'toastsRaised after $keys',
              1,
            ),
        ],
        verify: (bloc) {
          expect(bloc.state.tape.chips.last, isA<ErrorChip>());
          expect(bloc.state.toast, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'in a chip edit the Alert names the edited chip: 10 Feet + 2 Feet =, '
        'tap 10ft, ⌫ ⌫ ⌫, 5, then Lbs is refused inside the edit with the chip '
        'kept open and the Alert "5lbs is a weight and 2ft is a length. Press '
        '⌫ to change 5lbs.", and Feet then gives Calc 7ft 0in (rows 416 and '
        '598, case 4)',
        build: () => bloc,
        act: (bloc) => type(bloc, '1 0 ft + 2 ft = tap:0 ⌫ ⌫ ⌫ 5 lbs ft'),
        skip: 12,
        expect: () => [
          isA<CalculatorState>()
              .having(
                (state) => state.refusal,
                'refusal',
                isA<TapeEditFailed>(),
              )
              .having((state) => state.refusedUnit, 'refusedUnit', Unit.pound)
              .having((state) => state.toastsRaised, 'toastsRaised', 1)
              .having((state) => state.tape.editing!.index, 'editing', 0),
          tapeState(
            pressed('1 0 ft + 2 ft = tap:0 ⌫ ⌫ ⌫ 5 ft'),
          ).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) => expect(
          bloc.state.tape.chips.last,
          const ResultChip(
            key: Tape.calcKey,
            value: Length(7 * Length.ticksPerFoot, unit: Unit.footInch),
          ),
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the refused unit inside the edit raises the Alert with both values '
        'and the ⌫ ending',
        build: () => bloc,
        act: (bloc) => type(bloc, '1 0 ft + 2 ft = tap:0 ⌫ ⌫ ⌫ 5 lbs'),
        verify: (bloc) {
          expect(
            bloc.state.toast,
            const CalculatorIncompatibleKindsToast(
              left: Weight(500, unit: Unit.pound),
              leftText: '5lbs',
              right: Length(2 * Length.ticksPerFoot, unit: Unit.foot),
              rightText: '2ft',
              insideABracket: false,
              editedText: '5lbs',
            ),
          );
          expect(
            bodyOf(bloc.state),
            '5lbs is a weight and 2ft is a length. Press ⌫ to change 5lbs.',
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'when the edited chip is the first value, {A} is the value it is '
        'joined to: 2 Feet + 5 Feet =, 2ft edited into 2lbs, reads "2lbs is a '
        'weight and 5ft is a length. Press ⌫ to change 2lbs." (row 598, '
        'updated 2026-12-11, K12)',
        build: () => bloc,
        act: (bloc) => type(bloc, '2 ft + 5 ft = tap:0 ⌫ lbs'),
        verify: (bloc) {
          expect(bloc.state.tape.editing!.index, 0);
          expect(
            bodyOf(bloc.state),
            '2lbs is a weight and 5ft is a length. Press ⌫ to change 2lbs.',
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'when the edit breaks a later step, the body shows where the number '
        'comes from: 6 Feet × 2 + 3 Feet =, 6ft edited into 6lbs, reads "6lbs '
        '× 2 is 12lbs, a weight. 3ft is a length. Press ⌫ to change 6lbs." '
        '(row 598, updated 2026-12-11, K12)',
        build: () => bloc,
        act: (bloc) => type(bloc, '6 ft × 2 + 3 ft = tap:0 ⌫ lbs'),
        verify: (bloc) {
          expect(
            bloc.state.toast,
            const CalculatorIncompatibleKindsToast(
              left: Weight(1200, unit: Unit.pound),
              leftText: '12lbs',
              right: Length(3 * Length.ticksPerFoot, unit: Unit.foot),
              rightText: '3ft',
              insideABracket: false,
              editedText: '6lbs',
              leftSource: '6lbs × 2',
            ),
          );
          expect(
            bodyOf(bloc.state),
            '6lbs × 2 is 12lbs, a weight. 3ft is a length. Press ⌫ to change '
            '6lbs.',
          );
        },
      );

      for (final (keys, body) in const [
        (
          '6 ft × 2 + 3 ft = tap:1 ⌫ 2 ft',
          '6ft × 2ft is 12ft², an area. 3ft is a length. Press ⌫ to change '
              '2ft.',
        ),
        (
          '6 ft × 2 + 3 ft = tap:2 ⌫ lbs',
          '12ft is a length and 3lbs is a weight. Press ⌫ to change 3lbs.',
        ),
        (
          '6 ft + 2 ft + 3 ft = tap:1 ⌫ lbs',
          '6ft is a length and 2lbs is a weight. Press ⌫ to change 2lbs.',
        ),
        (
          '( 1 ft + 2 ft ( × 2 + 3 ft = tap:1 ⌫ 2 ft',
          '(1ft+2ft) × 2ft is 6ft², an area. 3ft is a length. Press ⌫ to '
              'change 2ft.',
        ),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          '$keys reads "$body": the edited chip in the middle of {A}, the '
          'edited chip as the value joined to a worked-out {A}, the edited '
          'chip as the value joined to a typed first value, and a worked-out '
          '{A} that starts with a closed bracket',
          build: () => bloc,
          act: (bloc) => type(bloc, keys),
          verify: (bloc) => expect(bodyOf(bloc.state), body),
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'a worked-out {A} that starts with a carried Calc writes it without '
        'its 0in part, as every worked-out value is (Q56): 2 Feet + 3 Feet =, '
        '× 2 + 3 Feet =, ×2 edited into ×2ft reads "5ft × 2ft is 10ft², an '
        'area. 3ft is a length. Press ⌫ to change 2ft." (row 598, K12)',
        build: () => bloc,
        act: (bloc) async {
          final told = bloc.stream.firstWhere(
            (state) => state.toast is CalculatorIncompatibleKindsToast,
          );
          type(bloc, '2 ft + 3 ft = × 2 + 3 ft = tap:1 ⌫ 2 ft');
          expect(
            bodyOf(await told),
            '5ft × 2ft is 10ft², an area. 3ft is a length. Press ⌫ to change '
            '2ft.',
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '78 Lbs ÷ 12 Feet =, then tapping 78lbs, ⌫ ⌫ ⌫, 5 and closing the '
        'edit on a step that still fails: the edit lands the error chip '
        'again with no Alert, and no key of the edit raises one',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 lbs ÷ 1 2 ft = tap:0 ⌫ ⌫ ⌫ 5 tap:0'),
        skip: 8,
        expect: () => [
          for (final keys in [
            'tap:0',
            'tap:0 ⌫',
            'tap:0 ⌫ ⌫',
            'tap:0 ⌫ ⌫ ⌫',
            'tap:0 ⌫ ⌫ ⌫ 5',
            'tap:0 ⌫ ⌫ ⌫ 5 tap:0',
          ])
            isA<CalculatorState>()
                .having((state) => state.toast, 'toast after $keys', isNull)
                .having((state) => state.toastsRaised, 'toastsRaised', 1),
        ],
        verify: (bloc) => expect(
          bloc.state.tape.chips.last,
          const ErrorChip(
            CalculationError.dimensionError,
            replacesAResult: true,
          ),
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an edit that fixes the units removes the error chip with no Alert: '
        'tap ÷12ft, ⌫ ⌫ ⌫, 12, Lbs, and tap it again (Section 5.3, "How to '
        'recover")',
        build: () => bloc,
        act: (bloc) =>
            type(bloc, '7 8 lbs ÷ 1 2 ft = tap:1 ⌫ ⌫ ⌫ 1 2 lbs tap:1'),
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(bloc.state.tape.chips.last, isA<ResultChip>());
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a division by zero has its own error: 5 ÷ ( 2 − 2 ) = lands its '
        'error chip with no "Calculation can\'t be processed" Alert, and '
        'neither does ( 1 ÷ 0 then = (Section 5.3, "Division by zero")',
        build: () => bloc,
        act: (bloc) => type(bloc, '5 ÷ ( 2 − 2 ( = C ( 1 ÷ 0 ='),
        verify: (bloc) {
          expect(
            bloc.state.toast,
            isNot(isA<CalculatorIncompatibleKindsToast>()),
          );
          expect(
            bloc.state.refusal,
            isA<TapeBracketFailed>().having(
              (refused) => refused.failure.error,
              'error',
              CalculationError.divisionByZero,
            ),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '5 ÷ ( 2 − 2 ) = lands a Division by zero chip and no Alert of this '
        'kind',
        build: () => bloc,
        act: (bloc) => type(bloc, '5 ÷ ( 2 − 2 ( ='),
        verify: (bloc) {
          expect(bloc.state.tape.chips.last, isA<ErrorChip>());
          expect(
            bloc.state.tape.failedStep,
            isA<ChainFailed>().having(
              (failed) => failed.error,
              'error',
              CalculationError.divisionByZero,
            ),
          );
          expect(
            bloc.state.toast,
            isNot(isA<CalculatorIncompatibleKindsToast>()),
          );
        },
      );
    });
  });
}
