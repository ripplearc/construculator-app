import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('CA-1094: strip notes (Section 1.8)', () {
      test('a Sides count no regular polygon has takes the strip with "Sides '
          'needs a whole number, 3 or more.", and a whole count of 3 or more '
          'gives the strip back (decision tree row 339)', () {
        final notWhole = CalculatorState(
          tape: pressed('[Diameter] 1 2 ft [Sides] 6 . 5'),
        );
        expect(notWhole.stripNote, const CalculatorSidesNotWholeNote());
        expect(notWhole.suggestions, isEmpty);
        expect(notWhole.conversions, isEmpty);
        expect(
          CalculatorState(
            tape: pressed('[Sides] 2 [Diameter] 1 2 ft'),
          ).stripNote,
          const CalculatorSidesNotWholeNote(),
          reason: 'a count of 2 finished by the next key',
        );
        final whole = CalculatorState(
          tape: pressed('[Diameter] 1 2 ft [Sides] 6'),
        );
        expect(whole.stripNote, isNull);
        expect(whole.suggestions, isNotEmpty);
        expect(
          CalculatorLabelFormatter(
            AppLocalizationsEn(),
          ).noteText(const CalculatorSidesNotWholeNote()),
          'Sides needs a whole number, 3 or more.',
        );
      });

      test('the Sides note waits while the count is still being typed: after '
          '[Sides] 1 the answers stay and no note shows, 12 is a count, and a '
          '0 or a decimal part is noted at once (Section 1.8, "Shown only '
          'once the entry is finished")', () {
        final one = CalculatorState(
          tape: pressed('[Diameter] 1 2 ft [Sides] 1'),
        );
        expect(one.stripNote, isNull);
        final twelve = CalculatorState(
          tape: pressed('[Diameter] 1 2 ft [Sides] 1 2'),
        );
        expect(twelve.stripNote, isNull);
        expect(twelve.suggestions, isNotEmpty);
        for (final keys in [
          '[Diameter] 1 2 ft [Sides] 0',
          '[Diameter] 1 2 ft [Sides] 1 . 5',
        ]) {
          expect(
            CalculatorState(tape: pressed(keys)).stripNote,
            const CalculatorSidesNotWholeNote(),
            reason: keys,
          );
        }
      });

      blocTest<CalculatorBloc, CalculatorState>(
        '= while the pitch note shows raises a red Alert in the words of the '
        'note, and the tape does not change (decision tree row 375)',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('[Pitch] 9 5 [Run] 1 0 ft')),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        expect: () => [
          CalculatorState(
            tape: pressed('[Pitch] 9 5 [Run] 1 0 ft'),
            refusal: const TapeRefused(TapeRefusal.nothingToCompute),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorRangeWarningToast(
            CalculatorRangeWarning.pitchUnderRightAngle,
          ),
        ),
      );

      test('each warning = repeats reads as its note does, title then body, '
          'and = with no warning on the strip raises no Alert', () {
        final labels = CalculatorLabelFormatter(AppLocalizationsEn());
        const nothingToCompute = TapeRefused(TapeRefusal.nothingToCompute);
        final warnings = {
          '[Pitch] 9 5 [Run] 1 0 ft': (
            CalculatorRangeWarning.pitchUnderRightAngle,
            'A pitch must be under 90°',
            'Edit the Pitch chip.',
          ),
          '[Pitch] 0 [Rise] 1 0 ft': (
            CalculatorRangeWarning.flatPitchHasNoRun,
            'A flat pitch has no run',
            'Edit the Pitch chip.',
          ),
          '[Slope] 0 [Run] 1 0 ft': (
            CalculatorRangeWarning.slopeAboveZero,
            'Slope must be more than 0%',
            'Edit the Slope chip.',
          ),
        };
        for (final MapEntry(key: keys, value: (warning, title, body))
            in warnings.entries) {
          final state = CalculatorState(
            tape: pressed(keys),
            refusal: nothingToCompute,
          );
          final toast = CalculatorRangeWarningToast(warning);
          expect(state.toast, toast, reason: keys);
          expect(labels.toastTitle(toast), title);
          expect(labels.toastBody(toast), body);
          expect(
            labels.noteText(state.stripNote),
            '$title. $body',
            reason: 'the Alert repeats the note word for word',
          );
        }
        const belowZero = CalculatorRangeWarningToast(
          CalculatorRangeWarning.pitchAtLeastZero,
        );
        final recalledBelowZero = CalculatorState(
          tape: const Tape(
            chips: [
              ValueChip(
                key: 'Pitch',
                entry: EntryBuffer([Token(digits: '-5')]),
                exact: (
                  spelled: EntryBuffer([Token(digits: '-5')]),
                  typed: TypedDecimals.none,
                  typedDegrees: null,
                  value: Angle(-5),
                ),
                readsDegrees: true,
                isActive: false,
              ),
              ValueChip(
                key: 'Run',
                entry: EntryBuffer([Token(digits: '10', unit: Unit.foot)]),
                isActive: false,
              ),
            ],
          ),
          refusal: nothingToCompute,
        );
        expect(
          recalledBelowZero.stripNote,
          const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: false),
        );
        expect(recalledBelowZero.toast, belowZero);
        expect(labels.toastTitle(belowZero), 'A pitch must be 0° or more');
        expect(labels.toastBody(belowZero), 'Edit the Pitch chip.');
        expect(
          CalculatorState(
            tape: pressed('[Diameter] 1 2 ft [Sides] 6 . 5'),
            refusal: nothingToCompute,
          ).toast,
          isNull,
        );
        expect(
          CalculatorState(
            tape: pressed('1 2 ft'),
            refusal: nothingToCompute,
          ).toast,
          isNull,
        );
      });
    });

    group('CA-1376 3/3: the percent tip (Section 1.8, "A percent tip"; '
        'Section 7, "Percent")', () {
      final labels = CalculatorLabelFormatter(AppLocalizationsEn());
      String? tipOf(String keys) =>
          switch (CalculatorState(tape: pressed(keys)).stripNote) {
            final CalculatorPercentTipNote tip => labels.noteText(tip),
            _ => null,
          };

      test('the tip says what the percent adds or takes off, of the total or '
          'of the bracket, in the total\'s unit (rows 386, 387, 389, 390, '
          '393)', () {
        expect(
          tipOf('1 0 0 0 + 5 0 0 + 1 0 %'),
          'Adds 10% of the total 1,500 = 150.',
        );
        expect(
          tipOf('1 0 0 0 − 1 0 %'),
          'Takes off 10% of the total 1,000 = 100.',
        );
        expect(tipOf('5 0 + 1 0 %'), 'Adds 10% of the total 50 = 5.');
        expect(
          tipOf('5 0 + 1 0 % + 1 0 %'),
          'Adds 10% of the total 55 = 5.5.',
          reason: 'each % follows its own +, so two tips show',
        );
        expect(
          tipOf('1 3 7 ft ft + 1 0 %'),
          'Adds 10% of the total 137ft² = 13.7ft².',
        );
        expect(tipOf('5 ft + 1 0 %'), 'Adds 10% of the total 5ft = 6in.');
        expect(
          tipOf('1 0 ft + 1 0 %'),
          'Adds 10% of the total 10ft = 1ft.',
          reason: 'only a length shorter than a foot is spelled in inches',
        );
        expect(
          tipOf('( 1 0 0 0 + 5 0 0 + 1 0 %'),
          'Adds 10% of the bracket 1,500 = 150.',
        );
        expect(
          tipOf('( 1 0 0 0 − 1 0 %'),
          'Takes off 10% of the bracket 1,000 = 100.',
        );
        expect(
          tipOf('2 0 0 + ( 5 + 5 ( %'),
          'Adds (5+5)% of the total 200 = 20.',
        );
      });

      test('no tip after × or ÷, where the percent is only the number ÷ 100 '
          '(row 388)', () {
        expect(tipOf('2 0 0 ÷ 1 0 %'), isNull);
        expect(tipOf('2 0 0 × 1 0 %'), isNull);
        expect(
          CalculatorState(tape: pressed('2 0 0 ÷ 1 0 %')).stripNote,
          isNull,
        );
      });

      test('the tip closes on the next key: =, +, ⌫ and C, and a refused '
          'digit; a warning wins over it (row 392)', () {
        expect(tipOf('5 0 + 1 0 % ='), isNull);
        expect(tipOf('5 0 + 1 0 % +'), isNull);
        expect(tipOf('5 0 + 1 0 % ⌫'), isNull);
        expect(
          CalculatorState(
            tape: pressed('5 0 + 1 0 %'),
            refusal: const TapeRefused(TapeRefusal.alreadyAPercent),
          ).stripNote,
          isNull,
          reason: 'a refused key is the next key too',
        );
        expect(
          CalculatorState(
            tape: pressed('[Pitch] 9 5 [Run] 1 0 ft + 1 0 %'),
          ).stripNote,
          const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true),
        );
      });

      test('a tip over 52 characters shows its short form (Section 1.8)', () {
        const tip = CalculatorPercentTipNote(
          addsToTheTotal: true,
          percent: '12.5%',
          total: '1,234,567,890',
          amount: '154,320,986.25',
          ofTheBracket: false,
        );
        expect(
          AppLocalizationsEn()
              .calculatorNotePercentAddsOfTheTotal(
                tip.percent,
                tip.total,
                tip.amount,
              )
              .length,
          greaterThan(CalculatorLabelFormatter.longestNote),
        );
        expect(labels.noteText(tip), 'Adds 12.5% of the total so far.');
        expect(
          labels.noteText(
            const CalculatorPercentTipNote(
              addsToTheTotal: false,
              percent: '12.5%',
              total: '123,456,789',
              amount: '15,432,098.63',
              ofTheBracket: true,
            ),
          ),
          'Takes off 12.5% of the total so far.',
        );
        expect(
          labels.noteText(
            const CalculatorPercentTipNote(
              addsToTheTotal: true,
              percent: '10%',
              total: '1,234,567,890',
              amount: '1',
              ofTheBracket: false,
            ),
          ),
          'Adds 10% of the total 1,234,567,890 = 1.',
          reason: 'a tip within the limit is shown whole',
        );
      });
    });

    group('S1b 5/6: the pills', () {
      CalculatorState stateOf(String keys, {Tape tape = const Tape()}) =>
          CalculatorState(tape: pressed(keys, tape: tape));

      test('the Read-as pill offers the other reading of the number on the '
          'display, as a sentence from its reading to the next (S86, S92, '
          'S115, S116)', () {
        CalculatorReadAsPill pillOf(String keys, {Tape tape = const Tape()}) =>
            stateOf(keys, tape: tape).dependentKeys.single
                as CalculatorReadAsPill;

        expect(pillOf('[Pitch] 8 . 4 5', tape: metric).sourceText, '8.45°');
        expect(
          pillOf('[Pitch] 8 . 4 5', tape: metric).targetText,
          '8.45in/12in',
        );
        expect(
          pillOf('[Pitch] 8 . 4 5', tape: metric).rebuildsAnAnswer,
          isFalse,
        );
        expect(pillOf('[Pitch] 8 in').sourceText, '8in/12in');
        expect(pillOf('[Pitch] 8 in').targetText, '8°');
        expect(
          stateOf('[Pitch] 8 .').dependentKeys,
          isEmpty,
          reason: 'D:M:S is no pitch reading (decision tree row 260)',
        );
        expect(pillOf('[Pitch] 8 . 4 5 .').sourceText, '8°45\'00"');
        expect(pillOf('[Pitch] 8 . 4 5 .').targetText, '8.45°');
        expect(pillOf('[Slope] 0 . 6 5').sourceText, '0.65%');
        expect(pillOf('[Slope] 0 . 6 5').targetText, '65%');
        expect(pillOf('[SIN] 3 8 . 3 0').sourceText, '38.30°');
        expect(pillOf('[SIN] 3 8 . 3 0').targetText, '38°30\'00"');
        expect(pillOf('3 8 . 3 0 [SIN]').sourceText, '38.30°');
        expect(pillOf('3 8 . 3 0 [SIN]').rebuildsAnAnswer, isTrue);
        expect(stateOf('[Pitch] 1 0 0').dependentKeys, isEmpty);
        expect(
          stateOf('[Rise] 6 ft [Run] 1 2 ft [Pitch]').dependentKeys,
          isEmpty,
          reason: 'a pitch answer carries no pill (Section 8)',
        );
        expect(stateOf('[Slope] 2 . 5').dependentKeys, isEmpty);
        expect(stateOf('[Length] 2 2 ft').dependentKeys, isEmpty);
        expect(stateOf('[ACOS] 0 . 5').dependentKeys, isEmpty);
      });

      test('two Read-as pills are equal when their offer and both texts are, '
          'so the same number twice is one state, and differ when the '
          'reading does', () {
        final pill = stateOf('[Pitch] 8 . 4 5').dependentKeys.single;
        final again = stateOf('[Pitch] 8 . 4 5').dependentKeys.single;
        expect(identical(pill, again), isFalse);
        expect(pill, again);
        expect(pill.hashCode, again.hashCode);
        expect(pill, isNot(stateOf('[Pitch] 8 in').dependentKeys.single));
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'taking the Read-as pill re-reads the number from its digits, and a '
        'trig answer after it is rebuilt (S91)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorDigitPressed('.'))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorDigitPressed('0'))
          ..add(const CalculatorKeySelected('SIN'))
          ..add(const CalculatorReadAsAccepted()),
        skip: 6,
        expect: () => [
          tapeState(switch (pressed('3 8 . 3 0 [SIN]').reInput()) {
            TapeChanged(:final tape) => tape,
            final other => throw StateError('$other'),
          }),
        ],
        verify: (bloc) {
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['38°30\'00"', '0.622515'],
          );
          expect(
            (bloc.state.dependentKeys.single as CalculatorReadAsPill)
                .targetText,
            '38.30°',
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the Read-as pill tapped with nothing to re-read is refused',
        build: () => bloc,
        act: (bloc) => bloc.add(const CalculatorReadAsAccepted()),
        expect: () => [
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.nothingToReInput),
          ),
        ],
      );
    });

    group('S1b 6/6: the strip notes', () {
      CalculatorState stateOf(String keys, {Tape tape = const Tape()}) =>
          CalculatorState(tape: pressed(keys, tape: tape));

      test('a strip note equals and hashes like another of its kind and '
          'cause, so the same note twice is one state, and never equals a '
          'note of another kind', () {
        final notes = [
          stateOf('[Pitch] 9 0').stripNote,
          stateOf('[Pitch] 0 [Rise] 1 0 ft').stripNote,
          stateOf('[Slope] 0').stripNote,
          tapeState(pressed('[Rise] 6 ft [Run] 1 2 ft [Pitch]'))
              .copyWith(
                refusal: () => const TapeRefused(TapeRefusal.pitchHasNoDms),
              )
              .stripNote,
        ];
        final again = [
          const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true),
          const CalculatorFlatPitchHasNoRunNote(),
          const CalculatorSlopeOutOfRangeNote(),
          const CalculatorPitchHasNoDmsNote(),
        ];
        for (var i = 0; i < notes.length; i++) {
          expect(notes[i], again[i]);
          expect(notes[i].hashCode, again[i].hashCode);
          for (var j = 0; j < again.length; j++) {
            if (j != i) expect(notes[i], isNot(again[j]));
          }
        }
        expect(
          notes.first,
          isNot(
            const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: false),
          ),
        );
      });

      test('a pitch of 90° or more, a flat pitch with a Rise alone, and a '
          'slope of 0% say why the strip is empty, and keep saying it under '
          'a second value (S89); a flat pitch with a Run answers Rise 0ft', () {
        expect(
          stateOf('[Pitch] 8 9 9').stripNote,
          const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true),
        );
        expect(stateOf('[Pitch] 8 9 9').suggestions, isEmpty);
        expect(
          stateOf('[Pitch] 9 0').stripNote,
          const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true),
        );
        expect(stateOf('[Pitch] 0').stripNote, isNull);
        expect(
          [for (final s in stateOf('[Pitch] 0').suggestions) s.key],
          [
            DeterministicRules.pitchDegreesKey,
            DeterministicRules.pitchRiseKey,
            DeterministicRules.pitchGradeKey,
          ],
        );
        expect(stateOf('[Pitch] 0 [Run] 1 0 ft').stripNote, isNull);
        expect(
          [
            for (final s in stateOf('[Pitch] 0 [Run] 1 0 ft').suggestions)
              '${s.key}: ${s.text}',
          ],
          ['Rise: 0ft', 'Diagonal: 10ft'],
        );
        expect(
          stateOf('[Pitch] 0 [Rise] 1 0 ft').stripNote,
          const CalculatorFlatPitchHasNoRunNote(),
        );
        expect(stateOf('[Pitch] 0 [Rise] 1 0 ft').suggestions, isEmpty);
        expect(stateOf('[Pitch] 0 [Rise] 1 0 ft').conversions, isEmpty);
        expect(
          stateOf('[Pitch] 9 5 [Diag] 2 2 ft').stripNote,
          const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true),
        );
        expect(stateOf('[Pitch] 9 5 [Diag] 2 2 ft').suggestions, isEmpty);
        expect(
          stateOf('[Slope] 0').stripNote,
          const CalculatorSlopeOutOfRangeNote(),
        );
        expect(stateOf('[Pitch] 0 in').stripNote, isNull);
        expect(
          stateOf('[Pitch] 9 5 [Run] 1 0 ft').conversions,
          isEmpty,
          reason: 'a note takes the place of both rows (Section 1.8)',
        );
        expect(stateOf('[Slope] 0 [Run] 1 0 ft').conversions, isEmpty);
        expect(stateOf('[Pitch] 9 5 [Diag] 2 2 ft').conversions, isEmpty);
        expect(stateOf('[Pitch] 8 in').stripNote, isNull);
        expect(stateOf('[Pitch] 8 9').stripNote, isNull);
        expect(stateOf('[Slope] 7').stripNote, isNull);
        expect(stateOf('').stripNote, isNull);
      });

      test('a prefix trig chip its function cannot answer says so while the '
          'operand stays (Section 5.4)', () {
        expect(
          stateOf('[ACOS] 4 5').stripNote,
          const CalculatorTrigCannotAnswerNote(TrigFunction.arccosine),
        );
        expect(
          stateOf('[TAN] 9 0').stripNote,
          const CalculatorTrigCannotAnswerNote(TrigFunction.tangent),
        );
        expect(stateOf('[ACOS] 0 . 5').stripNote, isNull);
        expect(stateOf('[ACOS] 4 5').suggestions, isEmpty);
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'the D:M:S key on a pitch answer changes nothing and the note says '
        'so until the next key, which brings the other spellings back',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Rise'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorKeySelected('Run'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorKeySelected('Pitch'))
          ..add(const CalculatorKeySelected('DMS'))
          ..add(const CalculatorKeySelected('Pitch')),
        skip: 8,
        expect: () => [
          tapeState(pressed('[Rise] 6 ft [Run] 1 2 ft [Pitch]')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.pitchHasNoDms),
          ),
          tapeState(pressed('[Rise] 6 ft [Run] 1 2 ft [Pitch] [Pitch]')),
        ],
        verify: (bloc) {
          final refused = tapeState(pressed('[Rise] 6 ft [Run] 1 2 ft [Pitch]'))
              .copyWith(
                refusal: () => const TapeRefused(TapeRefusal.pitchHasNoDms),
              );
          expect(refused.stripNote, const CalculatorPitchHasNoDmsNote());
          expect(refused.suggestions, isEmpty);
          expect(bloc.state.stripNote, isNull);
          expect(bloc.state.suggestions, isNotEmpty);
        },
      );

      test('a note never shows after an error chip or inside a bracket, and '
          'a warning outranks a key that changed nothing', () {
        expect(
          CalculatorState(
            tape: pressed('7 8 lbs ÷ 1 2 ft ='),
            refusal: const TapeRefused(TapeRefusal.pitchHasNoDms),
          ).stripNote,
          isNull,
        );
        expect(
          CalculatorState(
            tape: pressed('[Pitch] 9 5'),
            refusal: const TapeRefused(TapeRefusal.pitchHasNoDms),
          ).stripNote,
          const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true),
        );
        expect(stateOf('2 + ( 3').stripNote, isNull);
      });
    });
  });
}
