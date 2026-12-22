import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const arbiter = Arbiter();
  const formatter = QuantityFormatter();

  PieceSize sheet(int width, int height, {String? id}) => PieceSize(
    width: Length(width * Length.ticksPerInch, unit: Unit.inch),
    height: Length(height * Length.ticksPerInch, unit: Unit.inch),
    id: id,
  );

  /// Appendix B's sheet sizes, 48in x 96in, 108in and 120in, and its
  /// densities, concrete 4,050, gravel 3,000 and sand 2,700 lb/yd³.
  final stores = TradeStores(
    sheetSizes: [sheet(48, 96), sheet(48, 108), sheet(48, 120)],
    masonrySizes: [sheet(8, 16), sheet(4, 8)],
    densities: const [
      NamedDensity(name: 'concrete', poundsPerCubicYard: 4050),
      NamedDensity(name: 'gravel', poundsPerCubicYard: 3000),
      NamedDensity(name: 'sand', poundsPerCubicYard: 2700),
    ],
  );

  /// The tape after [keys], each pressed on the engine as the keyboard
  /// presses it; a refused key leaves the tape as it was.
  Tape pressed(String keys, {Tape tape = const Tape()}) {
    var current = tape;
    for (final key in keys.split(' ')) {
      final outcome = switch (key) {
        'ft' => current.pressUnit(Unit.foot),
        'in' => current.pressUnit(Unit.inch),
        'm' => current.pressUnit(Unit.metre),
        'yd' => current.pressUnit(Unit.yard),
        'lbs' => current.pressUnit(Unit.pound),
        'bf' => current.pressUnit(Unit.boardFoot),
        '.' => current.typeDigit('.'),
        '⌫' => current.backspace(),
        'tap1' => current.tapChip(1),
        '×' => current.pressOperator(Operator.multiply),
        '÷' => current.pressOperator(Operator.divide),
        '+' => current.pressOperator(Operator.add),
        '=' => current.pressEquals(),
        '(' => current.pressBracket(),
        '[SIN]' => current.pressTrigKey(TrigFunction.sine),
        '[ATAN]' => current.pressTrigKey(TrigFunction.arctangent),
        '[DMS]' => current.pressDmsKey(),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
        ),
        _ => current.typeDigit(key),
      };
      if (outcome case TapeChanged(:final tape)) current = tape;
    }
    return current;
  }

  /// [tape] with [offer] accepted, as a tap on its chip lands it: a count
  /// under its trade's result key.
  Tape accepted(Tape tape, StripOffer offer) {
    final key = switch (offer.count) {
      final count? => count.trade.resultKey,
      null => offer.key,
    };
    final density = switch (offer.weight) {
      final weight? => weight.density,
      null => null,
    };
    return switch (tape.landAnswer(key, offer.value, density: density)) {
      TapeChanged(:final tape) => tape,
      _ => tape,
    };
  }

  List<String> row(Arbitration arbitration) => [
    for (final offer in arbitration.offers)
      switch (offer.count) {
        final count? =>
          '${offer.key}: ${formatter.format(offer.value)} '
              '(${formatter.formatPieceSize(count.size)})',
        null => '${offer.key}: ${formatter.format(offer.value)}',
      },
  ];

  Tape areaAccepted() {
    final sides = pressed('[Length] 2 0 ft [Height] 9 ft');
    return accepted(sides, arbiter.arbitrate(sides, stores).offers.first);
  }

  group('Arbiter', () {
    group('rung 1, the error state (rule 4.4, "is the last chip an error? '
        'then show nothing")', () {
      test('after 78lbs ÷ 12ft = the strip is silent, and before the = too, '
          'since the step cannot be computed (S18)', () {
        for (final keys in ['7 8 lbs ÷ 1 2 ft', '7 8 lbs ÷ 1 2 ft =']) {
          final arbitration = arbiter.arbitrate(pressed(keys), stores);

          expect(arbitration.rung, LadderRung.error, reason: keys);
          expect(arbitration.silence, StripSilence.chainFailed, reason: keys);
          expect(arbitration.offers, isEmpty, reason: keys);
          expect(arbitration.trace, const [
            LadderStep(LadderRung.error, applies: true),
          ], reason: keys);
        }
      });

      test('while a bracket is open the strip is silent with its own '
          'reason, and it is not once the bracket closes (Section 7)', () {
        final open = arbiter.arbitrate(pressed('2 + ( 3 × 4'), stores);
        expect(open.rung, LadderRung.error);
        expect(open.silence, StripSilence.openBracket);

        expect(open.offers, isEmpty);

        final closed = arbiter.arbitrate(pressed('2 + ( 3 × 4 ('), stores);
        expect(closed.silence, isNull);
        expect(row(closed), ['Calc: 14']);
      });

      test('the divisor ÷ 0 reopened still leads on from its error chip, so '
          'the strip stays silent until a new divisor lands a result', () {
        expect(
          arbiter.arbitrate(pressed('5 ÷ 0 ='), stores).silence,
          StripSilence.chainFailed,
        );

        final retyped = pressed('5 ÷ 0 = 2 =');
        expect(retyped.endsWithResult, isTrue);
        expect(arbiter.arbitrate(retyped, stores).silence, isNull);
      });

      test('a value that starts a chain of its own after an error chip is '
          'not silenced by it: the error ended only its own chain', () {
        final typedAfter = pressed('7 8 lbs ÷ 1 2 ft = 5');
        expect(typedAfter.chips, hasLength(4));

        final arbitration = arbiter.arbitrate(typedAfter, stores);
        expect(arbitration.silence, isNull);
        expect(arbitration.rung, LadderRung.none);
        expect(arbitration.showsPlaceholder, isTrue);
      });

      test('an empty tape and a bare number are no error and nothing else: '
          'no rung answers, the placeholder shows, and the trace says each '
          'rung was asked (row 410)', () {
        for (final tape in [const Tape(), pressed('7 8')]) {
          final arbitration = arbiter.arbitrate(tape, stores);

          expect(arbitration.silence, isNull);
          expect(arbitration.rung, LadderRung.none);
          expect(arbitration.showsPlaceholder, isTrue);
          expect(arbitration.offers, isEmpty);
          expect(arbitration.conversions, isEmpty);
          expect(arbitration.trace, const [
            LadderStep(LadderRung.error, applies: false),
            LadderStep(LadderRung.tradeFollowOn, applies: false),
            LadderStep(LadderRung.rules, applies: false),
            LadderStep(LadderRung.implications, applies: false),
            LadderStep(LadderRung.conversions, applies: false),
          ]);
        }
      });

      test('a length whose other units are all above the limit offers none of '
          'them, and the placeholder shows as over a bare number (row 70)', () {
        final arbitration = arbiter.arbitrate(
          pressed('1 9 9 9 9 9 9 9 m'),
          stores,
        );

        expect(arbitration.conversions, isEmpty);
        expect(arbitration.rung, LadderRung.none);
        expect(arbitration.showsPlaceholder, isTrue);
      });

      test('a silent strip shows no placeholder either, and no conversions: '
          'after an error the area stays empty on purpose (Section 1.2; row '
          '410)', () {
        for (final keys in ['7 8 lbs ÷ 1 2 ft =', '2 + ( 3 ft']) {
          final arbitration = arbiter.arbitrate(pressed(keys), stores);

          expect(arbitration.rung, LadderRung.error, reason: keys);
          expect(arbitration.showsPlaceholder, isFalse, reason: keys);
          expect(arbitration.conversions, isEmpty, reason: keys);
        }
      });

      test(
        'two silences are told apart, in the answer and in its equality',
        () {
          final open = arbiter.arbitrate(pressed('2 + ( 3'), stores);
          final failed = arbiter.arbitrate(
            pressed('7 8 lbs ÷ 1 2 ft ='),
            stores,
          );

          expect(open.rung, failed.rung);
          expect(open, isNot(failed));
          expect(
            const LadderStep(LadderRung.error, applies: true),
            isNot(const LadderStep(LadderRung.error, applies: false)),
          );
        },
      );
    });

    group('rung 3, the rules (rule 4.4, "do the named values match a '
        'deterministic rule?")', () {
      test('Length 22ft and Width 18ft 8in earn Area, Diagonal and '
          'Perimeter, in the rule\'s order (S01)', () {
        final arbitration = arbiter.arbitrate(
          pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in'),
          stores,
        );

        expect(arbitration.rung, LadderRung.rules);
        expect(row(arbitration), [
          'Area: 410.67ft²',
          'Diagonal: 28.85ft',
          'Perimeter: 81.33ft',
        ]);
        expect([
          for (final offer in arbitration.offers) offer.kind,
        ], everyElement(StripOfferKind.answer));
        expect(arbitration.countedArea, isNull);
        expect(arbitration.trace, const [
          LadderStep(LadderRung.error, applies: false),
          LadderStep(LadderRung.tradeFollowOn, applies: false),
          LadderStep(LadderRung.rules, applies: true),
        ]);
      });

      test('while an operator has values on both sides the running total '
          'takes the row in place of the rule answers (term 2.15; '
          'walkthrough 12.3)', () {
        final arbitration = arbiter.arbitrate(
          pressed('[Rise] 3 ft [Run] 4 ft × 2'),
          stores,
        );

        expect(arbitration.rung, LadderRung.rules);
        expect(row(arbitration), ['Calc: 8ft 0in']);
        expect(arbitration.offers.single.kind, StripOfferKind.runningTotal);
      });

      test('a value with no operator applied is no calculation, so a lone '
          '12ft offers no Calc: only its conversions, on row 2 (row 329)', () {
        final arbitration = arbiter.arbitrate(pressed('1 2 ft'), stores);

        expect(arbitration.offers, isEmpty);
        expect(arbitration.rung, LadderRung.conversions);
        expect(
          [
            for (final value in arbitration.conversions)
              formatter.format(value),
          ],
          ['144in', '4yd', '3.66m'],
        );
      });

      test('a trig chip standing alone leads with its answer, and one that '
          'builds its ratio across ÷ leads before the Calc of the same '
          'digits (S111)', () {
        final sine = arbiter.arbitrate(pressed('[SIN] 3 0'), stores);
        expect(row(sine), ['Sine: 0.5']);
        expect(sine.rung, LadderRung.rules);

        expect(row(arbiter.arbitrate(pressed('[ATAN] 1 6 ÷ 1 2'), stores)), [
          'Arctangent(16 ÷ 12): 53.13°',
          'Calc: 1.33',
        ]);
      });

      test('a trig chip that continues a chain follows the Calc, since = '
          'lands the running total (rule 4.6)', () {
        final arbitration = arbiter.arbitrate(pressed('5 + [SIN] 3 0'), stores);

        expect(row(arbitration), ['Calc: 5.5', 'Sine: 0.5']);
        expect(
          [for (final offer in arbitration.offers) offer.kind],
          [StripOfferKind.runningTotal, StripOfferKind.answer],
        );
      });

      test('an answer already landed leaves the row and the others stay: '
          'after Diagonal is accepted, Area and Perimeter (Section 8)', () {
        final sides = pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in');
        final landed = accepted(
          sides,
          arbiter.arbitrate(sides, stores).offers[1],
        );

        expect(row(arbiter.arbitrate(landed, stores)), [
          'Area: 410.67ft²',
          'Perimeter: 81.33ft',
        ]);
        expect(
          [for (final offer in arbiter.ruleAnswersFor(landed)) offer.key],
          [DeterministicRules.areaKey, DeterministicRules.perimeterKey],
        );
      });

      test('a Calc whose cubic feet are above the limit is offered in the '
          'cubic yards = lands it in, and one within the limit in cubic feet '
          '(Section 5.3)', () {
        for (final (keys, offered, landed) in const [
          (
            '1 0 0 0 ft × 1 0 0 0 ft × 5 3 9 ft',
            'Calc: 19,962,962.96yd³',
            'Calc: 19,962,962.96yd³',
          ),
          (
            '1 0 0 ft × 1 0 0 ft × 5 4 ft',
            'Calc: 540,000ft³',
            'Calc: 20,000yd³',
          ),
        ]) {
          final typed = pressed(keys);
          expect(row(arbiter.arbitrate(typed, stores)), [offered]);
          expect(
            pressed('=', tape: typed).chips.last,
            isA<ResultChip>().having(
              (chip) => '${chip.key}: ${formatter.format(chip.value)}',
              'landed',
              landed,
            ),
          );
        }
      });

      test('a box above the limit in cubic feet is offered in the cubic '
          'yards it lands in (Section 5.3)', () {
        const sides = '[Length] 1 0 0 0 ft [Width] 1 0 0 0 ft [Height]';
        expect(
          row(arbiter.arbitrate(pressed('$sides 2 7 ft'), stores)).first,
          'Volume: 1,000,000yd³',
        );
        expect(
          row(arbiter.arbitrate(pressed('$sides 1 0 ft'), stores)).first,
          'Volume: 10,000,000ft³',
        );
      });

      test('a count above the limit is not offered, and neither is one too '
          'large to write; the other sizes are, and the table lists them all '
          '(Section 5.3; decision tree rows 705 and 731)', () {
        final area = pressed('1 0 0 0 0 0 0 ft ft');
        final arbitration = arbiter.arbitrate(
          area,
          TradeStores(
            sheetSizes: [
              sheet(48, 96),
              sheet(1, 1),
              const PieceSize(
                width: Length(1, unit: Unit.inch),
                height: Length(1, unit: Unit.inch),
              ),
            ],
          ),
        );

        expect(arbitration.counts, hasLength(3));
        expect(
          arbitration.offers
              .map((offer) => offer.count)
              .nonNulls
              .map((count) => count.size),
          [sheet(48, 96)],
        );
      });

      test('an answer is above the limit as the user\'s own settings write '
          'it, when it is offered and when an edit works it out again '
          '(Section 5.3)', () {
        const metres = CalculatorPreferences(
          metreDisplay: MetreDisplay.oneDecimal,
        );
        List<String> offered(Tape tape) => [
          for (final offer in arbiter.ruleAnswersFor(tape)) offer.key,
        ];
        const above = '[Length] 9 9 9 9 9 9 9 . 9 7 m [Width] . 0 1 m';
        expect(offered(pressed(above)), contains('Perimeter'));
        expect(
          offered(pressed(above, tape: const Tape(preferences: metres))),
          isNot(contains('Perimeter')),
          reason: '19,999,999.96m is written 20,000,000m',
        );

        final below = pressed(
          '[Length] 9 9 9 9 9 9 9 . 9 m [Width] . 0 1 m',
          tape: const Tape(preferences: metres),
        );
        final landed = accepted(
          below,
          arbiter
              .ruleAnswersFor(below)
              .singleWhere((offer) => offer.key == 'Perimeter'),
        );
        Iterable<String> results(Tape tape) =>
            tape.chips.whereType<ResultChip>().map((chip) => chip.key);
        expect(results(landed), ['Perimeter']);
        expect(results(pressed('tap1 ⌫ ⌫ 2 m =', tape: landed)), ['Perimeter']);
        expect(results(pressed('tap1 ⌫ ⌫ 8 m =', tape: landed)), isEmpty);
      });

      test('the rule answers are read off the tape while Calc takes the '
          'row, which is what the detail panel\'s tiles show', () {
        final chained = pressed('[Rise] 3 ft [Run] 4 ft × 2');

        expect(row(arbiter.arbitrate(chained, stores)), ['Calc: 8ft 0in']);
        expect(arbiter.ruleAnswersFor(chained), isNotEmpty);
      });
    });

    group('rung 2, the trade follow-ons (rule 4.4, "After Area is accepted '
        'the strip shows sheet counts")', () {
      test('an accepted Area leads with a drywall count per stored sheet '
          'size, in the store\'s order, the rule answers behind them '
          '(walkthrough 11.1; S02)', () {
        final arbitration = arbiter.arbitrate(areaAccepted(), stores);

        expect(arbitration.rung, LadderRung.tradeFollowOn);
        expect(row(arbitration), [
          'Drywall: 5.63 (48in x 96in)',
          'Drywall: 5.00 (48in x 108in)',
          'Drywall: 4.50 (48in x 120in)',
          'Diagonal: 21.93ft',
          'Perimeter: 58ft',
        ]);
        expect([
          for (final offer in arbitration.offers.take(3)) offer.kind,
        ], everyElement(StripOfferKind.materialCount));
        expect(formatter.format(arbitration.countedArea!), '180ft²');
        expect(arbitration.counts, hasLength(3));
        expect(arbitration.trace, const [
          LadderStep(LadderRung.error, applies: false),
          LadderStep(LadderRung.tradeFollowOn, applies: true),
        ]);
      });

      test('a typed area is as good as a computed one: 180 ft ft earns the '
          'three counts (Section 9; rule 4.4, rung 5)', () {
        final arbitration = arbiter.arbitrate(pressed('1 8 0 ft ft'), stores);

        expect(arbitration.rung, LadderRung.tradeFollowOn);
        expect(row(arbitration), [
          'Drywall: 5.63 (48in x 96in)',
          'Drywall: 5.00 (48in x 108in)',
          'Drywall: 4.50 (48in x 120in)',
        ]);
      });

      test('once a count is accepted the row holds the other sizes and no '
          'rule answer, and nothing once every size is accepted (rule 4.4; '
          'walkthrough 15.2, step 4)', () {
        var tape = areaAccepted();
        tape = accepted(tape, arbiter.arbitrate(tape, stores).offers.first);
        final afterOne = arbiter.arbitrate(tape, stores);

        expect(afterOne.rung, LadderRung.tradeFollowOn);
        expect(row(afterOne), [
          'Drywall: 5.00 (48in x 108in)',
          'Drywall: 4.50 (48in x 120in)',
        ]);
        expect(afterOne.counts, hasLength(3), reason: 'the table lists all');
        expect(formatter.format(afterOne.countedArea!), '180ft²');

        tape = accepted(tape, afterOne.offers.first);
        tape = accepted(tape, arbiter.arbitrate(tape, stores).offers.first);
        final afterAll = arbiter.arbitrate(tape, stores);

        expect(afterAll.rung, LadderRung.tradeFollowOn);
        expect(afterAll.offers, isEmpty);
      });

      test('an accepted count hides one offer of its value and no more: '
          'with 48in x 96in and 96in x 48in stored, the other stays', () {
        final twins = TradeStores(
          sheetSizes: [
            sheet(48, 96, id: 'a'),
            sheet(96, 48, id: 'b'),
          ],
        );
        var tape = pressed('1 8 0 ft ft');
        tape = accepted(tape, arbiter.arbitrate(tape, twins).offers.first);

        expect(row(arbiter.arbitrate(tape, twins)), [
          'Drywall: 5.63 (96in x 48in)',
        ]);
      });

      test('a silent strip still names the area on the display and its '
          'counts, which the table under the strip lists: an area typed in '
          'an open bracket, and one in a chain that cannot be computed', () {
        for (final (keys, silence) in [
          ('( 1 8 0 ft ft', StripSilence.openBracket),
          ('5 lbs + 1 8 0 ft ft', StripSilence.chainFailed),
        ]) {
          final arbitration = arbiter.arbitrate(pressed(keys), stores);

          expect(arbitration.silence, silence, reason: keys);
          expect(arbitration.offers, isEmpty, reason: keys);
          expect(arbitration.countedArea, isNotNull, reason: keys);
          expect(
            [
              for (final count in arbitration.counts)
                formatter.format(count.value),
            ],
            ['5.63', '5.00', '4.50'],
            reason: keys,
          );
        }
      });

      test('a count that carries its size hides the offer of that size, not '
          'the first offer of its value: with 48in x 96in and 96in x 48in '
          'stored, accepting the second leaves the first (rule 4.7)', () {
        final twins = TradeStores(
          sheetSizes: [
            sheet(48, 96, id: 'a'),
            sheet(96, 48, id: 'b'),
          ],
        );
        final typed = pressed('1 8 0 ft ft');
        final second = arbiter.arbitrate(typed, twins).offers[1].count!;
        final landed = switch (typed.landAnswer(
          second.trade.resultKey,
          second.value,
          size: second.size,
        )) {
          TapeChanged(:final tape) => tape,
          _ => typed,
        };

        expect(row(arbiter.arbitrate(landed, twins)), [
          'Drywall: 5.63 (48in x 96in)',
        ]);
      });

      test('a Calc that is an area earns no count, and neither does a '
          'length, a key with nothing typed under it or a value after the '
          'counts', () {
        for (final keys in [
          '1 2 ft × 5 ft =',
          '[Length] 2 2 ft',
          '1 8 0 ft ft [Height]',
        ]) {
          final arbitration = arbiter.arbitrate(pressed(keys), stores);

          expect(arbitration.countedArea, isNull, reason: keys);
          expect(arbitration.counts, isEmpty, reason: keys);
          expect(
            arbitration.rung,
            isNot(LadderRung.tradeFollowOn),
            reason: keys,
          );
        }

        var tape = pressed('1 8 0 ft ft');
        tape = accepted(tape, arbiter.arbitrate(tape, stores).offers.first);
        final moved = arbiter.arbitrate(pressed('3 ft', tape: tape), stores);
        expect(moved.countedArea, isNull);
        expect(moved.offers, isEmpty);
      });

      test('the running total takes the row from the counts while an '
          'operator has values on both sides: 2 × 180ft² offers Calc alone, '
          'though the area being typed is the one the table counts', () {
        final arbitration = arbiter.arbitrate(
          pressed('2 × 1 8 0 ft ft'),
          stores,
        );

        expect(arbitration.rung, LadderRung.rules);
        expect(row(arbitration), ['Calc: 360ft²']);
        expect(formatter.format(arbitration.countedArea!), '180ft²');
        expect(arbitration.counts, hasLength(3));
      });

      test('a tape that holds a count and nothing before it has no area to '
          'count: the rung is the trade\'s and the row is empty', () {
        final lone = Tape(
          chips: [
            ResultChip(
              key: Trade.drywall.resultKey,
              value: const Scalar(5.63, decimals: 2),
            ),
          ],
        );

        final arbitration = arbiter.arbitrate(lone, stores);

        expect(arbitration.rung, LadderRung.tradeFollowOn);
        expect(arbitration.countedArea, isNull);
        expect(arbitration.offers, isEmpty);
      });

      test('an empty store has no count to offer, so the rule answers lead '
          'and the area is still the one the table would count', () {
        final arbitration = arbiter.arbitrate(
          areaAccepted(),
          const TradeStores(),
        );

        expect(arbitration.rung, LadderRung.rules);
        expect(row(arbitration), ['Diagonal: 21.93ft', 'Perimeter: 58ft']);
        expect(formatter.format(arbitration.countedArea!), '180ft²');
        expect(arbitration.counts, isEmpty);
      });
    });

    group('rung 4, the implications (rule 4.4, "is there a plain result? … '
        'for a volume its weight"; term 2.10)', () {
      test('a volume result earns the weight of the first stored material '
          'only, naming it (Section 9, "Weight": "The first stored material '
          'is proposed"; decision tree row 509; walkthrough 20.1)', () {
        final arbitration = arbiter.arbitrate(
          pressed('2 yd × 3 yd × 4 yd ='),
          stores,
        );

        expect(arbitration.rung, LadderRung.implications);
        expect(row(arbitration), ['Weight: 48.6 ton']);
        expect(
          arbitration.offers.single.weight,
          isA<MaterialWeight>().having(
            (weight) => weight.density.name,
            'material',
            'concrete',
          ),
        );
        expect(arbitration.offers.single.kind, StripOfferKind.materialWeight);
        expect(arbitration.trace, const [
          LadderStep(LadderRung.error, applies: false),
          LadderStep(LadderRung.tradeFollowOn, applies: false),
          LadderStep(LadderRung.rules, applies: false),
          LadderStep(LadderRung.implications, applies: true),
        ]);
      });

      test('after accepting a weight every other stored material answers the '
          'same volume, in the store\'s order, and an accepted one is not '
          'offered again (Section 9, "Weight"; decision tree row 509)', () {
        final volume = pressed('2 yd × 3 yd × 4 yd =');
        final concrete = accepted(
          volume,
          arbiter.arbitrate(volume, stores).offers.single,
        );

        final others = arbiter.arbitrate(concrete, stores);

        expect(others.rung, LadderRung.tradeFollowOn);
        expect(row(others), ['Weight: 36 ton', 'Weight: 32.4 ton']);
        expect(
          [for (final offer in others.offers) offer.weight],
          [
            for (final name in ['gravel', 'sand'])
              isA<MaterialWeight>().having(
                (weight) => weight.density.name,
                'material',
                name,
              ),
          ],
        );
        expect(formatter.format(others.weighedVolume!), '24yd³');

        final gravel = accepted(concrete, others.offers.first);
        expect(
          [for (final chip in gravel.acceptedWeights) chip.density],
          [const NamedDensity(name: 'gravel', poundsPerCubicYard: 3000)],
        );
        expect(
          row(arbiter.arbitrate(gravel, stores)),
          ['Weight: 48.6 ton', 'Weight: 32.4 ton'],
          reason: 'the second weight took the place of the first',
        );
      });

      test('a typed volume is weighed as it was typed, as its cost is priced: '
          '2.005yd³ of concrete is 4.06 ton, never the 4.05 ton of 2.00yd³, '
          'and 1.015yd³ is 2.06 ton (rule 4.15; row 624)', () {
        String weightOf(String keys, {Tape tape = const Tape()}) => row(
          arbiter.arbitrate(pressed(keys, tape: tape), stores),
        ).firstWhere((offer) => offer.startsWith('Weight'));

        expect(weightOf('2 . 0 0 5 yd yd yd'), 'Weight: 4.06 ton');
        expect(weightOf('1 . 0 1 5 yd yd yd'), 'Weight: 2.06 ton');
        expect(
          weightOf('ft', tape: pressed('2 . 0 0 5 yd yd yd')),
          'Weight: 4.06 ton',
          reason: 'a unit tap keeps the weight',
        );
      });

      test('an answer is weighed as it reads: 2.0049yd³ × 1 = is 2yd³, and '
          'its concrete 4.05 ton, never the 4.06 ton of the 2.0049yd³ behind '
          'it (rule 4.15)', () {
        final offers = row(
          arbiter.arbitrate(pressed('2 . 0 0 4 9 yd yd yd × 1 ='), stores),
        );

        expect(offers, ['Weight: 4.05 ton']);
      });

      test('no material is offered above 19,999,999.99 ton: 19999999yd³ has '
          'no Weight, and of 9999999yd³ only the concrete is left out, so '
          'gravel is proposed first (Section 5, "Too large")', () {
        expect(
          row(arbiter.arbitrate(pressed('1 9 9 9 9 9 9 9 yd yd yd'), stores)),
          isNot(contains(startsWith('Weight'))),
        );

        final heavy = pressed('9 9 9 9 9 9 9 yd yd yd');
        final proposed = arbiter.arbitrate(heavy, stores);
        expect(row(proposed), ['Weight: 14,999,998.5 ton']);
        final gravel = accepted(heavy, proposed.offers.single);
        expect(row(arbiter.arbitrate(gravel, stores)), [
          'Weight: 13,499,998.65 ton',
        ]);
      });

      test('board feet are lumber and earn no weight (decision tree row '
          '680): 50 Bd Ft = offers no concrete, gravel or sand', () {
        for (final keys in ['5 0 bf', '5 0 bf =']) {
          expect(
            row(arbiter.arbitrate(pressed(keys), stores)),
            isNot(contains(startsWith('Weight'))),
            reason: keys,
          );
        }
      });

      test('a typed volume is as good as a computed one, the one being '
          'typed included, and its conversions still fill row 2', () {
        final arbitration = arbiter.arbitrate(pressed('2 yd yd yd'), stores);

        expect(arbitration.rung, LadderRung.implications);
        expect(row(arbitration).first, 'Weight: 4.05 ton');
        expect(
          [
            for (final value in arbitration.conversions)
              formatter.format(value),
          ],
          ['54ft³', '1.53m³', '648bf'],
        );
      });

      test('the weights follow the rule answers while a rule has the row: '
          'Volume accepted from three sides leaves the wall area in front '
          'of the weights', () {
        final sides = pressed('[Length] 2 yd [Width] 3 yd [Height] 4 yd');
        final offers = arbiter.arbitrate(sides, stores).offers;
        final volume = offers.firstWhere(
          (offer) => offer.key == DeterministicRules.volumeKey,
        );

        final arbitration = arbiter.arbitrate(accepted(sides, volume), stores);

        expect(arbitration.rung, LadderRung.rules);
        expect(row(arbitration).first, isNot(startsWith('Weight')));
        expect(row(arbitration).last, 'Weight: 48.6 ton');
        expect(
          row(arbitration).where((offer) => offer.startsWith('Weight')),
          hasLength(1),
        );
      });

      test('once a weight is accepted the other materials lead and the rule '
          'answers leave the row, as they do after an accepted count (rule '
          '4.4 step 2)', () {
        final sides = pressed('[Length] 2 yd [Width] 3 yd [Height] 4 yd');
        final volume = arbiter
            .arbitrate(sides, stores)
            .offers
            .firstWhere((offer) => offer.key == DeterministicRules.volumeKey);
        final landed = accepted(sides, volume);
        final weighed = accepted(
          landed,
          arbiter.arbitrate(landed, stores).offers.last,
        );

        final arbitration = arbiter.arbitrate(weighed, stores);

        expect(row(arbitration), ['Weight: 36 ton', 'Weight: 32.4 ton']);
        expect(arbitration.rung, LadderRung.tradeFollowOn);
        expect(arbitration.trace, const [
          LadderStep(LadderRung.error, applies: false),
          LadderStep(LadderRung.tradeFollowOn, applies: true),
        ]);
      });

      test('board feet a unit tap writes in ft³ are still lumber and get no '
          'weight (row 680)', () {
        final tapped = pressed('5 0 bf + 2 5 bf = ft');

        expect(
          formatter.format((tapped.chips.last as ResultChip).value),
          '6.25ft³',
        );
        expect(
          row(arbiter.arbitrate(tapped, stores)),
          isNot(contains(startsWith('Weight'))),
        );
      });

      test('nothing but a volume on the display is weighed: a length, an '
          'area, a volume an operator leads, a bare number and a volume '
          'with no density stored', () {
        for (final keys in ['2 yd', '2 yd yd', '2 + 3 yd yd yd', '7 8']) {
          final arbitration = arbiter.arbitrate(pressed(keys), stores);

          expect(
            arbitration.rung,
            isNot(LadderRung.implications),
            reason: keys,
          );
          expect(
            arbitration.offers.where(
              (offer) => offer.kind == StripOfferKind.materialWeight,
            ),
            isEmpty,
            reason: keys,
          );
        }
        final unstored = arbiter.arbitrate(
          pressed('2 yd yd yd'),
          const TradeStores(),
        );
        expect(unstored.rung, LadderRung.conversions);
        expect(unstored.offers, isEmpty);
      });

      test('the volume on the display is named at every rung, a silent one '
          'included, so the caller knows when to read the densities; nothing '
          'else is', () {
        expect(
          formatter.format(
            arbiter.arbitrate(pressed('2 yd yd yd'), stores).weighedVolume!,
          ),
          '2yd³',
        );
        final silent = arbiter.arbitrate(pressed('( 2 yd yd yd'), stores);
        expect(silent.rung, LadderRung.error);
        expect(formatter.format(silent.weighedVolume!), '2yd³');
        expect(
          arbiter
              .arbitrate(pressed('2 yd yd yd × 3 ft ='), stores)
              .weighedVolume,
          isNull,
          reason: 'the tape ends on an error chip, not on a volume',
        );
        final chained = arbiter.arbitrate(pressed('2 yd yd yd × 3'), stores);
        expect(chained.weighedVolume, isNull);
        expect(
          arbiter.arbitrate(pressed('2 yd yd'), stores).weighedVolume,
          isNull,
        );
        expect(
          arbiter
              .arbitrate(
                pressed('[Length] 2 yd [Width] 3 yd [Height] 4 yd'),
                stores,
              )
              .weighedVolume,
          isNull,
          reason: 'three sides make a volume answer, not a volume on display',
        );
      });

      test('a volume of zero weighs nothing, and the running total hides '
          'the weights of the volume being typed', () {
        final zero = arbiter.arbitrate(pressed('0 yd yd yd'), stores);
        expect(zero.offers, isEmpty);
        expect(zero.rung, LadderRung.conversions);

        final chained = arbiter.arbitrate(pressed('2 × 3 yd yd yd'), stores);
        expect(chained.rung, LadderRung.rules);
        expect(row(chained), ['Calc: 6yd³']);

        final continued = arbiter.arbitrate(
          pressed('1 yd yd yd').append(
            const ResultChip(
              key: Tape.calcKey,
              value: Volume(
                2.0 * Volume.cubicFeetPerCubicYard,
                unit: Unit.yard,
              ),
              operator: Operator.add,
            ),
          ),
          stores,
        );
        expect(row(continued), ['Calc: 3yd³']);
        expect(continued.weighedVolume, isNotNull);
      });
    });

    group('rung 4, the cost of the value on the display (Section 9, "Cost"; '
        'E1, CA-1067; decision tree rows 231, 237, 468 and 589)', () {
      const rates = [
        CostRate(unit: RateUnit.squareFoot, dollars: 12.3),
        CostRate(unit: RateUnit.cubicFoot, dollars: 6.5),
        CostRate(unit: RateUnit.cubicYard, dollars: 150),
        CostRate(unit: RateUnit.sheet, dollars: 14.5),
        CostRate(unit: RateUnit.thousandBoardFeet, dollars: 412),
      ];
      final priced = TradeStores(
        sheetSizes: stores.sheetSizes,
        masonrySizes: stores.masonrySizes,
        densities: stores.densities,
        rates: rates,
      );

      test('a Calc area leads with its cost at the ft² rate, at the '
          'implications rung, with its conversions on row 2 (row 231 case 1; '
          'row 332 case 2)', () {
        final arbitration = arbiter.arbitrate(
          pressed('2 0 0 ft × 8 0 ft ='),
          priced,
        );

        expect(arbitration.rung, LadderRung.implications);
        expect(row(arbitration), ['Cost: \$196,800.00']);
        expect(arbitration.offers.single.kind, StripOfferKind.cost);
        expect(
          arbitration.offers.single.cost,
          isA<MaterialCost>().having((cost) => cost.rate, 'rate', rates.first),
        );
        expect(arbitration.conversions, isNotEmpty);
        expect(
          arbitration.trace.last,
          const LadderStep(LadderRung.implications, applies: true),
        );
      });

      test('an accepted area keeps the rule answers first and the cost '
          'behind them, at the rules rung (row 237)', () {
        final sides = pressed('[Length] 2 0 ft [Height] 9 ft');
        final area = accepted(
          sides,
          arbiter.arbitrate(sides, priced).offers.first,
        );

        final arbitration = arbiter.arbitrate(area, priced);

        expect(arbitration.rung, LadderRung.tradeFollowOn);
        expect(row(arbitration).last, 'Cost: \$2,214.00');
        expect(
          row(arbitration).sublist(0, row(arbitration).length - 1),
          isNot(contains(startsWith('Cost'))),
        );
      });

      test('a typed volume offers its cost first and its weight after it '
          '(row 231 case 4: 1750.7yd³ costs \$262,605.00)', () {
        final arbitration = arbiter.arbitrate(
          pressed('1 7 5 0 . 7 yd yd yd'),
          priced,
        );

        expect(arbitration.rung, LadderRung.implications);
        expect(row(arbitration), [
          'Cost: \$262,605.00',
          'Weight: 3,545.17 ton',
        ]);
      });

      test('after a weight is accepted the other materials are offered first '
          'and the cost of the volume after them, and a second weight takes '
          'the place of the first (rule 4.4 step 2; walkthrough 20.3): 11yd³ '
          'costs \$1,650.00', () {
        final volume = pressed('1 1 yd yd yd');
        final weighed = accepted(
          volume,
          arbiter
              .arbitrate(volume, priced)
              .offers
              .firstWhere(
                (offer) => offer.kind == StripOfferKind.materialWeight,
              ),
        );

        final arbitration = arbiter.arbitrate(weighed, priced);

        expect(arbitration.rung, LadderRung.tradeFollowOn);
        expect(row(arbitration), [
          'Weight: 16.5 ton',
          'Weight: 14.85 ton',
          'Cost: \$1,650.00',
        ]);

        final gravel = accepted(weighed, arbitration.offers.first);

        expect(
          [
            for (final chip in gravel.chips)
              if (chip case ResultChip(:final key, :final value))
                '$key ${formatter.format(value)}',
          ],
          ['Weight 16.5 ton'],
        );
        expect(row(arbiter.arbitrate(gravel, priced)), [
          'Weight: 22.28 ton',
          'Weight: 14.85 ton',
          'Cost: \$1,650.00',
        ]);
      });

      test('an accepted sheet count is priced per sheet, behind the other '
          'sizes (row 468: 5.63 sheets are \$81.64)', () {
        final area = pressed('1 8 0 ft ft');
        final counted = accepted(
          area,
          arbiter.arbitrate(area, priced).offers.first,
        );

        final arbitration = arbiter.arbitrate(counted, priced);

        expect(arbitration.rung, LadderRung.tradeFollowOn);
        expect(row(arbitration), [
          'Drywall: 5.00 (48in x 108in)',
          'Drywall: 4.50 (48in x 120in)',
          'Cost: \$81.64',
        ]);
        expect(
          arbitration.offers.last.cost,
          isA<MaterialCost>().having(
            (cost) => cost.rate.unit,
            'unit',
            RateUnit.sheet,
          ),
        );
      });

      test('a result with no rate in the store offers no cost, nor does a '
          'cost itself, a length or a bare number (an in³ result, row 589, '
          'is CA-1568\'s: the tape answers in ft³ today)', () {
        for (final (keys, stores) in [
          ('2 0 0 ft × 8 0 ft =', stores),
          ('[Length] 2 2 ft', priced),
          ('7 8', priced),
        ]) {
          final arbitration = arbiter.arbitrate(pressed(keys), stores);
          expect(
            row(arbitration),
            isNot(contains(startsWith('Cost'))),
            reason: keys,
          );
        }
        final area = pressed('2 0 0 ft × 8 0 ft =');
        final cost = accepted(
          area,
          arbiter.arbitrate(area, priced).offers.first,
        );
        expect(row(arbiter.arbitrate(cost, priced)), isEmpty);
        expect(arbiter.arbitrate(cost, priced).rung, LadderRung.none);
      });

      test('a bare-number Calc is no sheet count, so 7 × 8 = 56 offers no '
          'cost at the sheet rate, never \$812.00 (row 589: a bare number has '
          'no rate)', () {
        final arbitration = arbiter.arbitrate(pressed('7 × 8 ='), priced);

        expect(row(arbitration), isNot(contains(startsWith('Cost'))));
      });

      group('while a chip that others follow is open for editing there is no '
          'Cost and no Weight, and both come back with the edit closed', () {
        Tape tapped(Tape tape, int index) => switch (tape.tapChip(index)) {
          TapeChanged(:final tape) => tape,
          _ => tape,
        };
        List<String> implied(Tape tape) => [
          for (final offer in row(arbiter.arbitrate(tape, priced)))
            if (offer.startsWith('Cost') || offer.startsWith('Weight')) offer,
        ];

        test('2ft² + 3ft² = offers \$61.50, nothing with either chip open, '
            'and \$61.50 after Update', () {
          final area = pressed('2 ft ft + 3 ft ft =');
          expect(implied(area), ['Cost: \$61.50']);
          for (final index in [0, 1]) {
            final editing = tapped(area, index);
            expect(editing.editing, isNotNull, reason: '$index');
            expect(implied(editing), isEmpty, reason: '$index');
            expect(implied(pressed('=', tape: editing)), [
              'Cost: \$61.50',
            ], reason: '$index');
            expect(implied(tapped(editing, index)), [
              'Cost: \$61.50',
            ], reason: '$index');
          }
        });

        test('2yd³ + 2yd³ = offers \$600.00 and 8.1 ton, nothing with 2yd³ '
            'open, and both after Update', () {
          final volume = pressed('2 yd yd yd + 2 yd yd yd =');
          expect(implied(volume), ['Cost: \$600.00', 'Weight: 8.1 ton']);
          final editing = tapped(volume, 0);
          expect(implied(editing), isEmpty);
          expect(arbiter.arbitrate(editing, priced).conversions, isNotEmpty);
          expect(implied(pressed('=', tape: editing)), [
            'Cost: \$600.00',
            'Weight: 8.1 ton',
          ]);
        });

        test('a volume with its weight accepted: the other materials and the '
            'cost wait while the volume is open', () {
          final volume = pressed('2 yd yd yd');
          final weighed = accepted(
            volume,
            arbiter.arbitrate(volume, stores).offers.single,
          );
          expect(implied(weighed), hasLength(3));
          expect(implied(tapped(weighed, 0)), isEmpty);
          expect(implied(tapped(tapped(weighed, 0), 0)), hasLength(3));
        });

        test('the last chip open for editing is the value on the display, so '
            'it keeps its offers', () {
          expect(implied(tapped(pressed('2 yd yd yd'), 0)), [
            'Cost: \$300.00',
            'Weight: 4.05 ton',
          ]);
        });

        test('the rule answers stay: Length 20ft open leaves Diagonal and '
            'Perimeter, without the \$2,214.00 of the Area', () {
          final area = areaAccepted();
          expect(implied(area), ['Cost: \$2,214.00']);
          expect(row(arbiter.arbitrate(tapped(area, 0), priced)), [
            'Diagonal: 21.93ft',
            'Perimeter: 58ft',
          ]);
        });
      });

      test('the cost hides under the running total and under silence, and '
          'the area typed so far is priced while it is being typed; an area '
          'answer that continues a chain, 100ft² + 80ft², is under the '
          'running total too', () {
        final chained = arbiter.arbitrate(
          pressed('2 0 0 ft × 8 0 ft = × 2'),
          priced,
        );
        expect(chained.rung, LadderRung.rules);
        expect(row(chained), isNot(contains(startsWith('Cost'))));

        final silent = arbiter.arbitrate(pressed('7 8 lbs ÷ 1 2 ft ='), priced);
        expect(silent.offers, isEmpty);

        final continued = arbiter.arbitrate(
          pressed('1 0 0 ft ft').append(
            const ResultChip(
              key: Tape.calcKey,
              value: Area(80.0 * Length.ticksPerFoot * Length.ticksPerFoot),
              operator: Operator.add,
            ),
          ),
          priced,
        );
        expect(row(continued).first, 'Calc: 180ft²');
        expect(row(continued), isNot(contains(startsWith('Cost'))));

        final typed = arbiter.arbitrate(pressed('1 8 0 ft ft'), priced);
        expect(row(typed).last, 'Cost: \$2,214.00');
        expect(row(typed).first, startsWith('Drywall'));
      });

      test('a typed value is priced as it shows, with no rounding: '
          '0.0741yd³ typed costs \$11.12, and 1.98yd³ costs \$297.00 '
          '(rows 624 and 625)', () {
        expect(
          row(arbiter.arbitrate(pressed('0 . 0 7 4 1 yd yd yd'), priced)).first,
          'Cost: \$11.12',
        );
        expect(
          row(arbiter.arbitrate(pressed('1 . 9 8 yd yd yd'), priced)).first,
          'Cost: \$297.00',
        );
      });

      test('a unit tap never changes the cost: 2ft³ with \$150.00/yd³ saved '
          'offers \$11.11, and still \$11.11 after Yards writes it in yd³, '
          'never \$10.50 (row 624, Case 4)', () {
        final linked = TradeStores(
          rates: const [
            CostRate(unit: RateUnit.cubicFoot, dollars: 150 / 27),
            CostRate(unit: RateUnit.cubicYard, dollars: 150),
          ],
        );
        final made = pressed('2 ft ft ft');
        final tapped = pressed('yd', tape: made);

        expect(row(arbiter.arbitrate(made, linked)).first, 'Cost: \$11.11');
        expect(row(arbiter.arbitrate(tapped, linked)).first, 'Cost: \$11.11');
        expect(
          arbiter.arbitrate(tapped, linked).offers.first.cost!.rate.unit,
          RateUnit.cubicFoot,
        );
      });

      test(
        'a volume that lands in yd³ is priced in yd³, the unit it was '
        'first shown in: 50 Feet Feet × 9 Feet = shows 16.67yd³ and '
        'offers 16.67yd³ × \$150.00 = \$2,500.50, still \$2,500.50 after '
        'Feet writes it as 450ft³, and the box of Width 30ft, Length 4ft, '
        'Height 4in lands 1.48yd³ that costs \$222.00 (rows 624 and 625)',
        () {
          final linked = TradeStores(
            rates: const [
              CostRate(unit: RateUnit.cubicFoot, dollars: 150 / 27),
              CostRate(unit: RateUnit.cubicYard, dollars: 150),
            ],
          );
          final calc = pressed('5 0 ft ft × 9 ft =');
          final inFeet = pressed('ft', tape: calc);
          final box = pressed('[Width] 3 0 ft [Length] 4 ft [Height] 4 in');
          final volume = arbiter
              .arbitrate(box, linked)
              .offers
              .firstWhere((offer) => offer.key == DeterministicRules.volumeKey);
          final slab = accepted(box, volume);

          expect(
            row(arbiter.arbitrate(calc, linked)).first,
            'Cost: \$2,500.50',
          );
          expect(
            arbiter.arbitrate(calc, linked).offers.first.cost!.rate.unit,
            RateUnit.cubicYard,
          );
          expect(
            row(arbiter.arbitrate(inFeet, linked)).first,
            'Cost: \$2,500.50',
          );
          expect(
            row(arbiter.arbitrate(slab, linked)),
            contains('Cost: \$222.00'),
          );
        },
      );

      test('under Metric a Calc volume in feet stays in ft³ and is priced '
          'there: 50 Feet Feet × 9 Feet = offers 450ft³ × \$6.50 = '
          '\$2,925.00', () {
        final linked = TradeStores(
          rates: const [
            CostRate(unit: RateUnit.cubicFoot, dollars: 6.5),
            CostRate(unit: RateUnit.cubicYard, dollars: 150),
          ],
        );
        final calc = pressed(
          '5 0 ft ft × 9 ft =',
          tape: const Tape(
            preferences: CalculatorPreferences(
              system: MeasurementSystem.metric,
            ),
          ),
        );

        expect(row(arbiter.arbitrate(calc, linked)).first, 'Cost: \$2,925.00');
      });

      test('board feet are priced per thousand and never weighed (S54: 56bf '
          'costs \$23.07; decision tree row 680: 50 Bd Ft = offers its cost '
          'and no weight)', () {
        expect(row(arbiter.arbitrate(pressed('5 6 bf'), priced)), [
          'Cost: \$23.07',
        ]);
        expect(row(arbiter.arbitrate(pressed('5 0 bf ='), priced)), [
          'Cost: \$20.60',
        ]);
      });
    });

    group('the conversions, the rung below the rules, and the placeholder '
        '(rule 4.4; terms 2.11 and 2.12)', () {
      test('row 660: 217.8 Feet Feet, 21.78 Feet × 10 Feet = and 1 Foot × '
          '217.8 Feet = offer 0.005acre, and 217.79ft² offers no acre', () {
        for (final (keys, acre) in const [
          ('2 1 7 . 8 ft ft', ['0.005acre']),
          ('2 1 . 7 8 ft × 1 0 ft =', ['0.005acre']),
          ('1 ft × 2 1 7 . 8 ft =', ['0.005acre']),
          ('2 1 7 . 7 9 ft ft', <String>[]),
          ('2 1 . 7 7 9 ft × 1 0 ft =', <String>[]),
        ]) {
          expect(
            [
              for (final value
                  in arbiter.arbitrate(pressed(keys), stores).conversions)
                if (value case Area(unit: Unit.acre)) formatter.format(value),
            ],
            acre,
            reason: keys,
          );
        }
      });

      test('a single finished value has its other units on row 2 and '
          'nothing on row 1 (rows 329 and 332): 22ft, 264in, a weight, an '
          'area and a result alike', () {
        for (final (keys, expected) in [
          ('[Length] 2 2 ft', ['264in', '7.33yd', '6.71m']),
          ('2 6 4 in', ['22ft 0in', '6,706mm']),
          ('7 8 lbs', ['35.38kg', '0.04 ton']),
          (
            '2 0 0 ft × 8 0 ft =',
            ['1,777.78yd²', '2,304,000in²', '1,486.45m²', '0.3673acre'],
          ),
        ]) {
          final arbitration = arbiter.arbitrate(pressed(keys), stores);

          expect(
            [
              for (final value in arbitration.conversions)
                formatter.format(value),
            ],
            expected,
            reason: keys,
          );
          expect(arbitration.rung, LadderRung.conversions, reason: keys);
          expect(arbitration.showsPlaceholder, isFalse, reason: keys);
          expect(
            arbitration.trace.last,
            const LadderStep(LadderRung.conversions, applies: true),
            reason: keys,
          );
        }
      });

      test('the conversions follow the System of units: a metric area under '
          'Imperial offers ft² and yd², and under Metric in² too (CA-1073, '
          '6 December 2026, item 3; S349)', () {
        List<String> rowTwo(Tape tape) => [
          for (final value in arbiter.arbitrate(tape, stores).conversions)
            formatter.format(value),
        ];
        const keys = '4 . 2 m × 3 . 6 m =';

        expect(rowTwo(pressed(keys)), ['162.75ft²', '18.08yd²']);
        expect(
          rowTwo(
            pressed(
              keys,
              tape: const Tape(
                preferences: CalculatorPreferences(
                  system: MeasurementSystem.metric,
                ),
              ),
            ),
          ),
          ['162.75ft²', '18.08yd²', '23,436.05in²'],
        );
      });

      test('the conversions are read at every rung, so row 2 stays under '
          'the rule answers, and the value being typed is the one converted '
          'once it is complete', () {
        final rules = arbiter.arbitrate(
          pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in'),
          stores,
        );
        expect(rules.rung, LadderRung.rules);
        expect(
          [for (final value in rules.conversions) formatter.format(value)],
          ['224in', '5.69m'],
        );

        final unfinished = arbiter.arbitrate(
          pressed('[Length] 2 2 ft [Width] 1 8 ft 8'),
          stores,
        );
        expect(unfinished.conversions, isEmpty);
      });

      test('a typed angle, a number under Pitch and a pitch answer offer no '
          'conversion (Section 8; term 2.14)', () {
        for (final keys in [
          '[Pitch] 8 . 4 5',
          '[Pitch] 8 in',
          '[SIN] 3 0',
          '3 0 [DMS]',
          '3 0 . 1 5 . 0 0',
        ]) {
          final arbitration = arbiter.arbitrate(pressed(keys), stores);

          expect(arbitration.conversions, isEmpty, reason: keys);
        }
        final pitch = pressed('[Rise] 6 in [Run] 1 2 in');
        for (final offer in arbiter.arbitrate(pitch, stores).offers) {
          if (DeterministicRules.isPitchKey(offer.key)) {
            expect(
              arbiter.arbitrate(accepted(pitch, offer), stores).conversions,
              isEmpty,
              reason: '${offer.key} in degrees has a D:M:S spelling',
            );
          }
        }
      });

      test('a function key pressed with nothing typed under it shows the '
          'placeholder, as on #1080: the remembered values are G3\'s drawer '
          '(CA-1074), and rule 4.4 ends "Otherwise the placeholder"; beside '
          'the answers the rules keep the row', () {
        for (final keys in ['[Height]', '[Length] 1 2 ft [Width]']) {
          final alone = arbiter.arbitrate(pressed(keys), stores);
          expect(alone.rung, LadderRung.none, reason: keys);
          expect(alone.showsPlaceholder, isTrue, reason: keys);
          expect(
            alone.trace.last,
            const LadderStep(LadderRung.conversions, applies: false),
            reason: keys,
          );
        }

        final beside = arbiter.arbitrate(
          pressed('[Length] 2 2 ft [Width] 1 8 ft [Height]'),
          stores,
        );
        expect(beside.rung, LadderRung.rules);
        expect(beside.showsPlaceholder, isFalse);
      });
    });

    test('the arbiter is a pure function: the same tape is the same '
        'arbitration, every time, and another tape is another (requirement '
        'R5)', () {
      final tape = pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in');

      expect(arbiter.arbitrate(tape, stores), arbiter.arbitrate(tape, stores));
      expect(
        arbiter.arbitrate(tape, stores),
        isNot(
          arbiter.arbitrate(pressed('[Length] 2 2 ft [Width] 1 8 ft'), stores),
        ),
      );
      expect(
        arbiter.arbitrate(areaAccepted(), stores),
        isNot(arbiter.arbitrate(areaAccepted(), const TradeStores())),
        reason: 'other stores are another arbitration',
      );
      expect(const Arbiter(), const Arbiter());
    });

    test('the stores name the sizes a trade counts by', () {
      expect(stores.sizesFor(Trade.drywall), stores.sheetSizes);
      expect(stores.sizesFor(Trade.masonry), stores.masonrySizes);
      expect(stores, isNot(const TradeStores()));
    });
  });
}
