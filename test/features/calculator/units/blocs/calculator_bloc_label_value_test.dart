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
    group('S1b 4/6: the label and the value', () {
      CalculatorState stateOf(String keys, {Tape tape = const Tape()}) =>
          CalculatorState(tape: pressed(keys, tape: tape));

      test(
        'the label names the key, the operator of a chip with no key, or '
        'a bare value, with the reading of a bare number (S134, S42, S95)',
        () {
          expect(stateOf('').displayLabel, isNull);
          expect(
            stateOf('1 2 ft').displayLabel,
            const CalculatorDisplayLabel(),
          );
          expect(
            stateOf('5 ÷ 0 =').displayLabel,
            CalculatorDisplayLabel(keyId: CalculationError.divisionByZero.name),
            reason:
                'the reopened divisor is titled by its error, with no '
                'dots, while the value reads Error (Section 5.3)',
          );
          expect(
            stateOf('5 ÷ 0 = 2').displayLabel,
            const CalculatorDisplayLabel(operator: Operator.divide),
          );
          expect(stateOf('5 ÷ 0 =').valueReadsError, isTrue);
          expect(stateOf('5 ÷ 0 = 2').valueReadsError, isFalse);
          expect(stateOf('7 8 lbs ÷ 1 2 ft =').valueReadsError, isTrue);
          expect(
            stateOf('1 2').displayLabel,
            const CalculatorDisplayLabel(isTyping: true),
          );
          expect(
            stateOf('[Length] 2 2').displayLabel,
            const CalculatorDisplayLabel(keyId: 'Length', isTyping: true),
          );
          expect(
            stateOf('[Length] 2 2 ft').displayLabel,
            const CalculatorDisplayLabel(keyId: 'Length'),
          );
          expect(
            stateOf('5').displayLabel,
            const CalculatorDisplayLabel(isTyping: true),
          );
          expect(
            stateOf('2 + 1 2').displayLabel,
            const CalculatorDisplayLabel(operator: Operator.add),
          );
          expect(
            stateOf('2 × [Width] 1 8').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Width',
              operator: Operator.multiply,
              isTyping: true,
            ),
          );
          expect(
            stateOf('2 × [Pitch] 3 0 .').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Pitch',
              operator: Operator.multiply,
              reading: NumberReading.degrees,
              isTyping: true,
            ),
          );
          expect(
            stateOf('[Slope] 7').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Slope',
              reading: NumberReading.grade,
              isTyping: true,
            ),
          );
          expect(
            stateOf('[Pitch] 8 in').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Pitch',
              reading: NumberReading.risePerFoot,
            ),
          );
          expect(
            stateOf('[Pitch] 3 0').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Pitch',
              reading: NumberReading.degrees,
              isTyping: true,
            ),
          );
          expect(
            stateOf('[Pitch] 6 / 1 2').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Pitch',
              reading: NumberReading.risePerFoot,
              isTyping: true,
            ),
          );
          expect(
            stateOf('[SIN]').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Sine',
              reading: NumberReading.degrees,
              isTyping: true,
            ),
          );
          expect(
            stateOf('[ACOS] 0 . 5').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Arccosine',
              reading: NumberReading.ratio,
              isTyping: true,
            ),
          );
          expect(
            stateOf('3 8 [DMS] 3 0').displayLabel,
            const CalculatorDisplayLabel(
              reading: NumberReading.degreesMinutesSeconds,
              isTyping: true,
            ),
          );
          expect(
            stateOf('[Pitch] 3 8 [DMS] 3 0').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Pitch',
              reading: NumberReading.degreesMinutesSeconds,
              isTyping: true,
            ),
          );
          expect(
            stateOf('[Width]').displayLabel,
            const CalculatorDisplayLabel(keyId: 'Width', isTyping: true),
          );
          expect(
            stateOf('2 ft × 3 =').displayLabel,
            const CalculatorDisplayLabel(keyId: Tape.calcKey),
          );
          expect(
            stateOf('7 8 lbs ÷ 1 2 ft =').displayLabel,
            CalculatorDisplayLabel(keyId: CalculationError.dimensionError.name),
          );
        },
      );

      test('a bracket\'s factor is the icon of the operator that leads it, '
          'and none when the bracket starts the chain', () {
        expect(
          stateOf('2 + ( 3 (').chipsList.last.factor,
          CoreIcons.addOperator,
        );
        expect(
          stateOf('2 − ( 3 (').chipsList.last.factor,
          CoreIcons.subtractOperator,
        );
        expect(
          stateOf('2 × ( 3 (').chipsList.last.factor,
          CoreIcons.multiplyOperator,
        );
        expect(stateOf('2 ÷ ( 3 (').chipsList.last.factor, CoreIcons.divide);
        expect(stateOf('( 3 (').chipsList.last.factor, isNull);
        expect(stateOf('2 + 3').chipsList.last.factor, isNull);
      });

      test('a closed bracket is named by its operator and its inside, and '
          'the value row shows what it is worth (Section 7)', () {
        final closed = stateOf('2 + ( 3 × 4 (');
        expect(
          closed.displayLabel,
          const CalculatorDisplayLabel(
            operator: Operator.add,
            bracketExpression: '3×4',
          ),
        );
        expect(closed.valueText, '12');
        expect([for (final chip in closed.chipsList) chip.value], ['2', '3×4']);

        final first = stateOf('( 3 × 4 (');
        expect(
          first.displayLabel,
          const CalculatorDisplayLabel(bracketExpression: '3×4'),
        );
        expect(first.valueText, '12');

        final tiny = CalculatorState(
          tape: Tape(
            chips: [
              BracketChip(
                inner: [
                  ResultChip(
                    key: Tape.calcKey,
                    value: Length.computed(1e-6, unit: Unit.millimetre),
                  ),
                  const ValueChip(
                    operator: Operator.divide,
                    entry: EntryBuffer([Token(digits: '2')]),
                    isActive: false,
                  ),
                ],
                isOpen: false,
              ),
            ],
          ),
        );
        expect(
          tiny.valueText,
          'Under 0.0001mm',
          reason: 'a step, not an answer',
        );

        final open = stateOf('2 + ( 3 × 4');
        expect(
          open.displayLabel,
          const CalculatorDisplayLabel(operator: Operator.multiply),
        );
        expect(open.valueText, '4');

        final empty = stateOf('2 + (');
        expect(empty.displayLabel, isNull);
        expect(empty.valueText, '');
        expect(
          stateOf('2 + ( 3 ×').displayLabel,
          const CalculatorDisplayLabel(
            operator: Operator.multiply,
            isTyping: true,
          ),
        );
        expect([for (final chip in empty.chipsList) chip.value], ['2', '']);
        expect(empty.chipsList.last.type, CoreCalculatorChipType.bracketOpen);
        expect(empty.chipsList.last.factor, CoreIcons.addOperator);
      });

      test('the value row and the tape write a bare number\'s reading after '
          'it: degrees, a grade, a rise per 12in; a point still open, a '
          'D:M:S spelling and a ratio are left as typed', () {
        expect(stateOf('[Pitch] 3 0').valueText, '30°');
        expect(stateOf('[Pitch] 8 .').valueText, '8.');
        expect(stateOf('[Pitch] 8 . 4 5', tape: metric).valueText, '8.45°');
        expect(stateOf('[Pitch] 8 in').valueText, '8in/12in');
        expect(stateOf('[Pitch] 6 / 1 2').valueText, '6/12');
        expect(
          [
            for (final chip in stateOf('[Pitch] 6 / 1 2 +').chipsList)
              chip.value,
          ],
          ['6in/12in', '+'],
        );
        expect(stateOf('[Pitch] 1 / 4 in').valueText, '1/4in/12in');
        expect(
          [
            for (final chip in stateOf('[Pitch] 1 / 4 in +').chipsList)
              chip.value,
          ],
          ['1/4in/12in', '+'],
        );
        expect(
          stateOf('[Pitch] 6 / 1 2 in').valueText,
          '6in/12in',
          reason:
              'a fraction over 12 closed with Inch is the rise in 12, '
              'never 6/12in/12in (CA-1541)',
        );
        expect(
          [
            for (final chip in stateOf('[Pitch] 6 / 1 2 in +').chipsList)
              chip.value,
          ],
          ['6in/12in', '+'],
        );
        expect(stateOf('[Pitch] 1 8 / 1 2 in').valueText, '18in/12in');
        expect(stateOf('[Pitch] 7 / 1 6 in').valueText, '7/16in/12in');
        expect(
          stateOf('[Pitch] 6 / 1 2 in').displayLabel,
          const CalculatorDisplayLabel(
            keyId: 'Pitch',
            reading: NumberReading.risePerFoot,
          ),
        );
        expect(stateOf('[Slope] 7').valueText, '7%');
        expect(stateOf('[SIN] 3 8 . 3 0').valueText, '38.30°');
        expect(stateOf('[ACOS] 0 . 5').valueText, '0.5');
        expect(stateOf('3 8 [DMS] 3 0').valueText, '38°30\'00"');
        expect(stateOf('[Width] 1 8 ft 8').valueText, '18ft 8');
        expect(stateOf('[Pitch]').valueText, '');
        expect(
          [for (final chip in stateOf('[Pitch] 8 in').chipsList) chip.value],
          ['8in/12in'],
        );
        expect(
          [
            for (final chip in stateOf('3 8 [SIN]').chipsList)
              '${chip.label}${chip.value}',
          ],
          ['Sine38°', 'Sine0.615661'],
        );
      });
    });

    group('CA-1541: a plain Pitch number on an Imperial phone (product '
        'decision of 6 December 2026)', () {
      CalculatorState stateOf(String keys, {Tape tape = const Tape()}) =>
          CalculatorState(tape: pressed(keys, tape: tape));

      String? pillText(CalculatorState state) => switch (state.dependentKeys) {
        [CalculatorReadAsPill(:final sourceText, :final targetText)] =>
          '$sourceText → $targetText',
        _ => null,
      };

      test('1 to 24 reads in/12in on the value row and the tape, under the '
          'label "Pitch · in/12in…"; under 1, over 24 and on a Metric phone '
          'it stays degrees', () {
        for (final (keys, text) in const [
          ('[Pitch] 8', '8in/12in'),
          ('[Pitch] 1', '1in/12in'),
          ('[Pitch] 2 4', '24in/12in'),
          ('[Pitch] 8 . 5', '8.5in/12in'),
          ('[Pitch] 2 5', '25°'),
          ('[Pitch] 0 . 5', '0.5°'),
          ('[Pitch] 0 . 9 9', '0.99°'),
          ('[Pitch] 2 4 . 0 1', '24.01°'),
          ('[Pitch] 8 .', '8.'),
        ]) {
          expect(stateOf(keys).valueText, text, reason: keys);
        }
        expect(stateOf('[Pitch] 8', tape: metric).valueText, '8°');
        expect(
          [for (final chip in stateOf('[Pitch] 8 +').chipsList) chip.value],
          ['8in/12in', '+'],
        );
        expect(
          stateOf('[Pitch] 8').displayLabel,
          const CalculatorDisplayLabel(
            keyId: 'Pitch',
            reading: NumberReading.risePerFoot,
            isTyping: true,
          ),
        );
      });

      test('the pill offers 8°, then 8in/12in; it hides while Run is typed '
          'and shows again on the reopened Pitch chip, with the same text', () {
        expect(pillText(stateOf('[Pitch] 8')), '8in/12in → 8°');
        final picked = stateOf('[Pitch] 8 pill');
        expect(picked.valueText, '8°');
        expect(
          picked.displayLabel,
          const CalculatorDisplayLabel(
            keyId: 'Pitch',
            reading: NumberReading.degrees,
            isTyping: true,
          ),
        );
        expect(pillText(picked), '8° → 8in/12in');
        expect(pillText(stateOf('[Pitch] 8 [Run] 1 1 ft 6 in')), isNull);
        expect(
          pillText(stateOf('[Pitch] 8 [Run] 1 1 ft 6 in tap:0')),
          '8in/12in → 8°',
        );
        expect(
          pillText(stateOf('[Pitch] 8 pill [Run] 1 1 ft 6 in tap:0')),
          '8° → 8in/12in',
        );
        expect(pillText(stateOf('[Pitch] 8', tape: metric)), '8° → 8in/12in');
      });

      test('Pitch 8 with Run 11ft 6in offers Rise and the Diagonal at once, '
          'and so does the reopened chip after "Use 8°"', () {
        final roof = stateOf('[Pitch] 8 [Run] 1 1 ft 6 in');
        expect(
          roof.suggestions.map((suggestion) => suggestion.key),
          containsAll(['Rise', 'Diagonal']),
        );
        final degrees = stateOf('[Pitch] 8 [Run] 1 1 ft 6 in tap:0 pill');
        expect(
          degrees.suggestions.map((suggestion) => suggestion.key),
          containsAll(['Rise', 'Diagonal']),
        );
      });

      void typeRoof(CalculatorBloc bloc) => bloc
        ..add(const CalculatorKeySelected('Pitch'))
        ..add(const CalculatorDigitPressed('8'))
        ..add(const CalculatorKeySelected('Run'))
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorDigitPressed('6'))
        ..add(const CalculatorUnitSelected(Unit.inch));

      blocTest<CalculatorBloc, CalculatorState>(
        'Imperial Pitch 8 + Run 11ft 6in = gives Rise 7ft 8in, which the '
        'Rise answer writes in decimal feet as every Rise answer does today',
        build: () => bloc,
        act: (bloc) {
          typeRoof(bloc);
          bloc.add(const CalculatorEqualsPressed());
        },
        verify: (bloc) {
          expect(bloc.state.labelKeyId, 'Rise');
          expect(bloc.state.valueText, '7.67ft');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'after a tap on the Pitch chip and "Use 8°", = gives the 8° Rise, '
        '1ft 7-3/8in, written 1.62ft',
        build: () => bloc,
        act: (bloc) {
          typeRoof(bloc);
          bloc
            ..add(const CalculatorChipTapped(0))
            ..add(const CalculatorReadAsAccepted())
            ..add(const CalculatorEqualsPressed());
        },
        verify: (bloc) {
          expect(bloc.state.labelKeyId, 'Rise');
          expect(bloc.state.valueText, '1.62ft');
        },
      );

      for (final (unitKey, unit, words) in const [
        ('lbs', Unit.pound, 'Pounds is a weight, not a pitch.'),
        ('kg', Unit.kilogram, 'Kilograms is a weight, not a pitch.'),
        ('ton', Unit.ton, 'Tons is a weight, not a pitch.'),
        ('mton', Unit.metricTon, 'Metric tons is a weight, not a pitch.'),
        ('bf', Unit.boardFoot, 'Board feet is not a pitch.'),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'Pitch 5 then $unitKey is refused, the value stays 5in/12in, and '
          'the Alert says the 5 stays a rise ($words)',
          build: () => bloc,
          act: (bloc) => bloc
            ..add(const CalculatorKeySelected('Pitch'))
            ..add(const CalculatorDigitPressed('5'))
            ..add(CalculatorKeySelected(unitKey)),
          skip: 2,
          expect: () => [
            isA<CalculatorState>()
                .having((s) => s.valueText, 'valueText', '5in/12in')
                .having(
                  (s) => s.refusal,
                  'refusal',
                  const TapeEntryRefused(EntryRefusal.needsLength),
                )
                .having(
                  (s) => s.toast,
                  'toast',
                  CalculatorPitchUnitToast(
                    unit: unit,
                    value: '5',
                    readsRise: true,
                  ),
                )
                .having(
                  (s) => CalculatorLabelFormatter(
                    AppLocalizationsEn(),
                  ).toastBody(s.toast!),
                  'toast body',
                  '5 stays as 5in/12in. $words',
                ),
          ],
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'the Metric switch with Pitch 8 on screen changes nothing: the tape '
        'keeps its system while it holds chips, so 8in/12in stays',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Pitch'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorUnitSystemChanged(UnitSystem.metric)),
        verify: (bloc) {
          expect(
            bloc.state.tape.preferences.system,
            MeasurementSystem.imperial,
          );
          expect(bloc.state.valueText, '8in/12in');
        },
      );
    });
  });
}
