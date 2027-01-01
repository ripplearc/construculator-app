import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/calculator_bloc_test_setup.dart' show GatedHistory;
import '../../utils/calculator_test_harness.dart';

void main() {
  final labels = CalculatorLabelFormatter(AppLocalizationsEn());

  Tape pressed(String keys) {
    var tape = const Tape();
    for (final key in keys.split(' ')) {
      final outcome = switch (key) {
        'ft' => tape.pressUnit(Unit.foot),
        'in' => tape.pressUnit(Unit.inch),
        '/' => tape.typeFraction(),
        '×' => tape.pressOperator(Operator.multiply),
        '+' => tape.pressOperator(Operator.add),
        '−' => tape.pressOperator(Operator.subtract),
        '(' => tape.pressBracket(),
        '[SIN]' => tape.pressTrigKey(TrigFunction.sine),
        _ when key.startsWith('[') => tape.pressFunctionKey(
          key.substring(1, key.length - 1),
        ),
        _ => tape.typeDigit(key),
      };
      if (outcome case TapeChanged(tape: final next)) {
        tape = next;
      } else {
        fail('$key in "$keys" was refused: $outcome');
      }
    }
    return tape;
  }

  CalculatorEvent eventOf(String key) => switch (key) {
    'ft' => const CalculatorUnitSelected(Unit.foot),
    'in' => const CalculatorUnitSelected(Unit.inch),
    '/' => const CalculatorFractionPressed(),
    '+' => const CalculatorOperatorPressed(Operator.add),
    '%' => const CalculatorPercentPressed(),
    '=' => const CalculatorEqualsPressed(),
    '(' => const CalculatorControlActioned(ControlAction.paren),
    '⌫' => const CalculatorControlActioned(ControlAction.delete),
    _ when key.startsWith('[') => CalculatorKeySelected(
      key.substring(1, key.length - 1),
    ),
    _ => CalculatorDigitPressed(key),
  };

  group(
    'CA-1236 2/2: a key refused for the limit says why (Sections 5.1 '
    'and 5.3; decision tree rows 46, 70, 74, 132, 149, 178, 616, 734, 742)',
    () {
      const tooLarge = (
        'Too large',
        'A number cannot be above 19,999,999.99. Press ⌫ to change a number, '
            'or C to start again.',
      );
      const bracketTooLarge = (
        'Over 19,999,999.99',
        'Press ⌫ to change the numbers in the bracket.',
      );
      const bracketBelow = (
        'Below -19,999,999.99',
        'Press ⌫ to change the numbers in the bracket.',
      );
      const overLimit = '( 9 9 9 9 9 9 9 × 9 9 9 9 9 9 9';
      const belowLimit = '( 0 − 9 9 9 9 9 9 9 × 9 9 9 9 9 9 9';

      final cases = <(String, String), (String, String)>{
        ('1 9 9 9 9 9 9 9', '9'): tooLarge,
        ('5 0 0 0 0 0 0', '0'): tooLarge,
        ('[SIN] 1 9 9 9 9 9 9 9', '9'): tooLarge,
        ('1 / 9 9 9 9 9 9 9', '9'): tooLarge,
        ('1 5 0 0 0 0 0 0 ft', 'in'): tooLarge,
        ('1 9 9 9 9 9 9 9 ft 1 2', 'in'): tooLarge,
        ('( 1 9 9 9 9 9 9 9', '9'): tooLarge,
        ('1 . 1 2 3 4 5 6 7 8 9 0 1 2 3 4', '5'): (
          'A number can have up to 15 digits',
          'Press an operator or a unit key, or ⌫ to change the number.',
        ),
        ('[Length] 9 9 9 9 9 9 9 ft [Width] 9 9 9 9 9 9 9 ft', '[Drywal]'):
            tooLarge,
        (overLimit, '('): bracketTooLarge,
        (overLimit, '='): bracketTooLarge,
        ('$overLimit (', '5'): bracketTooLarge,
        ('$overLimit (', '/'): bracketTooLarge,
        ('$overLimit (', 'ft'): bracketTooLarge,
        ('$overLimit (', '+'): bracketTooLarge,
        ('$overLimit (', '='): bracketTooLarge,
        ('$overLimit (', '('): bracketTooLarge,
        for (final (key, name) in [
          ('[SIN]', 'SIN'),
          ('[DMS]', 'D:M:S'),
          ('[Length]', 'Length'),
        ])
          for (final keys in [overLimit, '$overLimit (', '$overLimit +'])
            (keys, key): (
              'Last $name press did nothing',
              'The bracket is over 19,999,999.99. Press ⌫ to change the '
                  'numbers in it.',
            ),
        ('$overLimit +', '('): bracketTooLarge,
        ('$overLimit +', '='): bracketTooLarge,
        (belowLimit, '('): bracketBelow,
        (belowLimit, '='): bracketBelow,
        ('$belowLimit +', '('): bracketBelow,
        ('$belowLimit +', '='): bracketBelow,
        for (final key in ['5', '.', '/', '%', 'ft', '+', '=', '('])
          ('$belowLimit (', key): bracketBelow,
        for (final (key, name) in [
          ('[SIN]', 'SIN'),
          ('[DMS]', 'D:M:S'),
          ('[Length]', 'Length'),
        ])
          for (final keys in [belowLimit, '$belowLimit (', '$belowLimit +'])
            (keys, key): (
              'Last $name press did nothing',
              'The bracket is below -19,999,999.99. Press ⌫ to change the '
                  'numbers in it.',
            ),
      };
      for (final MapEntry(key: (keys, key), value: (title, body))
          in cases.entries) {
        blocTest<CalculatorBloc, CalculatorState>(
          '$keys then $key reads "$title"',
          build: calculatorBlocForTests,
          seed: () => CalculatorState(tape: pressed(keys)),
          act: (bloc) => bloc.add(eventOf(key)),
          verify: (bloc) {
            final toast = bloc.state.toast!;
            expect(labels.toastTitle(toast), title);
            expect(labels.toastBody(toast), body);
            expect(bloc.state.toastsRaised, 1);
          },
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'a bracket reopened before other chips that holds a Too large chip '
        'has an empty label and value, not the number after it',
        build: calculatorBlocForTests,
        seed: () => CalculatorState(tape: pressed('( 9 9 9 9 9 9 9 × 2 ( + 5')),
        act: (bloc) {
          bloc.add(const CalculatorChipTapped(0));
          ['0', '0', '0', '0', '0', '0', '('].map(eventOf).forEach(bloc.add);
        },
        verify: (bloc) {
          final state = bloc.state;
          final inside = state.tape.openBracket!.inner;
          expect(inside.last, const ErrorChip(CalculationError.outOfRange));
          expect(state.tape.chips, hasLength(2));
          expect(state.valueText, isEmpty);
          expect(state.displayLabel, isNull);
          expect(state.labelKeyId, isNull);
          expect(state.valueReadsError, isFalse);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the refused digit leaves the number as typed, the same digit again '
        'raises the Alert again, and ⌫ closes it',
        build: calculatorBlocForTests,
        seed: () => CalculatorState(tape: pressed('1 9 9 9 9 9 9 9')),
        act: (bloc) => ['9', '9', '⌫'].map(eventOf).forEach(bloc.add),
        expect: () => [
          for (final raised in [1, 2])
            CalculatorState(
              tape: pressed('1 9 9 9 9 9 9 9'),
              refusal: const TapeEntryRefused(EntryRefusal.tooLarge),
              toastsRaised: raised,
            ),
          CalculatorState(tape: pressed('1 9 9 9 9 9 9'), toastsRaised: 2),
        ],
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      // leaving banks the open tape: this history does not report the bank as
      // one more state
      CalculatorBloc blocOverAQuietHistory() =>
          // ignore: no_direct_instantiation
          calculatorBlocForTests(history: GatedHistory());

      blocTest<CalculatorBloc, CalculatorState>(
        'a key named by one Alert is not named by the next one: SIN, then a '
        'digit, in a bracket over the limit',
        build: blocOverAQuietHistory,
        seed: () => CalculatorState(tape: pressed('$overLimit (')),
        act: (bloc) => ['[SIN]', '5'].map(eventOf).forEach(bloc.add),
        expect: () => [
          for (final (raised, key) in [(1, 'SIN'), (2, null)])
            CalculatorState(
              tape: pressed('$overLimit ('),
              refusal: const TapeRefused(TapeRefusal.bracketHoldsTooLarge),
              refusedKey: key,
              toastsRaised: raised,
            ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a key refused for another reason is not remembered: SIN in a bracket '
        'within the limit',
        build: calculatorBlocForTests,
        seed: () => CalculatorState(tape: pressed('( 5')),
        act: (bloc) => bloc.add(eventOf('[SIN]')),
        verify: (bloc) {
          expect(
            bloc.state.refusal,
            const TapeRefused(TapeRefusal.bracketsHoldPlainArithmetic),
          );
          expect(bloc.state.refusedKey, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '✕ after a named key forgets the key with the refusal',
        build: blocOverAQuietHistory,
        seed: () => CalculatorState(tape: pressed('$overLimit (')),
        act: (bloc) => bloc
          ..add(eventOf('[SIN]'))
          ..add(const CalculatorCloseRequested()),
        skip: 1,
        expect: () => [
          CalculatorState(
            tape: pressed('$overLimit ('),
            closesCalculator: true,
            toastsRaised: 1,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'after ⌫ removes the Too large chip the Alert is gone and no key is '
        'remembered',
        build: blocOverAQuietHistory,
        seed: () => CalculatorState(tape: pressed('$overLimit (')),
        act: (bloc) => ['[SIN]', '⌫'].map(eventOf).forEach(bloc.add),
        skip: 1,
        expect: () => [
          CalculatorState(tape: pressed(overLimit), toastsRaised: 1),
        ],
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );
    },
  );
}
