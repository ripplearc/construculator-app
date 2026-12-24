import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('S1b 2/4: the strip and the equals key', () {
      List<String> row1(CalculatorState state) => [
        for (final suggestion in state.suggestions)
          '${suggestion.key}: ${suggestion.text}',
      ];

      List<String> row2(CalculatorState state) => [
        for (final suggestion in state.conversions) suggestion.text,
      ];

      CalculatorSuggestion leadingOf(String keys) =>
          CalculatorState(tape: pressed(keys)).suggestions.first;

      CalculatorSuggestion conversionOf(String keys, {int index = 0}) =>
          CalculatorState(tape: pressed(keys)).conversions[index];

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
            '=' => const CalculatorEqualsPressed(),
            '(' => const CalculatorControlActioned(ControlAction.paren),
            '/' => const CalculatorFractionPressed(),
            _ when key.startsWith('[') => CalculatorKeySelected(
              key.substring(1, key.length - 1),
            ),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'two named sides earn the rectangle answers on row 1, the value on '
        'screen its conversions on row 2, and the equals key reads Area (S01)',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Length] 2 2 ft [Width] 1 8 ft 8 in'),
        skip: 9,
        expect: () => [
          tapeState(pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in')),
        ],
        verify: (bloc) {
          expect(row1(bloc.state), [
            'Area: 410.67ft²',
            'Diagonal: 28.85ft',
            'Perimeter: 81.33ft',
          ]);
          expect(row2(bloc.state), ['224in', '5.69m']);
          expect([
            for (final s in bloc.state.suggestions) s.kind,
          ], everyElement(CalculatorSuggestionKind.answer));
          expect([
            for (final s in bloc.state.conversions) s.kind,
          ], everyElement(CalculatorSuggestionKind.conversion));
          expect(bloc.state.equalsKeyId, DeterministicRules.areaKey);
        },
      );

      test('Rise and Run earn the three pitch spellings first, and a landed '
          'spelling leaves the row (S08)', () {
        final offered = CalculatorState(
          tape: pressed('[Rise] 6 ft [Run] 1 2 ft'),
        );
        expect(row1(offered), [
          'Pitch-rise per 12in run: 6in/12in',
          'Pitch-degrees: 26.57°',
          'Pitch-grade: 50%',
          'Diagonal: 13.42ft',
          'Arc angle: 180.00°',
          'Arc radius: 6ft',
          'Arc length: 18.85ft',
        ]);
        expect(offered.equalsKeyId, DeterministicRules.pitchRiseKey);
        final landed = CalculatorState(
          tape: pressed('[Rise] 6 ft [Run] 1 2 ft [Pitch]'),
        );
        expect(row1(landed), [
          'Pitch-degrees: 26.57°',
          'Pitch-grade: 50%',
          'Diagonal: 13.42ft',
          'Arc angle: 180.00°',
          'Arc radius: 6ft',
          'Arc length: 18.85ft',
        ]);
        expect(row2(landed), isEmpty);
      });

      test('row 2 offers no D:M:S under a pitch answer, which is not a pitch '
          'reading, while another angle answer still offers it', () {
        final degrees = CalculatorState(
          tape: pressed('[Rise] 6 ft [Run] 1 2 ft [Pitch] [Pitch]'),
        );
        expect(degrees.valueText, '26.57°');
        expect(row2(degrees), isEmpty);
        expect(row2(CalculatorState(tape: pressed('1 2 ÷ 2 3 [ATAN]'))), [
          '27°33\'10"',
        ]);
      });

      test('row 2 offers no lengths for a number typed under Pitch in inches, '
          'which is a rise per 12in, while a length under another key still '
          'converts', () {
        for (final keys in ['[Pitch] 8 in', '[Pitch] 0 in']) {
          expect(row2(CalculatorState(tape: pressed(keys))), isEmpty);
        }
        expect(row2(CalculatorState(tape: pressed('[Rise] 8 in'))), isNotEmpty);
      });

      test('a suggestion equals another with the same key, value, kind and '
          'text, so the same strip twice is one state, and differs when any '
          'of them differs', () {
        const sides = '[Length] 2 0 ft [Width] 1 0 ft';
        final area = CalculatorState(tape: pressed(sides)).suggestions.first;
        final again = CalculatorState(tape: pressed(sides)).suggestions.first;
        expect(identical(area, again), isFalse);
        expect(area, again);
        expect(
          area,
          isNot(
            CalculatorSuggestion(
              key: area.key,
              value: area.value,
              kind: CalculatorSuggestionKind.conversion,
              text: area.text,
            ),
          ),
        );
        expect(
          area,
          isNot(
            CalculatorSuggestion(
              key: Tape.calcKey,
              value: area.value,
              kind: area.kind,
              text: area.text,
            ),
          ),
        );
      });

      test('a division by zero silences the strip while it is typed, after '
          'the = that lands its error chip, and until the divisor is retyped '
          '(doc line 771)', () {
        const sides = '[Length] 2 2 ft [Width] 1 8 ft 8 in';
        final typed = CalculatorState(tape: pressed('$sides ÷ 0'));
        expect(row1(typed), isEmpty);
        expect(row2(typed), isEmpty);
        expect(typed.equalsKeyId, isNull);
        final landed = CalculatorState(tape: pressed('$sides ÷ 0 ='));
        expect(landed.tape.endsWithError, isFalse);
        expect(row1(landed), isEmpty);
        expect(row2(landed), isEmpty);
        expect(landed.equalsKeyId, isNull);
        final retyped = CalculatorState(tape: pressed('$sides ÷ 0 = 2'));
        expect(row1(retyped), ['Calc: 9ft 4in']);
        expect(retyped.equalsKeyId, Tape.calcKey);
      });

      test('the equals key names only an answer = lands: after a result or '
          'with an operator waiting for its number it reads =, though the '
          'strip still offers answers (term 2.15, Section 1.2)', () {
        const sides = '[Length] 2 0 ft [Width] 1 0 ft';
        final offered = CalculatorState(tape: pressed(sides));
        final CalculatorSuggestion(:value) = offered.suggestions.first;
        expect(offered.equalsLands, offered.suggestions.first);
        expect(offered.equalsKeyId, DeterministicRules.areaKey);
        final landed = pressed(
          sides,
        ).landAnswer(DeterministicRules.areaKey, value);
        for (final state in [
          CalculatorState(tape: (landed as TapeChanged).tape),
          CalculatorState(tape: pressed('$sides +')),
        ]) {
          expect(state.suggestions, isNotEmpty);
          expect(state.equalsLands, isNull);
          expect(state.equalsKeyId, isNull);
        }
      });

      test('after a result, = lands no rule answer the named values earned '
          'before it: Length 12 ft Width 10 ft, Area, 5 ft reads = and lands '
          'nothing, while a running total or a trig answer after the result '
          'still lands (term 2.15)', () {
        const sides = '[Length] 1 2 ft [Width] 1 0 ft';
        final area = CalculatorState(tape: pressed(sides)).suggestions.first;
        final landed =
            pressed(sides).landAnswer(DeterministicRules.areaKey, area.value)
                as TapeChanged;
        final typed = CalculatorState(tape: pressed('5 ft', tape: landed.tape));
        expect(
          typed.suggestions.map((suggestion) => suggestion.key),
          contains(DeterministicRules.diagonalKey),
        );
        expect(typed.equalsLands, isNull);
        expect(typed.equalsKeyId, isNull);
        final continued = CalculatorState(
          tape: pressed('× 2', tape: landed.tape),
        );
        expect(
          continued.equalsLands,
          isA<CalculatorSuggestion>().having(
            (suggestion) => suggestion.text,
            'text',
            '240ft²',
          ),
        );
        final sine = CalculatorState(
          tape: pressed('[SIN] 3 0', tape: landed.tape),
        );
        expect(
          sine.equalsLands,
          isA<CalculatorSuggestion>().having(
            (suggestion) => suggestion.key,
            'key',
            TrigFunction.sine.key,
          ),
        );
      });

      test('an error chip that ends the chain hides the rule answers the '
          'named values would earn, and a result after it starts a chain '
          'that is offered again', () {
        final error = CalculatorState(
          tape: pressed('[Length] 2 2 ft [Width] 1 8 ft + 7 8 lbs ='),
        );
        expect(error.tape.endsWithError, isTrue);
        expect(row1(error), isEmpty);
        expect(row2(error), isEmpty);
        expect(error.equalsKeyId, isNull);
        expect(row1(CalculatorState(tape: pressed('5 ÷ 0 = 2 = + 1'))), [
          'Calc: 3.5',
        ]);
      });

      test('a new value typed after an error chip brings the strip back: the '
          'silence reaches back only to the chip that starts the chain, '
          'never past a chip with no operator', () {
        final bare = CalculatorState(tape: pressed('7 8 lbs ÷ 1 2 ft = 3 ft'));
        expect(row2(bare), ['36in', '1yd', '0.91m']);
        expect(bare.equalsKeyId, isNull);
        final named = CalculatorState(
          tape: pressed('[Length] 2 2 ft [Width] 1 8 ft + 7 8 lbs = 3 ft'),
        );
        expect(row2(named), ['36in', '1yd', '0.91m']);
        expect(
          row1(named),
          isNot(isEmpty),
          reason: 'the named values before the error keep their answers',
        );
      });

      test('an open bracket after named values keeps the strip empty, with '
          'nothing on the equals key, until it closes (Section 7)', () {
        final open = CalculatorState(
          tape: pressed('[Length] 2 2 ft [Width] 1 8 ft + ( 2'),
        );
        expect(row1(open), isEmpty);
        expect(row2(open), isEmpty);
        expect(open.equalsKeyId, isNull);
        final closed = CalculatorState(
          tape: pressed('[Length] 2 2 ft [Width] 1 8 ft + ( 2 ft ('),
        );
        expect(row1(closed), isNot(isEmpty));
        expect(closed.equalsKeyId, isNotNull);
      });

      test('a trig chip that continues a chain follows Calc, so = lands the '
          'chain; one that stands alone or builds its own ratio leads '
          '(term 2.15, rule 4.6, walkthrough 23.3)', () {
        final product = CalculatorState(tape: pressed('5 × [SIN] 3 0'));
        expect(row1(product), ['Calc: 2.5', 'Sine: 0.5']);
        expect(product.equalsKeyId, Tape.calcKey);
        final sum = CalculatorState(tape: pressed('5 + [SIN] 3 0'));
        expect(row1(sum), ['Calc: 5.5', 'Sine: 0.5']);
        expect(sum.equalsKeyId, Tape.calcKey);
        final reach = CalculatorState(tape: pressed('5 + [ATAN] 1 6 ÷ 1 2'));
        expect(row1(reach), ['Calc: 58.13°', 'Arctangent(16 ÷ 12): 53.13°']);
        expect(reach.equalsKeyId, Tape.calcKey);
        final alone = CalculatorState(tape: pressed('[ATAN] 1 6 ÷ 1 2'));
        expect(row1(alone), ['Arctangent(16 ÷ 12): 53.13°', 'Calc: 1.33']);
        expect(alone.equalsKeyId, 'Arctangent(16 ÷ 12)');
        final typed = CalculatorState(tape: pressed('[SIN] 3 0'));
        expect(row1(typed), ['Sine: 0.5']);
        expect(typed.equalsKeyId, 'Sine');
      });

      test('a bracket that continues a chain from a result offers Calc with '
          'Ans on the equals key (doc line 1011)', () {
        final group = CalculatorState(
          tape: pressed('3 6 ft ÷ 1 2 ft = × ( 4 + 1 ('),
        );
        expect(row1(group), ['Calc: 15']);
        expect(group.equalsKeyId, CalculatorState.ansKey);
        final open = CalculatorState(tape: pressed('3 6 ft ÷ 1 2 ft = × ( 4'));
        expect(row1(open), isEmpty);
        expect(open.equalsKeyId, isNull);
      });

      test('row 2 holds the value on screen in its other units: a typed '
          'length, a result, an angle answer (S03, S16)', () {
        final typed = CalculatorState(tape: pressed('[Length] 2 2 ft'));
        expect(row1(typed), isEmpty);
        expect(typed.equalsKeyId, isNull);
        expect(row2(typed), ['264in', '7.33yd', '6.71m']);
        expect(row2(CalculatorState(tape: pressed('[Length] 2 2 ft in'))), [
          '22ft 0in',
          '6,705.6mm',
        ]);
        expect(row2(CalculatorState(tape: pressed('1 2 ft × 5 ft ='))), [
          '6.67yd²',
          '8,640in²',
          '5.57m²',
        ]);
        expect(row2(CalculatorState(tape: pressed('1 2 ÷ 2 3 [ATAN]'))), [
          '27°33\'10"',
        ]);
        expect([
          for (final s in typed.conversions) s.kind,
        ], everyElement(CalculatorSuggestionKind.conversion));
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'an operator with values on both sides offers Calc, the equals key '
        'reads Calc, and = lands it (S14)',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 × 5 6 ft ='),
        skip: 5,
        expect: () => [
          tapeState(pressed('7 8 × 5 6 ft')),
          tapeState(pressed('7 8 × 5 6 ft =')),
        ],
        verify: (bloc) {
          final before = CalculatorState(tape: pressed('7 8 × 5 6 ft'));
          expect(row1(before), ['Calc: 4,368ft 0in']);
          expect(
            before.suggestions.single.kind,
            CalculatorSuggestionKind.runningTotal,
          );
          expect(before.equalsKeyId, Tape.calcKey);
          expect(row2(before), ['672in', '18.67yd', '17.07m']);
          expect(bloc.state.valueText, '4,368ft 0in');
          expect(row1(bloc.state), isEmpty);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a chain continuing from a result relabels the equals key Ans while '
        'the strip still says Calc (S22; rule 4.9)',
        build: () => bloc,
        act: (bloc) => type(bloc, '3 6 ft ÷ 1 2 ft = × 4'),
        skip: 9,
        expect: () => [
          tapeState(carriedForward('3 6 ft ÷ 1 2 ft =', '× 4')),
          tapeState(carriedForward('3 6 ft ÷ 1 2 ft =', '× 4')).copyWith(
            bankedTape: () => pressed('3 6 ft ÷ 1 2 ft ='),
            bankedSessionId: () => 'session-1',
            bankedCarriedForward: true,
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(row1(bloc.state), ['Calc: 12']);
          expect(bloc.state.equalsKeyId, CalculatorState.ansKey);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a chain started afresh after a result reads Calc again, not Ans',
        build: () => bloc,
        act: (bloc) => type(bloc, '3 6 ft ÷ 1 2 ft = [Length] 2 ft × 4'),
        skip: 12,
        expect: () => [
          tapeState(pressed('[Length] 2 ft × 4')),
          tapeState(pressed('[Length] 2 ft × 4')).copyWith(
            bankedTape: () => pressed('3 6 ft ÷ 1 2 ft ='),
            bankedSessionId: () => 'session-1',
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(row1(bloc.state), ['Calc: 8ft 0in']);
          expect(bloc.state.equalsKeyId, Tape.calcKey);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a pending trig chip leads the row with its answer and the ratio it '
        'builds across ÷ keeps the Calc beside it (S111)',
        build: () => bloc,
        act: (bloc) => type(bloc, '[ATAN] 1 6 ÷ 1 2'),
        skip: 5,
        expect: () => [tapeState(pressed('[ATAN] 1 6 ÷ 1 2'))],
        verify: (bloc) {
          expect(row1(bloc.state), [
            'Arctangent(16 ÷ 12): 53.13°',
            'Calc: 1.33',
          ]);
          expect(bloc.state.equalsKeyId, 'Arctangent(16 ÷ 12)');
          expect(row2(bloc.state), isEmpty);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the strip is empty while a bracket is open and offers the whole '
        'chain\'s Calc once it closes (S128)',
        build: () => bloc,
        act: (bloc) => type(bloc, '2 + ( 3 × 4 ('),
        skip: 5,
        expect: () => [
          tapeState(pressed('2 + ( 3 × 4')),
          tapeState(pressed('2 + ( 3 × 4 (')),
        ],
        verify: (bloc) {
          final open = CalculatorState(tape: pressed('2 + ( 3 × 4'));
          expect(open.suggestions, isEmpty);
          expect(open.conversions, isEmpty);
          expect(open.equalsKeyId, isNull);
          expect(row1(bloc.state), ['Calc: 14']);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'after an error chip both rows stay empty on purpose',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 lbs ÷ 1 2 ft ='),
        skip: 7,
        expect: () => [
          tapeState(
            pressed('7 8 lbs ÷ 1 2 ft ='),
          ).copyWith(toastsRaised: 1, landedAnError: true),
        ],
        verify: (bloc) {
          expect(bloc.state.suggestions, isEmpty);
          expect(bloc.state.conversions, isEmpty);
          expect(bloc.state.equalsKeyId, isNull);
        },
      );

      test('a typed angle, a bare number and a weight read as the doc says: '
          'no conversions for the first two, weights for the third', () {
        expect(
          row2(CalculatorState(tape: pressed('[Pitch] 8 . 4 5'))),
          isEmpty,
        );
        expect(row2(CalculatorState(tape: pressed('7 8'))), isEmpty);
        expect(row2(CalculatorState(tape: pressed('7 8 lbs'))), [
          '35.38kg',
          '0.039 ton',
        ]);
        expect(
          row2(
            CalculatorState(tape: pressed('[Length] 2 2 ft [Width] 1 8 ft 8')),
          ),
          isEmpty,
          reason: 'an unfinished compound has no value to convert yet',
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting Area lands it as a result chip; the other answers stay on '
        'offer and the result\'s conversions take row 2',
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
          ..add(const CalculatorUnitSelected(Unit.inch))
          ..add(
            CalculatorSuggestionAccepted(
              leadingOf('[Length] 2 2 ft [Width] 1 8 ft 8 in'),
            ),
          ),
        skip: 10,
        expect: () {
          final landed = tapeState(
            pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in').append(
              ResultChip(
                key: DeterministicRules.areaKey,
                value: leadingOf('[Length] 2 2 ft [Width] 1 8 ft 8 in').value,
              ),
            ),
          );
          // the store's answer for the new area follows the key (S2a 2/2)
          return [landed, landed.copyWith(stores: storesOf(landed))];
        },
        verify: (bloc) {
          expect(
            [
              for (final chip in bloc.state.chipsList)
                '${chip.label}${chip.value}',
            ],
            ['Length22ft', 'Width18ft 8in', 'Area410.67ft²'],
          );
          expect(bloc.state.labelKeyId, DeterministicRules.areaKey);
          expect(bloc.state.valueText, '410.67ft²');
          expect(row1(bloc.state), [
            'Drywall: 12.83',
            'Drywall: 11.41',
            'Drywall: 10.27',
            'Diagonal: 28.85ft',
            'Perimeter: 81.33ft',
          ]);
          expect(row2(bloc.state), [
            '45.63yd²',
            '59,136in²',
            '38.15m²',
            '0.0094acre',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '= lands the leading suggestion when the strip has one (Area), as '
        'accepting it would',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Length] 2 0 ft [Width] 1 0 ft ='),
        skip: 8,
        expect: () {
          final landed = tapeState(
            pressed('[Length] 2 0 ft [Width] 1 0 ft').append(
              ResultChip(
                key: DeterministicRules.areaKey,
                value: leadingOf('[Length] 2 0 ft [Width] 1 0 ft').value,
              ),
            ),
          );
          return [landed, landed.copyWith(stores: storesOf(landed))];
        },
        verify: (bloc) => expect(bloc.state.valueText, '200ft²'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Rise and Run earn the three pitch spellings; the long name keeps the '
        'equals key\'s own id, and the accepted spelling leaves the row (S08)',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Rise] 6 ft [Run] 1 2 ft');
          bloc.add(
            CalculatorSuggestionAccepted(leadingOf('[Rise] 6 ft [Run] 1 2 ft')),
          );
        },
        skip: 6,
        expect: () => [
          tapeState(pressed('[Rise] 6 ft [Run] 1 2 ft')),
          tapeState(
            pressed('[Rise] 6 ft [Run] 1 2 ft').append(
              ResultChip(
                key: DeterministicRules.pitchRiseKey,
                value: leadingOf('[Rise] 6 ft [Run] 1 2 ft').value,
              ),
            ),
          ),
        ],
        verify: (bloc) {
          final before = CalculatorState(
            tape: pressed('[Rise] 6 ft [Run] 1 2 ft'),
          );
          expect(row1(before).take(3), [
            'Pitch-rise per 12in run: 6in/12in',
            'Pitch-degrees: 26.57°',
            'Pitch-grade: 50%',
          ]);
          expect(before.equalsKeyId, DeterministicRules.pitchRiseKey);
          expect(bloc.state.valueText, '6in/12in');
          expect(row1(bloc.state).take(2), [
            'Pitch-degrees: 26.57°',
            'Pitch-grade: 50%',
          ]);
          expect(row2(bloc.state), isEmpty);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting a prefix trig answer lands the tape the postfix order '
        'lands (rule 4.11)',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[SIN] 3 8');
          bloc.add(CalculatorSuggestionAccepted(leadingOf('[SIN] 3 8')));
        },
        skip: 3,
        expect: () => [tapeState(pressed('3 8 [SIN]'))],
        verify: (bloc) {
          expect(row1(CalculatorState(tape: pressed('[SIN] 3 8'))), [
            'Sine: 0.615661',
          ]);
          expect(row1(bloc.state), isEmpty);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a typed length offers its conversions, and accepting one converts '
        'it in place through the unit key (S03, S05)',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 2 2 ft');
          bloc.add(
            CalculatorSuggestionAccepted(conversionOf('[Length] 2 2 ft')),
          );
        },
        skip: 3,
        expect: () => [
          tapeState(pressed('[Length] 2 2 ft')),
          tapeState(pressed('[Length] 2 2 ft in')),
        ],
        verify: (bloc) {
          final typed = CalculatorState(tape: pressed('[Length] 2 2 ft'));
          expect(row1(typed), isEmpty);
          expect(typed.equalsKeyId, isNull);
          expect(row2(typed), ['264in', '7.33yd', '6.71m']);
          expect(bloc.state.valueText, '264in');
          expect(row2(bloc.state), ['22ft 0in', '6,705.6mm']);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a result offers its conversions and accepting one re-spells the '
        'result in place',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '1 2 ft × 5 ft =');
          bloc.add(
            CalculatorSuggestionAccepted(conversionOf('1 2 ft × 5 ft =')),
          );
        },
        skip: 7,
        expect: () => [tapeState(pressed('1 2 ft × 5 ft = yd'))],
        verify: (bloc) {
          expect(row2(CalculatorState(tape: pressed('1 2 ft × 5 ft ='))), [
            '6.67yd²',
            '8,640in²',
            '5.57m²',
          ]);
          expect(bloc.state.valueText, '6.67yd²');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an angle answer offers its other spelling, and accepting it respells '
        'the answer as the D:M:S key does',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '1 2 ÷ 2 3 [ATAN]');
          bloc.add(
            CalculatorSuggestionAccepted(conversionOf('1 2 ÷ 2 3 [ATAN]')),
          );
        },
        skip: 6,
        expect: () => [tapeState(pressed('1 2 ÷ 2 3 [ATAN] [DMS]'))],
        verify: (bloc) {
          expect(row2(CalculatorState(tape: pressed('1 2 ÷ 2 3 [ATAN]'))), [
            '27°33\'10"',
          ]);
          expect(bloc.state.valueText, '27°33\'10"');
          expect(row2(bloc.state), ['27.55°']);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting an answer drops the empty chip a key had opened',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 2 0 ft [Width] 1 0 ft [Height]');
          bloc.add(
            CalculatorSuggestionAccepted(
              leadingOf('[Length] 2 0 ft [Width] 1 0 ft [Height]'),
            ),
          );
        },
        skip: 9,
        expect: () {
          final landed = tapeState(
            pressed('[Length] 2 0 ft [Width] 1 0 ft').append(
              ResultChip(
                key: DeterministicRules.areaKey,
                value: leadingOf('[Length] 2 0 ft [Width] 1 0 ft').value,
              ),
            ),
          );
          return [landed, landed.copyWith(stores: storesOf(landed))];
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting an answer while a value is unfinished is refused the way '
        '= is, and the tape keeps the dangling number',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 2 0 ft [Width] 1 0 ft [Height] 8');
          bloc.add(
            CalculatorSuggestionAccepted(
              leadingOf('[Length] 2 0 ft [Width] 1 0 ft [Height] 8'),
            ),
          );
        },
        skip: 10,
        expect: () => [
          tapeState(
            pressed('[Length] 2 0 ft [Width] 1 0 ft [Height] 8'),
          ).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 1,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting an answer over a dangling fraction is refused with the '
        'fraction\'s own reason, as = refuses it',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 2 0 ft [Width] 1 0 ft [Height] 7 / 1 6');
          bloc.add(
            CalculatorSuggestionAccepted(
              leadingOf('[Length] 2 0 ft [Width] 1 0 ft [Height] 7 / 1 6'),
            ),
          );
        },
        skip: 13,
        expect: () => [
          tapeState(
            pressed('[Length] 2 0 ft [Width] 1 0 ft [Height] 7 / 1 6'),
          ).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.fractionNeedsUnit),
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a chip the strip no longer offers, tapped again before the strip '
        'redrew, changes nothing',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 2 2 ft [Width] 1 8 ft 8 in');
          final area = leadingOf('[Length] 2 2 ft [Width] 1 8 ft 8 in');
          bloc
            ..add(CalculatorSuggestionAccepted(area))
            ..add(CalculatorSuggestionAccepted(area));
        },
        skip: 11,
        // the second tap changes nothing; the one state left is the store's
        // answer for the Area the first tap landed (S2a 2/2)
        expect: () {
          final landed = tapeState(
            pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in').append(
              ResultChip(
                key: DeterministicRules.areaKey,
                value: leadingOf('[Length] 2 2 ft [Width] 1 8 ft 8 in').value,
              ),
            ),
          );
          return [landed.copyWith(stores: storesOf(landed))];
        },
        verify: (bloc) => expect(
          [for (final chip in bloc.state.chipsList) chip.label],
          ['Length', 'Width', DeterministicRules.areaKey],
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a conversion of a bare number and an answer with no key, which the '
        'strip never offers, change nothing',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('5'))
          ..add(
            const CalculatorSuggestionAccepted(
              CalculatorSuggestion(
                key: null,
                value: Scalar(5),
                kind: CalculatorSuggestionKind.conversion,
                text: '5',
              ),
            ),
          )
          ..add(
            const CalculatorSuggestionAccepted(
              CalculatorSuggestion(
                key: null,
                value: Scalar(5),
                kind: CalculatorSuggestionKind.answer,
                text: '5',
              ),
            ),
          ),
        skip: 1,
        expect: () => <CalculatorState>[],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'with named values and an operator pending, the strip shows the '
        'running total in place of the rule answers, and = lands it (2.15; '
        'walkthrough 12.3)',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Rise] 6 ft [Run] 1 2 ft × 2 ='),
        skip: 8,
        expect: () => [
          tapeState(pressed('[Rise] 6 ft [Run] 1 2 ft × 2')),
          tapeState(pressed('[Rise] 6 ft [Run] 1 2 ft × 2 =')),
        ],
        verify: (bloc) {
          final pending = CalculatorState(
            tape: pressed('[Rise] 6 ft [Run] 1 2 ft × 2'),
          );
          expect(row1(pending), ['Calc: 24ft 0in']);
          expect(pending.equalsKeyId, Tape.calcKey);
          expect(bloc.state.valueText, '24ft 0in');
          expect(bloc.state.labelKeyId, Tape.calcKey);
        },
      );
    });
  });
}
