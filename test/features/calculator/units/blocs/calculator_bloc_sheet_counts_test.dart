import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('S2a 1/2 (CA-1090): the sheet counts on the strip (rule 4.4; '
        'Section 9), with the store\'s answer in the state', () {
      /// Row 1 as the page writes it: the chip's name, its value and, for a
      /// count, the size it assumed.
      List<String> rowOne(CalculatorState state) => [
        for (final chip in state.suggestions)
          '${chip.key}: ${chip.text}'
              '${chip.basis == null ? '' : ' (${chip.basis})'}',
      ];

      const appendixB = [
        'Drywall: 5.63 (48in x 96in)',
        'Drywall: 5.00 (48in x 108in)',
        'Drywall: 4.50 (48in x 120in)',
      ];

      /// The state after [keys], with the store's answer for the area on
      /// the display, as the watch of 2/2 leaves it.
      CalculatorState withCounts(String keys, {Tape tape = const Tape()}) {
        final state = CalculatorState(tape: pressed(keys, tape: tape));
        return state.copyWith(stores: storesOf(state));
      }

      /// Length 20ft and Height 9ft with Area accepted from the strip.
      Tape areaAccepted() {
        final typed = pressed('[Length] 2 0 ft [Height] 9 ft');
        final area = CalculatorState(tape: typed).suggestions.first;
        return (typed.landAnswer(area.key!, area.value) as TapeChanged).tape;
      }

      test('after Area is accepted row 1 leads with the counts in the '
          'store\'s order, the rule answers behind them, and the equals key '
          'reads = (rule 4.4 rung 2a; walkthrough 11.1; rows 216, 218)', () {
        final state = withCounts('', tape: areaAccepted());
        expect(state.labelKeyId, DeterministicRules.areaKey);
        expect(rowOne(state), [
          ...appendixB,
          'Diagonal: 21.93ft',
          'Perimeter: 58ft',
        ]);
        expect([
          for (final chip in state.suggestions.take(3)) chip.kind,
        ], everyElement(CalculatorSuggestionKind.materialCount));
        expect([
          for (final chip in state.suggestions.take(3)) chip.count,
        ], sheetCountsOf(state));
        expect(state.equalsKeyId, isNull);
        expect(state.equalsLands, isNull);
      });

      test('a typed area is as good as a computed one: 180 ft ft leads with '
          'the counts, its conversions on row 2, and the equals key reads '
          'Drywall (rule 4.4 rung 5; walkthrough 15.2; row 218 case 2)', () {
        final state = withCounts('1 8 0 ft ft');
        expect(state.valueText, '180ft²');
        expect(rowOne(state), appendixB);
        expect(
          [for (final chip in state.conversions) chip.text],
          ['20yd²', '25,920in²', '16.72m²'],
        );
        expect(state.equalsKeyId, Trade.drywall.offerKey);
        expect(state.equalsLands, state.suggestions.first);
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting a count lands it under Number of sheets, and the other '
        'sizes stay on the strip (row 218; Section 9)',
        build: () => bloc,
        seed: () => withCounts('', tape: areaAccepted()),
        act: (bloc) => bloc.add(
          CalculatorSuggestionAccepted(bloc.state.suggestions.first),
        ),
        verify: (bloc) {
          final state = bloc.state;
          expect(state.labelKeyId, Trade.drywall.resultKey);
          expect(state.valueText, '5.63');
          expect(
            state.tape.chips.last,
            ResultChip(
              key: Trade.drywall.resultKey,
              value: state.materialCounts.first.value,
              size: state.materialCounts.first.size,
            ),
            reason: 'the count lands with the size it was made at (rule 4.7)',
          );
          expect(rowOne(state), [
            'Drywall: 5.00 (48in x 108in)',
            'Drywall: 4.50 (48in x 120in)',
          ]);
          expect(state.equalsKeyId, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '= on a typed area lands the leading count, as it lands any leading '
        'suggestion (term 2.15)',
        build: () => bloc,
        seed: () => withCounts('1 8 0 ft ft'),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        verify: (bloc) {
          expect(bloc.state.labelKeyId, Trade.drywall.resultKey);
          expect(bloc.state.valueText, '5.63');
          expect(rowOne(bloc.state), [
            'Drywall: 5.00 (48in x 108in)',
            'Drywall: 4.50 (48in x 120in)',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a count chip with no count behind it changes nothing, as an answer '
        'with no key does',
        build: () => bloc,
        seed: () => withCounts('1 8 0 ft ft'),
        act: (bloc) => bloc.add(
          CalculatorSuggestionAccepted(
            CalculatorSuggestion(
              key: Trade.drywall.offerKey,
              value: bloc.state.suggestions.first.value,
              kind: CalculatorSuggestionKind.materialCount,
              text: '5.63',
            ),
          ),
        ),
        expect: () => <CalculatorState>[],
      );

      test('under Metric the counts follow the metric seeds, each size in '
          'millimetres (row 214; S24)', () {
        const metric = Tape(
          preferences: CalculatorPreferences(system: MeasurementSystem.metric),
        );
        // 180ft² ÷ (1.2m × 3m) is 4.6451; a seed keeps each side exact
        // (CA-1466), so the third count reads 4.65.
        expect(rowOne(withCounts('1 8 0 ft ft', tape: metric)), [
          'Drywall: 5.81 (1200mm x 2400mm)',
          'Drywall: 5.16 (1200mm x 2700mm)',
          'Drywall: 4.65 (1200mm x 3000mm)',
        ]);
      });

      test('the other sizes stay on offer while a chip before the count is '
          'reopened: the count on the tape names the area (row 219)', () {
        final landed = withCounts('', tape: areaAccepted());
        final count = landed.suggestions.first.count!;
        final counted =
            (landed.tape.landAnswer(
                      count.trade.resultKey,
                      count.value,
                      size: count.size,
                    )
                    as TapeChanged)
                .tape;
        final reopened = landed.copyWith(
          tape: (counted.tapChip(0) as TapeChanged).tape,
        );
        expect(reopened.tape.editing!.index, 0);
        expect(reopened.areaForCounts, landed.areaForCounts);
        expect(rowOne(reopened).take(2), [
          'Drywall: 5.00 (48in x 108in)',
          'Drywall: 4.50 (48in x 120in)',
        ]);
      });

      test('no area on the display, no counts: a length alone (rung 3), a '
          'Calc that is an area (rung 4: its cost and conversions), a '
          'function key after the Area (rung 6), and a number under an '
          'operator', () {
        for (final keys in [
          '[Length] 2 0 ft',
          '1 2 ft × 5 ft =',
          '[Length] 2 0 ft [Height] 9 ft = [Length]',
          '1 8 0 ft ft × 2',
          '',
        ]) {
          expect(
            CalculatorState(tape: pressed(keys)).areaForCounts,
            isNull,
            reason: keys,
          );
        }
        expect(
          countOffers(
            CalculatorState(
              tape: pressed('[Length] 2 0 ft [Height] 9 ft = [Length]'),
            ),
          ),
          isEmpty,
        );
      });

      test('a silent strip keeps the table under it: an area typed in an '
          'open bracket, or in a chain that cannot be computed, shows no '
          'chip on row 1 and every stored size in the table (Section 1.4)', () {
        for (final keys in ['( 1 8 0 ft ft', '5 lbs + 1 8 0 ft ft']) {
          final silent = withCounts(keys);

          expect(silent.suggestions, isEmpty, reason: keys);
          expect(silent.areaForCounts, isNotNull, reason: keys);
          expect(silent.sizeTable!.rows, hasLength(3), reason: keys);
        }
      });

      test('the counts are always those of the area on the display: the '
          'ladder counts it over the stores in the state, so another area '
          'is counted at once and no count of an area that left can show; '
          'with no stores yet there is nothing to offer', () {
        final onScreen = CalculatorState(tape: pressed('1 8 0 ft ft'));
        final another = CalculatorState(tape: pressed('4 1 0 ft ft'));

        expect(countOffers(onScreen), isEmpty);
        expect(
          rowOne(onScreen.copyWith(stores: storesOf(onScreen))),
          appendixB,
        );
        expect(rowOne(another.copyWith(stores: storesOf(onScreen))), [
          'Drywall: 12.81 (48in x 96in)',
          'Drywall: 11.39 (48in x 108in)',
          'Drywall: 10.25 (48in x 120in)',
        ]);
      });

      /// [state] with the count at [index] of row 1 accepted; the store's
      /// answer stays in the state, as it does until the watch brings the
      /// next one.
      CalculatorState accepting(CalculatorState state, int index) {
        final count = state.suggestions[index].count!;
        return state.copyWith(
          tape:
              (state.tape.landAnswer(
                        count.trade.resultKey,
                        count.value,
                        size: count.size,
                      )
                      as TapeChanged)
                  .tape,
        );
      }

      test('an accepted count carries the stored size it was made at as a '
          'pill, Sheet size: 48in x 96in, and the next count accepted '
          'carries its own (rule 4.7; rows 217, 218)', () {
        final first = accepting(withCounts('1 8 0 ft ft'), 0);
        final second = accepting(first, 0);

        expect(first.dependentKeys, const [
          CalculatorStoredSizePill(
            id: DependentKeyId.sheetSize,
            sizeText: '48in x 96in',
            editorFields: ['48Inch', '96Inch'],
          ),
        ]);
        expect(second.dependentKeys, const [
          CalculatorStoredSizePill(
            id: DependentKeyId.sheetSize,
            sizeText: '48in x 108in',
            editorFields: ['48Inch', '108Inch'],
          ),
        ]);
      });

      test('the pill belongs to the count on the display: none before a '
          'count is accepted, none once a key puts another chip there or a '
          'tap reopens one, none under a count that names no size, and a '
          'masonry count carries its Piece size', () {
        final offered = withCounts('1 8 0 ft ft');
        final counted = accepting(offered, 0);
        final unnamed = offered.suggestions.first.count!;
        final piece = PieceSize(
          width: const Length(8 * Length.ticksPerInch, unit: Unit.inch),
          height: const Length(16 * Length.ticksPerInch, unit: Unit.inch),
        );

        expect(offered.dependentKeys, isEmpty);
        expect(
          counted
              .copyWith(tape: pressed('[Length]', tape: counted.tape))
              .dependentKeys,
          isEmpty,
        );
        expect(
          counted
              .copyWith(tape: (counted.tape.tapChip(0) as TapeChanged).tape)
              .dependentKeys,
          isEmpty,
          reason: 'the display reads the reopened area, not the count',
        );
        expect(
          tapeState(
            (offered.tape.landAnswer(Trade.drywall.resultKey, unnamed.value)
                    as TapeChanged)
                .tape,
          ).dependentKeys,
          isEmpty,
        );
        expect(
          tapeState(
            (offered.tape.landAnswer(
                      Trade.masonry.resultKey,
                      unnamed.value,
                      size: piece,
                    )
                    as TapeChanged)
                .tape,
          ).dependentKeys,
          const [
            CalculatorStoredSizePill(
              id: DependentKeyId.pieceSize,
              sizeText: '8in x 16in',
              editorFields: ['8Inch', '16Inch'],
            ),
          ],
        );
      });

      test('Drywal names the area on the tape Drywall covered area: an '
          'accepted Area in place with the counts left as they were, a '
          'typed area as a new chip, a Calc area counted from then on; on a '
          'tape with no area the key opens its chip as before (walkthrough '
          '19.1, step 9; Section 9)', () {
        final accepted = withCounts('[Length] 2 0 ft [Height] 9 ft');
        final area = accepted.copyWith(
          tape:
              (accepted.tape.landAnswer(
                        DeterministicRules.areaKey,
                        accepted.suggestions.first.value,
                      )
                      as TapeChanged)
                  .tape,
        );
        final named = area.copyWith(tape: pressed('[Drywal]', tape: area.tape));
        final typed = withCounts('1 8 0 ft ft [Drywal]');
        final calc = withCounts('1 2 ft × 1 5 ft = [Drywal]');
        final nothing = CalculatorState(
          tape: pressed('[Length] 3 ft [Drywal]'),
        );

        expect(named.labelKeyId, Trade.drywall.coveredAreaKey);
        expect(named.valueText, '180ft²');
        expect(rowOne(named), rowOne(area));
        expect(rowOne(named).take(3), appendixB);
        expect(typed.labelKeyId, Trade.drywall.coveredAreaKey);
        expect(typed.tape.chips, hasLength(2));
        expect(rowOne(typed), appendixB);
        expect(rowOne(calc), appendixB);
        expect(nothing.labelKeyId, 'Drywal');
        expect(nothing.tape.chips, hasLength(2));
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'the Drywal key on the page\'s bloc names the Area and keeps the '
        'tape: nothing is banked, and the store is still watched for the '
        'named area',
        build: () => bloc,
        act: (bloc) async {
          bloc
            ..add(const CalculatorKeySelected('Length'))
            ..add(const CalculatorDigitPressed('2'))
            ..add(const CalculatorDigitPressed('0'))
            ..add(const CalculatorUnitSelected(Unit.foot))
            ..add(const CalculatorKeySelected('Height'))
            ..add(const CalculatorDigitPressed('9'))
            ..add(const CalculatorUnitSelected(Unit.foot))
            ..add(const CalculatorEqualsPressed());
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          final named = bloc.stream.firstWhere(
            (state) => state.labelKeyId == Trade.drywall.coveredAreaKey,
          );
          bloc.add(const CalculatorKeySelected('Drywal'));
          await named;
        },
        verify: (bloc) {
          expect(
            bloc.state.tape,
            pressed('[Length] 2 0 ft [Height] 9 ft = [Drywal]'),
          );
          expect(rowOne(bloc.state).take(3), appendixB);
          expect(bloc.state.bankedTape, isNull);
          expect(
            history.tapes.values.single,
            pressed('[Length] 2 0 ft [Height] 9 ft = [Drywal]'),
            reason: 'banked once, whole, when the calculator is left',
          );
        },
      );

      for (final keys in [
        '[Length] 3 ft',
        '× 2 =',
        '+ 3 =',
        '÷ 4 =',
        '× 2 = 7',
      ]) {
        test('a key after an accepted count takes the counts off the strip '
            'with the area: 180 ft ft, Drywall 5.63 accepted, then $keys '
            '(B1; rule 4.4)', () {
          final counted = accepting(withCounts('1 8 0 ft ft'), 0);
          expect(
            rowOne(counted),
            ['Drywall: 5.00 (48in x 108in)', 'Drywall: 4.50 (48in x 120in)'],
            reason: 'right after the count the other sizes stay (row 218)',
          );

          final after = counted.copyWith(
            tape: pressed(keys, tape: counted.tape),
          );
          expect(after.areaForCounts, isNull);
          expect(countOffers(after), isEmpty);
          expect(
            after.equalsLands,
            isNot(
              isA<CalculatorSuggestion>().having(
                (chip) => chip.kind,
                'kind',
                CalculatorSuggestionKind.materialCount,
              ),
            ),
            reason: '= never lands a sheet count of an area the user left',
          );
        });
      }

      test('every size not yet accepted stays on offer, after a second count '
          'and after the last, and no rule answer follows them: the ladder '
          'stops at the other sizes once a count is accepted (rule 4.4, rung '
          '2; Section 9, "the other sizes stay on the strip")', () {
        final area = withCounts('', tape: areaAccepted());
        expect(rowOne(area).skip(3), ['Diagonal: 21.93ft', 'Perimeter: 58ft']);
        final one = accepting(area, 0);
        expect(rowOne(one), [
          'Drywall: 5.00 (48in x 108in)',
          'Drywall: 4.50 (48in x 120in)',
        ]);
        final two = accepting(one, 0);
        expect(two.areaForCounts, one.areaForCounts);
        expect(rowOne(two), ['Drywall: 4.50 (48in x 120in)']);
        final three = accepting(two, 0);
        expect(three.areaForCounts, one.areaForCounts);
        expect(rowOne(three), isEmpty);
        expect(
          three.dimensions.map((tile) => tile.key),
          ['Diagonal', 'Perimeter'],
          reason: 'the detail panel keeps its tiles (Section 1.4)',
        );
      });

      test('a count accepted from an earlier area hides no count of the area '
          'now on the display, the same value included: a typed 180ft² '
          'counted as 5.00, then 160 ft ft (Section 9, "One chip per stored '
          'size"; the first area is typed, since a typed area never sits '
          'beside named sizes, row 585)', () {
        final counted = accepting(withCounts('1 8 0 ft ft'), 1);
        final typed = CalculatorState(
          tape: pressed('1 6 0 ft ft', tape: counted.tape),
        );
        final next = typed.copyWith(stores: storesOf(typed));
        expect(rowOne(next).take(3), [
          'Drywall: 5.00 (48in x 96in)',
          'Drywall: 4.44 (48in x 108in)',
          'Drywall: 4.00 (48in x 120in)',
        ]);
      });

      test('two stored sizes that count the same do not leave together: with '
          '48in x 96in and 96in x 48in stored, accepting one 5.63 leaves the '
          'other on the strip (N2)', () {
        final sheets = appendixBSheets();
        final turned = PieceSize(
          width: sheets.first.height,
          height: sheets.first.width,
        );
        final area = CalculatorState(tape: areaAccepted());
        final stored = area.copyWith(
          stores: TradeStores(sheetSizes: [sheets.first, turned, sheets[1]]),
        );
        expect(rowOne(stored).take(3), [
          'Drywall: 5.63 (48in x 96in)',
          'Drywall: 5.63 (96in x 48in)',
          'Drywall: 5.00 (48in x 108in)',
        ]);
        expect(rowOne(accepting(stored, 0)), [
          'Drywall: 5.63 (96in x 48in)',
          'Drywall: 5.00 (48in x 108in)',
        ]);
      });

      test('Calc takes row 1 from the counts while an operator has values on '
          'both sides, as it does from the rule answers (term 2.15)', () {
        final chained = CalculatorState(tape: pressed('1 8 0 ft ft × 2'));
        final withStale = chained.copyWith(
          stores: storesOf(CalculatorState(tape: pressed('1 8 0 ft ft'))),
        );
        expect(
          withStale.suggestions.single.kind,
          CalculatorSuggestionKind.runningTotal,
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'C clears the counts with the tape',
        build: () => bloc,
        seed: () => withCounts('1 8 0 ft ft'),
        act: (bloc) =>
            bloc.add(const CalculatorControlActioned(ControlAction.clearAll)),
        verify: (bloc) {
          expect(bloc.state.materialCounts, isEmpty);
          expect(bloc.state.areaForCounts, isNull);
          expect(bloc.state.suggestions, isEmpty);
        },
      );
    });
  });
}
