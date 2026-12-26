import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('G2 (CA-1073): the lower rungs of the ladder as the state reads '
        'them (rule 4.4; terms 2.11 and 2.12; Section 1.2)', () {
      test('the strip shows its placeholder on an empty tape and under a '
          'bare number, and not while a value has its conversions, a note '
          'takes the strip or an error silences it (row 410)', () {
        expect(const CalculatorState().showsStripPlaceholder, isTrue);
        expect(
          CalculatorState(tape: pressed('7 8')).showsStripPlaceholder,
          isTrue,
        );
        expect(
          CalculatorState(
            tape: pressed('[Length] 2 2 ft'),
          ).showsStripPlaceholder,
          isFalse,
        );
        final noted = CalculatorState(tape: pressed('[Pitch] 9 5'));
        expect(noted.stripNote, isNotNull);
        expect(noted.showsStripPlaceholder, isFalse);
        expect(
          CalculatorState(
            tape: pressed('7 8 lbs ÷ 1 2 ft ='),
          ).showsStripPlaceholder,
          isFalse,
        );
      });

      test('row 2 yields to the pills: while the Read-as pill or a count\'s '
          'size pill shows under the value, and not before (rows 355 and '
          '455)', () {
        expect(
          CalculatorState(
            tape: pressed('[Length] 2 2 ft'),
          ).conversionsRowYields,
          isFalse,
        );
        final readAs = CalculatorState(tape: pressed('[Pitch] 8 . 4 5'));
        expect(readAs.dependentKeys.single, isA<CalculatorReadAsPill>());
        expect(readAs.conversionsRowYields, isTrue);

        final area = pressed('1 8 0 ft ft');
        final counted = CalculatorState(
          tape: area,
          stores: storesOf(tapeState(area)),
        );
        final landed = counted.copyWith(
          tape: switch (counted.tape.landAnswer(
            Trade.drywall.resultKey,
            counted.materialCounts.first.value,
            size: counted.materialCounts.first.size,
          )) {
            TapeChanged(:final tape) => tape,
            _ => throw StateError('the count did not land'),
          },
        );
        expect(landed.dependentKeys.single, isA<CalculatorStoredSizePill>());
        expect(landed.conversionsRowYields, isTrue);
      });
    });

    group('G2 (CA-1073): rung 5 after the product decision of 6 December '
        '2026, items 2 and 3', () {
      const metric = CalculatorPreferences(system: MeasurementSystem.metric);
      const box = '[Width] 3 0 ft [Length] 4 ft [Height] 4 in';

      List<String> rowTwo(CalculatorState state) => [
        for (final conversion in state.conversions) conversion.text,
      ];

      blocTest<CalculatorBloc, CalculatorState>(
        '= on Width 30ft, Length 4ft, Height 4in lands Volume 1.48yd³, the '
        'feet on row 2 with the rest of the volume list, while the offer '
        'before it still read 40ft³ (S383; row 338)',
        build: () => bloc,
        seed: () => tapeState(pressed(box)),
        act: (bloc) {
          final offer = bloc.state.suggestions.first;
          expect(
            (offer.key, offer.text),
            (DeterministicRules.volumeKey, '40ft³'),
          );
          bloc.add(const CalculatorEqualsPressed());
        },
        verify: (bloc) {
          expect(bloc.state.labelKeyId, DeterministicRules.volumeKey);
          expect(bloc.state.valueText, '1.48yd³');
          expect(rowTwo(bloc.state), ['40ft³', '1.13m³', '480bf']);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting the Volume chip lands the same 1.48yd³ as =, and a second '
        '= changes nothing',
        build: () => bloc,
        seed: () => tapeState(pressed(box)),
        act: (bloc) => bloc
          ..add(CalculatorSuggestionAccepted(bloc.state.suggestions.first))
          ..add(const CalculatorEqualsPressed()),
        verify: (bloc) {
          expect(bloc.state.valueText, '1.48yd³');
          expect(bloc.state.tape.chips.whereType<ResultChip>(), hasLength(1));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'under 27ft³ the box stays in feet with yd³ on row 2: Length 3ft, '
        'Width 3ft, Height 2ft lands 18ft³ (S383)',
        build: () => bloc,
        seed: () =>
            tapeState(pressed('[Length] 3 ft [Width] 3 ft [Height] 2 ft')),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        verify: (bloc) {
          expect(bloc.state.valueText, '18ft³');
          expect(rowTwo(bloc.state), ['0.67yd³', '0.51m³', '216bf']);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'under Metric the same box lands in feet, as it did before',
        build: () => bloc,
        seed: () =>
            tapeState(pressed(box, tape: const Tape(preferences: metric))),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        verify: (bloc) => expect(bloc.state.valueText, '40ft³'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ right after the landed volume takes it off, and = lands it again '
        'in yd³',
        build: () => bloc,
        seed: () => tapeState(pressed(box)),
        act: (bloc) => bloc
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorEqualsPressed()),
        verify: (bloc) {
          expect(bloc.state.valueText, '1.48yd³');
          expect(bloc.state.tape.chips.whereType<ResultChip>(), hasLength(1));
        },
      );

      for (final (width, text) in const [('3', '4ft³'), ('9 0', '4.44yd³')]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'a side reopened under the landed 1.48yd³ makes the volume again by '
          'the same rule (rule 4.8): Width ${width.replaceAll(' ', '')}ft '
          'makes $text',
          build: () => bloc,
          seed: () => tapeState(pressed(box)),
          act: (bloc) {
            bloc
              ..add(const CalculatorEqualsPressed())
              ..add(const CalculatorChipTapped(0));
            for (final key in ['⌫', '⌫', '⌫', ...width.split(' ')]) {
              bloc.add(
                key == '⌫'
                    ? const CalculatorControlActioned(ControlAction.delete)
                    : CalculatorDigitPressed(key),
              );
            }
            bloc
              ..add(const CalculatorUnitSelected(Unit.foot))
              ..add(const CalculatorEqualsPressed());
          },
          verify: (bloc) {
            final volume = bloc.state.tape.chips.whereType<ResultChip>().last;
            expect(volume.key, DeterministicRules.volumeKey);
            expect(bloc.state.tape.formatter.format(volume.value), text);
          },
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'a Calc follows the rule too: 50 Feet Feet × 9 Feet = is Calc '
        '450ft³ shown as 16.67yd³, with 450ft³ on row 2 (decision tree row '
        '589 Case 4, updated 11 December 2026)',
        build: () => bloc,
        seed: () => tapeState(pressed('5 0 ft ft × 9 ft')),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        verify: (bloc) {
          expect(bloc.state.labelKeyId, Tape.calcKey);
          expect(bloc.state.valueText, '16.67yd³');
          expect(rowTwo(bloc.state), ['450ft³', '12.74m³', '5,400bf']);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a Calc under 27ft³ stays in feet: 2 Feet Feet × 13 Feet = is 26ft³ '
        'with 0.96yd³ on row 2, and under Metric 450ft³ stays in feet',
        build: () => bloc,
        seed: () => tapeState(pressed('2 ft ft × 1 3 ft')),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        verify: (bloc) {
          expect(bloc.state.valueText, '26ft³');
          expect(rowTwo(bloc.state).first, '0.96yd³');
          expect(
            tapeState(
              pressed(
                '5 0 ft ft × 9 ft =',
                tape: const Tape(preferences: metric),
              ),
            ).valueText,
            '450ft³',
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a small volume after a large Calc never reads 0yd³: 50 Feet Feet × 9 '
        'Feet = ÷ 4500 = is Calc 0.1ft³ (rule 4.15; R2, review of 16 '
        'December)',
        build: () => bloc,
        seed: () => tapeState(pressed('5 0 ft ft × 9 ft = ÷ 4 5 0 0')),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        verify: (bloc) {
          expect(bloc.state.labelKeyId, Tape.calcKey);
          expect(bloc.state.valueText, '0.1ft³');
        },
      );

      test('1000 Millimeter × 1000 Millimeter = under Imperial offers '
          '10.76ft², 1.2yd² and 1m² on row 2, no in² (CA-1073, item 3; R2, '
          'review of 16 December)', () {
        expect(rowTwo(tapeState(pressed('1 0 0 0 mm × 1 0 0 0 mm ='))), [
          '10.76ft²',
          '1.2yd²',
          '1m²',
        ]);
      });

      test('4.2m × 3.6m = under Imperial is 15.12m² with 162.75ft² and '
          '18.08yd² on row 2, no in² (and no acre, under 0.005 acre); under Metric the list keeps '
          'in² (S349)', () {
        final imperial = tapeState(pressed('4 . 2 m × 3 . 6 m ='));
        expect(imperial.valueText, '15.12m²');
        expect(rowTwo(imperial), ['162.75ft²', '18.08yd²']);

        final metricArea = tapeState(
          pressed('4 . 2 m × 3 . 6 m =', tape: const Tape(preferences: metric)),
        );
        expect(rowTwo(metricArea), ['162.75ft²', '18.08yd²', '23,436.05in²']);
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a tap on 162.75ft² converts 15.12m² in place, and row 2 then lists '
        'the feet answer\'s own conversions (S349)',
        build: () => bloc,
        seed: () => tapeState(pressed('4 . 2 m × 3 . 6 m =')),
        act: (bloc) => bloc.add(
          CalculatorSuggestionAccepted(bloc.state.conversions.first),
        ),
        verify: (bloc) {
          expect(bloc.state.valueText, '162.75ft²');
          expect(rowTwo(bloc.state), ['18.08yd²', '23,436.05in²', '15.12m²']);
        },
      );
    });
  });
}
