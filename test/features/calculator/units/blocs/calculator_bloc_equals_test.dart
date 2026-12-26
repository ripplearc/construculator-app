import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('S1b 3/6: what = lands and what an accepted chip lands', () {
      CalculatorState stateOf(String keys, {Tape tape = const Tape()}) =>
          CalculatorState(tape: pressed(keys, tape: tape));

      void type(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            'in' => const CalculatorUnitSelected(Unit.inch),
            'yd' => const CalculatorUnitSelected(Unit.yard),
            'm' => const CalculatorKeySelected('m'),
            'bf' => const CalculatorKeySelected('bf'),
            'lbs' => const CalculatorKeySelected('lbs'),
            '/' => const CalculatorFractionPressed(),
            '×' => const CalculatorOperatorPressed(Operator.multiply),
            '÷' => const CalculatorOperatorPressed(Operator.divide),
            '+' => const CalculatorOperatorPressed(Operator.add),
            '=' => const CalculatorEqualsPressed(),
            _ when key.startsWith('[') => CalculatorKeySelected(
              key.substring(1, key.length - 1),
            ),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      for (final (keys, calc) in const [
        ('5 + [SIN] 3 0 =', '5.5'),
        ('2 × [COS] 6 0 =', '1'),
        ('5 + [ATAN] 1 6 ÷ 1 2 =', '58.13°'),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          '= lands the chain a trig chip continues, not the trig answer: '
          '$keys is Calc $calc (term 2.15, rule 4.6)',
          build: () => bloc,
          act: (bloc) => type(bloc, keys),
          skip: keys.split(' ').length - 1,
          expect: () => [tapeState(pressed(keys))],
          verify: (bloc) {
            expect(bloc.state.labelKeyId, Tape.calcKey);
            expect(bloc.state.valueText, calc);
          },
        );
      }

      for (final operator in const ['+', '×']) {
        blocTest<CalculatorBloc, CalculatorState>(
          '= after a trailing $operator is refused with "Type a number '
          'first" / "Type the number after $operator, then press =." and '
          'keeps the operator, in place of landing the leading suggestion '
          'over it (rule 4.12; decision tree rows 108 and 115)',
          build: () => bloc,
          act: (bloc) =>
              type(bloc, '[Length] 2 0 ft [Width] 1 0 ft $operator ='),
          skip: 9,
          expect: () => [
            tapeState(
              pressed('[Length] 2 0 ft [Width] 1 0 ft $operator'),
            ).copyWith(
              refusal: () =>
                  const TapeRefused(TapeRefusal.operatorNeedsANumber),
              toastsRaised: 1,
            ),
          ],
          verify: (bloc) {
            expect(
              bloc.state.toast,
              CalculatorEqualsNeedsANumberToast(operator: operator),
            );
            expect(bloc.state.tape.endsWithOperator, isTrue);
            expect(
              bloc.state.suggestions.first.key,
              DeterministicRules.areaKey,
            );
            expect(
              [for (final chip in bloc.state.chipsList) chip.value],
              ['20ft', '10ft', operator],
            );
          },
        );
      }

      Tape landedOn(Tape tape, int offer) {
        final answer = CalculatorState(tape: tape).suggestions[offer];
        return switch (tape.landAnswer(answer.key!, answer.value)) {
          TapeChanged(:final tape) => tape,
          final other => throw StateError('$other'),
        };
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'the first = lands Area; a second and a third = are refused as the '
        'result already shown, while a tapped chip still lands its answer',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 2 0 ft [Width] 1 0 ft = = =');
          bloc.add(
            CalculatorSuggestionAccepted(
              CalculatorState(
                tape: landedOn(pressed('[Length] 2 0 ft [Width] 1 0 ft'), 0),
              ).suggestions.first,
            ),
          );
        },
        skip: 8,
        expect: () {
          final area = landedOn(pressed('[Length] 2 0 ft [Width] 1 0 ft'), 0);
          // the store's answer for Area 200ft² is queued behind the three
          // keys and arrives once Diagonal is on the display: no longer
          // watched, it is dropped (S2a 2/2)
          return [
            tapeState(area),
            tapeState(area).copyWith(
              refusal: () => const TapeRefused(TapeRefusal.resultAlreadyShown),
            ),
            tapeState(landedOn(area, 0)),
          ];
        },
        verify: (bloc) {
          expect(
            [for (final chip in bloc.state.chipsList) chip.label],
            ['Length', 'Width', 'Area', 'Diagonal'],
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting the acre chip converts the area result in place '
        '(walkthrough 14.5), and the other conversions stay on offer',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '2 0 0 ft × 8 0 ft =');
          bloc.add(
            CalculatorSuggestionAccepted(
              stateOf('2 0 0 ft × 8 0 ft =').conversions.last,
            ),
          );
        },
        skip: 9,
        expect: () => [
          isA<CalculatorState>()
              .having((s) => s.valueText, 'valueText', '0.3673acre')
              .having((s) => s.labelKeyId, 'labelKeyId', Tape.calcKey)
              .having((s) => s.refusal, 'refusal', isNull),
        ],
        verify: (bloc) {
          expect(
            [for (final s in bloc.state.conversions) s.text],
            ['16,000ft²', '1,777.78yd²', '2,304,000in²', '1,486.45m²'],
          );
        },
      );

      for (final (keys, index, chip) in const [
        ('2 yd', 0, '6ft 0in'),
        ('2 6 4 in', 0, '22ft 0in'),
        ('1 m', 0, '3ft 3-3/8in'),
        ('1 m', 1, '39-3/8in'),
        ('[Width] 7 / 1 6 in', 0, '0ft 0-7/16in'),
        ('1 0 bf', 0, '0.83ft³'),
        ('5 0 0 0 lbs', 1, '2.5 ton'),
        ('1 2 ft × 5 ft =', 0, '6.67yd²'),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'accepting the conversion chip "$chip" lands the text the chip '
          'shows: $keys (Section 1.2, walkthrough 14.2; decision tree row '
          '201)',
          build: () => bloc,
          act: (bloc) {
            type(bloc, keys);
            bloc.add(
              CalculatorSuggestionAccepted(stateOf(keys).conversions[index]),
            );
          },
          skip: keys.split(' ').length,
          // a volume on the display is weighed, so the store's answer
          // follows the conversion (E1, the implications rung)
          expect: () => [
            isA<CalculatorState>()
                .having((s) => s.valueText, 'valueText', chip)
                .having((s) => s.refusal, 'refusal', isNull),
            if (chip.endsWith('³'))
              isA<CalculatorState>()
                  .having((s) => s.valueText, 'valueText', chip)
                  .having((s) => s.stores.densities, 'densities', isNotEmpty),
          ],
          verify: (bloc) => expect(stateOf(keys).conversions[index].text, chip),
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'a strip chip tapped while an operator waits for its number is '
        'refused as = is with "Type a number first" / "Type the number after '
        '×, or press ⌫.", and the operator and the chip stay (walkthrough '
        '21.3; Section 5.1; CA-1515)',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 1 2 ft [Width] 1 0 ft ×');
          bloc.add(
            CalculatorSuggestionAccepted(
              stateOf('[Length] 1 2 ft [Width] 1 0 ft').suggestions.first,
            ),
          );
        },
        skip: 9,
        expect: () => [
          tapeState(pressed('[Length] 1 2 ft [Width] 1 0 ft ×')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.answerNeedsANumber),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['12ft', '10ft', '×'],
          );
          expect(
            bloc.state.toast,
            const CalculatorTypeANumberFirstToast(operator: '×'),
          );
          expect(
            bloc.state.suggestions.first.key,
            DeterministicRules.areaKey,
            reason: 'the strip still offers Area for the next tap',
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a strip chip tapped twice while × waits is refused twice over, '
        '"Type a number first" each time, and the chips still end with × '
        '(rule 4.12; CA-1515)',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 1 2 ft [Width] 1 0 ft ×');
          final area = stateOf(
            '[Length] 1 2 ft [Width] 1 0 ft',
          ).suggestions.first;
          bloc.add(CalculatorSuggestionAccepted(area));
          bloc.add(CalculatorSuggestionAccepted(area));
        },
        skip: 9,
        expect: () => [
          tapeState(pressed('[Length] 1 2 ft [Width] 1 0 ft ×')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.answerNeedsANumber),
            toastsRaised: 1,
          ),
          tapeState(pressed('[Length] 1 2 ft [Width] 1 0 ft ×')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.answerNeedsANumber),
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) {
          expect(
            bloc.state.toast,
            const CalculatorTypeANumberFirstToast(operator: '×'),
          );
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['12ft', '10ft', '×'],
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ right after "Type a number first" removes the waiting × and '
        'closes the Alert (CA-1515)',
        build: () => bloc,
        seed: () => tapeState(pressed('[Length] 1 2 ft [Width] 1 0 ft ×')),
        act: (bloc) => bloc
          ..add(
            CalculatorSuggestionAccepted(
              stateOf('[Length] 1 2 ft [Width] 1 0 ft').suggestions.first,
            ),
          )
          ..add(const CalculatorControlActioned(ControlAction.delete)),
        expect: () => [
          tapeState(pressed('[Length] 1 2 ft [Width] 1 0 ft ×')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.answerNeedsANumber),
            toastsRaised: 1,
          ),
          tapeState(
            pressed('[Length] 1 2 ft [Width] 1 0 ft × ⌫'),
          ).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['12ft', '10ft'],
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a strip chip tapped while a reopened chip is emptied says "Finish '
        'this value first", not "Type a number first": the edit is refused '
        'before the waiting operator is (Section 5.5; CA-1515)',
        build: () => bloc,
        seed: () =>
            tapeState(pressed('[Length] 1 2 ft [Width] 1 0 ft × 2 = tap:2 ⌫')),
        act: (bloc) => bloc.add(
          CalculatorSuggestionAccepted(
            stateOf('[Length] 1 2 ft [Width] 1 0 ft × 2 = tap:2 ⌫').suggestions
                .firstWhere((chip) => chip.key == DeterministicRules.areaKey),
          ),
        ),
        expect: () => [
          tapeState(
            pressed('[Length] 1 2 ft [Width] 1 0 ft × 2 = tap:2 ⌫'),
          ).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, isA<CalculatorFinishValueToast>());
          expect(bloc.state.tape.editing, isNotNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '= inside a bracket on a waiting × is refused with "Type a number '
        'first" / "Type the number after ×, then press =.", and the bracket '
        'and the × stay ( ( 12 × =; decision tree row 108)',
        build: () => bloc,
        seed: () => tapeState(pressed('( 1 2 ×')),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        expect: () => [
          tapeState(pressed('( 1 2 ×')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.operatorNeedsANumber),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(
            bloc.state.toast,
            const CalculatorEqualsNeedsANumberToast(operator: '×'),
          );
          expect(bloc.state.tape.openBracket, isNotNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the bracket key on a waiting × is refused with "Type a number '
        'first" / "Type the number after ×, then press ( ).", and the '
        'bracket stays open (decision tree row 154; Section 7)',
        build: () => bloc,
        seed: () => tapeState(pressed('2 + ( 3 ×')),
        act: (bloc) =>
            bloc.add(const CalculatorControlActioned(ControlAction.paren)),
        expect: () => [
          tapeState(pressed('2 + ( 3 ×')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.bracketNeedsANumber),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(
            bloc.state.toast,
            const CalculatorBracketNeedsANumberToast(operator: '×'),
          );
          expect(bloc.state.tape.openBracket, isNotNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a strip chip tapped while ÷ waits for its divisor is refused with '
        '"Type a number first" / "Type the number after ÷, or press ⌫.", '
        'naming ÷, not with the divisor Alert, and the ÷ stays (CA-1515)',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 1 2 ft [Width] 1 0 ft ÷');
          bloc.add(
            CalculatorSuggestionAccepted(
              stateOf('[Length] 1 2 ft [Width] 1 0 ft').suggestions.first,
            ),
          );
        },
        skip: 9,
        expect: () => [
          tapeState(pressed('[Length] 1 2 ft [Width] 1 0 ft ÷')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.answerNeedsANumber),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(
            bloc.state.toast,
            const CalculatorTypeANumberFirstToast(operator: '÷'),
          );
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['12ft', '10ft', '÷'],
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the number typed after the refused tap takes the operator, and the '
        'leading strip chip, the running total, then lands as it does today '
        '(CA-1515)',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 1 2 ft [Width] 1 0 ft ×');
          bloc.add(
            CalculatorSuggestionAccepted(
              stateOf('[Length] 1 2 ft [Width] 1 0 ft').suggestions.first,
            ),
          );
          bloc.add(const CalculatorDigitPressed('2'));
          bloc.add(
            CalculatorSuggestionAccepted(
              stateOf('[Length] 1 2 ft [Width] 1 0 ft × 2').suggestions.first,
            ),
          );
        },
        skip: 11,
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(bloc.state.refusal, isNull);
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['12ft', '10ft', '×2', '20ft 0in'],
          );
          expect(bloc.state.tape.chips.last, isA<ResultChip>());
        },
      );
    });
  });
}
