import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();
  const trades = Trades();

  const squareFoot = CostRate(unit: RateUnit.squareFoot, dollars: 12.3);
  const sheet = CostRate(unit: RateUnit.sheet, dollars: 14.5);

  Tape changed(TapeOutcome? outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  Tape pressed(String keys, {Tape tape = const Tape()}) {
    var current = tape;
    for (final key in keys.split(' ')) {
      current = changed(switch (key) {
        'ft' => current.pressUnit(
          Unit.foot,
          holdsLengthOnly: LengthOnlyKeys.all.contains(
            switch (current.beingTyped) {
              final chip? => chip.key,
              null => null,
            },
          ),
        ),
        'yd' => current.pressUnit(Unit.yard),
        'in' => current.pressUnit(Unit.inch),
        'm' => current.pressUnit(Unit.metre),
        'mm' => current.pressUnit(Unit.millimetre),
        'bf' => current.pressUnit(Unit.boardFoot),
        'ac' => current.pressUnit(Unit.acre),
        'lbs' => current.pressUnit(Unit.pound),
        '×' => current.pressOperator(Operator.multiply),
        '=' => current.pressEquals(),
        '⌫' => current.backspace(),
        _ when key.startsWith('tap:') => current.tapChip(
          int.parse(key.substring(4)),
        ),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
          keyWantsUnit: true,
        ),
        _ => current.typeDigit(key),
      });
    }
    return current;
  }

  List<String> texts(Tape tape) => [
    for (final chip in tape.chips)
      switch (chip) {
        ValueChip(:final key, :final operator, :final entry) => [
          if (operator case final op?) op.symbol,
          ?key,
          entry.text,
        ].join(),
        ResultChip(:final key, :final value) =>
          '$key${formatter.format(value)}',
        ErrorChip(:final error) => error.name,
        BracketChip(:final expression) => expression,
      },
  ];

  /// [tape] with the value it ends on priced at [rate] and the cost
  /// landed, as a tap on the Cost chip lands it.
  Tape costed(Tape tape, CostRate rate, {bool isSheetCount = false}) {
    final value = switch (tape.pricedChip) {
      ResultChip(:final value) => value,
      final ValueChip chip => chip.value(tape.parser)!,
      _ => throw StateError('nothing to price'),
    };
    final cost = trades.costFor(value, [rate], isSheetCount: isSheetCount)!;
    return changed(tape.landAnswer(MaterialCost.key, cost.cost, rate: rate));
  }

  Tape counted(Tape tape) {
    final size = PieceSize(
      width: const Length(48 * Length.ticksPerInch, unit: Unit.inch),
      height: const Length(96 * Length.ticksPerInch, unit: Unit.inch),
    );
    final count = trades.countsFor(Trade.drywall, tape.countedArea!, [
      size,
    ]).single;
    return changed(
      tape.landAnswer(Trade.drywall.resultKey, count.value, size: size),
    );
  }

  CostRate rateOf(Tape tape) => (tape.chips.last as ResultChip).rate!;

  group('Tape.landAnswer with a rate (Section 9, "Cost"; rule 4.7)', () {
    test('an accepted cost carries the rate it was priced at, and a result '
        'landed without one carries none (walkthrough 20.1)', () {
      final tape = costed(pressed('2 0 0 ft × 8 0 ft ='), squareFoot);

      expect(texts(tape), [
        '200ft',
        '×80ft',
        'Calc16,000ft²',
        'Cost\$196,800.00',
      ]);
      expect(rateOf(tape), squareFoot);
      expect((tape.chips[2] as ResultChip).rate, isNull);
    });

    test('a cost accepted while a chip is being edited lands with its rate '
        'too, behind the edit it closes', () {
      final area = pressed('2 0 0 ft × 8 0 ft =');
      final open = pressed('tap:0', tape: area);
      final cost = trades.costFor((area.chips.last as ResultChip).value, [
        squareFoot,
      ])!;

      final landed = changed(
        open.landAnswer(MaterialCost.key, cost.cost, rate: squareFoot),
      );

      expect(landed.editing, isNull);
      expect(rateOf(landed), squareFoot);
    });
  });

  group('Tape.withLastCostAt: the pills recompute the cost in place '
      '(walkthroughs 20.1 and 20.2; decision tree rows 234 and 235)', () {
    test('the rate: \$12.30/ft² to \$15.00/ft² makes \$196,800.00 '
        '\$240,000.00, and the cost carries the new rate from then on', () {
      final tape = costed(pressed('2 0 0 ft × 8 0 ft ='), squareFoot);

      final repriced = tape.withLastCostAt(squareFoot.copyWith(dollars: 15))!;

      expect(texts(repriced).last, 'Cost\$240,000.00');
      expect(rateOf(repriced), squareFoot.copyWith(dollars: 15));
      expect(texts(repriced).sublist(0, 3), texts(tape).sublist(0, 3));
      expect(repriced.chips, hasLength(tape.chips.length));
    });

    test('the waste: 7% on 1750.7yd³ at \$150.00 makes \$280,987.35', () {
      const cubicYard = CostRate(unit: RateUnit.cubicYard, dollars: 150);
      final tape = costed(pressed('1 7 5 0 . 7 yd yd yd'), cubicYard);
      expect(texts(tape).last, 'Cost\$262,605.00');

      final wasted = tape.withLastCostAt(cubicYard.copyWith(wastePercent: 7))!;

      expect(texts(wasted).last, 'Cost\$280,987.35');
    });

    test('a sheet count\'s cost is made again from the count it shows at the '
        'new per-sheet rate: 5.63 sheets at \$10.00 are \$56.30 (row 464)', () {
      final tape = costed(
        counted(pressed('1 8 0 ft ft')),
        sheet,
        isSheetCount: true,
      );
      expect(texts(tape).last, 'Cost\$81.64');

      final repriced = tape.withLastCostAt(sheet.copyWith(dollars: 10))!;

      expect(texts(repriced).last, 'Cost\$56.30');
    });

    test('a typed value is priced again as it was typed: 0.0741yd³ at '
        '\$300.00/yd³ is \$22.23, never the \$21.00 of 0.07yd³ (row 624)', () {
      const yards = CostRate(unit: RateUnit.cubicYard, dollars: 150);
      final typed = pressed('0 . 0 7 4 1 yd yd yd');
      final value = typed.chips.last as ValueChip;
      final cost = trades.costFor(value.value(typed.parser)!, const [
        yards,
      ], isTyped: true)!;
      final landed = changed(
        typed.landAnswer(MaterialCost.key, cost.cost, rate: yards),
      );

      final repriced = landed.withLastCostAt(yards.copyWith(dollars: 300))!;

      expect(texts(landed).last, 'Cost\$11.12');
      expect(texts(repriced).last, 'Cost\$22.23');
    });

    test('a volume that landed in yd³ is priced again in yd³: 16.67yd³ at '
        '\$300.00/yd³ is \$5,001.00; under Metric the same 450ft³ stays in '
        'ft³, \$6.50/ft³ to \$7.00/ft³ makes \$2,925.00 \$3,150.00 (rows '
        '624 and 625)', () {
      const yards = CostRate(unit: RateUnit.cubicYard, dollars: 150);
      const feet = CostRate(unit: RateUnit.cubicFoot, dollars: 6.5);
      final imperial = costed(pressed('5 0 ft ft × 9 ft ='), yards);
      final metric = costed(
        pressed(
          '5 0 ft ft × 9 ft =',
          tape: const Tape(
            preferences: CalculatorPreferences(
              system: MeasurementSystem.metric,
            ),
          ),
        ),
        feet,
      );

      expect(texts(imperial).last, 'Cost\$2,500.50');
      expect(
        texts(imperial.withLastCostAt(yards.copyWith(dollars: 300))!).last,
        'Cost\$5,001.00',
      );
      expect(
        texts(metric.withLastCostAt(feet.copyWith(dollars: 7))!).last,
        'Cost\$3,150.00',
      );
    });

    test('a rate per another unit, or one that prices nothing, is refused, '
        'and so is a tape that does not end on a cost', () {
      final tape = costed(pressed('2 0 0 ft × 8 0 ft ='), squareFoot);

      expect(
        tape.withLastCostAt(
          const CostRate(unit: RateUnit.cubicYard, dollars: 15),
        ),
        isNull,
      );
      expect(
        costed(
          pressed('5 0 ft ft × 9 ft ='),
          const CostRate(unit: RateUnit.cubicYard, dollars: 150),
        ).withLastCostAt(
          const CostRate(unit: RateUnit.cubicFoot, dollars: 6.5),
        ),
        isNull,
        reason: 'the cost states its rate per yd³, and a pill keeps the unit',
      );
      expect(tape.withLastCostAt(squareFoot.copyWith(dollars: -1)), isNull);
      expect(
        tape.withLastCostAt(squareFoot.copyWith(wastePercent: -1)),
        isNull,
      );
      expect(pressed('2 0 0 ft × 8 0 ft =').withLastCostAt(squareFoot), isNull);
      expect(const Tape().withLastCostAt(squareFoot), isNull);
    });

    test('a tape that ends on a result with no rate, a sheet count after '
        '180ft², is refused, though the area before the count could be '
        'priced: only a cost is made again', () {
      final count = counted(pressed('1 8 0 ft ft'));

      expect(count.withLastCostAt(squareFoot), isNull);
      expect(count.withLastCostAt(sheet), isNull);
    });

    test('two costs of the same amount at different rates are different '
        'chips, so a rate edit that leaves the amount alone still changes '
        'what the tape holds', () {
      const amount = Money(1230000);
      const atFeet = ResultChip(
        key: MaterialCost.key,
        value: amount,
        rate: squareFoot,
      );
      final atWaste = ResultChip(
        key: MaterialCost.key,
        value: amount,
        rate: squareFoot.copyWith(dollars: 12.3, wastePercent: 0.0001),
      );

      expect(atFeet, isNot(atWaste));
      expect(
        atFeet,
        isNot(const ResultChip(key: MaterialCost.key, value: amount)),
      );
      expect(
        atFeet,
        const ResultChip(
          key: MaterialCost.key,
          value: amount,
          rate: squareFoot,
        ),
      );
    });
  });

  group('a cost after a reopened chip recomputes (rule 4.8; Section 5.5)', () {
    test('editing 200ft to 100ft re-prices the Calc area at the same rate: '
        '\$196,800.00 reads \$98,400.00', () {
      final tape = costed(pressed('2 0 0 ft × 8 0 ft ='), squareFoot);

      final edited = pressed('tap:0 ⌫ ⌫ ⌫ ⌫ 1 0 0 ft tap:0', tape: tape);

      expect(texts(edited), [
        '100ft',
        '×80ft',
        'Calc8,000ft²',
        'Cost\$98,400.00',
      ]);
      expect(rateOf(edited), squareFoot);
    });

    test('an edit that leaves no priced value before the cost takes the '
        'cost away: 200ft × 80 is a length, which has no cost', () {
      final tape = costed(pressed('2 0 0 ft × 8 0 ft ='), squareFoot);

      final edited = changed(pressed('tap:1 ⌫ ⌫ ⌫ 8 0', tape: tape).tapChip(1));

      expect(texts(edited), ['200ft', '×80', 'Calc16000ft 0in']);
      expect(
        edited.chips.whereType<ResultChip>().map((c) => c.key),
        isNot(contains(MaterialCost.key)),
      );
    });

    test('an edit that carries the volume across one cubic yard keeps the '
        'rate its pills state and prices the number on screen: 18ft³ at '
        '\$6.50/ft³ is \$117.00, and 36ft³, shown as 1.33yd³, is '
        '1.33 × 27 × \$6.50 = \$233.42', () {
      const cubicFoot = CostRate(unit: RateUnit.cubicFoot, dollars: 6.5);
      final tape = costed(pressed('9 ft ft × 2 ft ='), cubicFoot);

      final edited = pressed('tap:1 ⌫ ⌫ 4 ft tap:1', tape: tape);

      expect(texts(tape), ['9ft²', '×2ft', 'Calc18ft³', 'Cost\$117.00']);
      expect(texts(edited), ['9ft²', '×4ft', 'Calc1.33yd³', 'Cost\$233.42']);
      expect(rateOf(edited), cubicFoot);
    });

    test('an edit that takes the volume under one cubic yard prices the ft³ '
        'on screen at the yd³ rate: 3ft × 3ft × 1ft is 9ft³ and costs '
        '9 ÷ 27 × \$150.00 = \$50.00, and 50ft² × 0.5ft is 25ft³ and costs '
        '\$138.89', () {
      const cubicYard = CostRate(unit: RateUnit.cubicYard, dollars: 150);
      final box = costed(pressed('3 ft × 3 ft × 3 ft ='), cubicYard);
      final slab = costed(pressed('5 0 ft ft × 9 ft ='), cubicYard);

      final lower = pressed('tap:2 ⌫ ⌫ 1 ft tap:2', tape: box);
      final thinner = pressed('tap:1 ⌫ ⌫ 0 . 5 ft tap:1', tape: slab);

      expect(texts(lower).skip(3), ['Calc9ft³', 'Cost\$50.00']);
      expect(texts(thinner).skip(2), ['Calc25ft³', 'Cost\$138.89']);
      expect(rateOf(lower), cubicYard);
    });

    test('an edit made after a new System of units keeps the rate and prices '
        'the number on screen: 16.67yd³ costs \$2,500.50 at \$150.00/yd³, '
        'and once Metric writes the answer in ft³ 450ft³ costs \$2,500.00 '
        'and 225ft³ \$1,250.00', () {
      const cubicYard = CostRate(unit: RateUnit.cubicYard, dollars: 150);
      const metric = CalculatorPreferences(system: MeasurementSystem.metric);
      final tape = costed(pressed('5 0 ft ft × 9 ft ='), cubicYard);

      final untouched = pressed(
        'tap:1 tap:1',
        tape: tape.withPreferences(metric),
      );
      final halved = pressed(
        'tap:0 ⌫ ⌫ ⌫ ⌫ 2 5 ft ft tap:0',
        tape: tape.withPreferences(metric),
      );

      expect(texts(tape).last, 'Cost\$2,500.50');
      expect(texts(untouched).skip(2), ['Calc450ft³', 'Cost\$2,500.00']);
      expect(texts(halved).skip(2), ['Calc225ft³', 'Cost\$1,250.00']);
      expect(rateOf(halved), cubicYard);
    });

    test('an edit of an answer that a unit key wrote in board feet or in '
        'acres prices the number on screen: 10bf at \$6.50/ft³ costs \$5.42, '
        'and 0.2548acre at \$12.30/ft² costs \$136,518.78', () {
      const cubicFoot = CostRate(unit: RateUnit.cubicFoot, dollars: 6.5);
      final board = costed(pressed('2 in × 6 in × 5 ft = bf'), cubicFoot);
      final lot = costed(pressed('1 0 0 ft × 1 0 0 ft = ac'), squareFoot);

      final longer = pressed('tap:2 ⌫ ⌫ 1 0 ft tap:2', tape: board);
      final wider = pressed('tap:1 ⌫ ⌫ ⌫ ⌫ 1 1 1 ft tap:1', tape: lot);

      expect(texts(longer).skip(3), ['Calc10bf', 'Cost\$5.42']);
      expect(texts(wider).skip(2), ['Calc0.2548acre', 'Cost\$136,518.78']);
    });

    test('an area that an edit moves to acres is priced in its own unit, and '
        'not by the rounded acres: 40000ft × 1000ft at \$0.10/ft² is '
        '\$4,000,000.00, and \$400,000.00 again once it is 4000ft '
        '(CA-1571)', () {
      const cheap = CostRate(unit: RateUnit.squareFoot, dollars: 0.1);
      final tape = costed(pressed('4 0 0 0 ft × 1 0 0 0 ft ='), cheap);

      final large = pressed('tap:0 ⌫ 0 ft tap:0', tape: tape);
      final small = pressed('tap:0 ⌫ ⌫ ft tap:0', tape: large);

      expect(texts(large).skip(2), ['Calc918.2736acre', 'Cost\$4,000,000.00']);
      expect(texts(small).skip(2), ['Calc4,000,000ft²', 'Cost\$400,000.00']);
    });

    test(
      'an area over the limit in ft² whose acre the user picked is priced '
      'in ft² after an edit too, as its offer is: \$8,000,000.00 (CA-1571)',
      () {
        const cheap = CostRate(unit: RateUnit.squareFoot, dollars: 0.1);
        final tape = costed(
          pressed('4 0 0 0 0 ft × 1 0 0 0 ft = yd ac'),
          cheap,
        );

        final edited = pressed(
          'tap:0 ⌫ ⌫ ⌫ ⌫ ⌫ ⌫ 8 0 0 0 0 ft tap:0',
          tape: tape,
        );

        expect(texts(tape).skip(2), ['Calc918.2736acre', 'Cost\$4,000,000.00']);
        expect(texts(edited).skip(2), [
          'Calc1,836.5473acre',
          'Cost\$8,000,000.00',
        ]);
      },
    );

    test('an area over the limit in mm² is priced by the m² on screen, on the '
        'strip and after an edit: 23.43m² at \$132.00/m² is \$3,092.76, and '
        '31.24m² is \$4,123.68 (CA-1571)', () {
      const metric = CostRate(unit: RateUnit.squareMetre, dollars: 132);
      final tape = costed(pressed('3 m × 7 8 1 1 mm ='), metric);
      final edited = pressed('tap:0 ⌫ ⌫ 4 m tap:0', tape: tape);

      expect(texts(tape).skip(2), ['Calc23.43m²', 'Cost\$3,092.76']);
      expect(texts(edited).skip(2), ['Calc31.24m²', 'Cost\$4,123.68']);
    });

    test('a volume over the limit in ft³ that lands in yd³ is priced by the '
        'yd³ on screen after an edit too: 1,003,333.33yd³ at \$1.00/yd³ '
        '(decision tree row 624)', () {
      const cubicYard = CostRate(unit: RateUnit.cubicYard, dollars: 1);
      final tape = costed(
        pressed('3 0 0 ft × 3 0 0 ft × 3 0 0 ft ='),
        cubicYard,
      );

      final edited = pressed('tap:0 ⌫ ⌫ 1 ft tap:0', tape: tape);

      expect(texts(edited).skip(3), [
        'Calc1,003,333.33yd³',
        'Cost\$1,003,333.33',
      ]);
    });

    test('an area edited into another unit is priced by the number on screen, '
        'counted in the unit of the rate: 9ft² at \$12.30/ft² is \$110.70, '
        'and 1yd² the same', () {
      final tape = costed(pressed('9 ft ft'), squareFoot);

      final edited = pressed('tap:0 ⌫ ⌫ ⌫ 1 yd yd tap:0', tape: tape);

      expect(texts(edited), ['1yd²', 'Cost\$110.70']);
    });

    test(
      'an edit into another kind of quantity takes the cost away: a '
      'volume, or lumber, has no price per square foot or per cubic foot',
      () {
        const cubicFoot = CostRate(unit: RateUnit.cubicFoot, dollars: 6.5);
        final area = costed(pressed('9 ft ft'), squareFoot);
        final volume = costed(pressed('9 ft ft ft'), cubicFoot);

        expect(texts(pressed('tap:0 ⌫ ⌫ ⌫ 9 ft ft ft tap:0', tape: area)), [
          '9ft³',
        ]);
        expect(texts(pressed('tap:0 ⌫ ⌫ ⌫ ⌫ 9 bf tap:0', tape: volume)), [
          '9bf',
        ]);
      },
    );

    test('a count\'s cost follows the count when the area before both is '
        'edited: 180ft² to 90ft² halves the sheets and the cost', () {
      final tape = costed(
        counted(pressed('1 8 0 ft ft')),
        sheet,
        isSheetCount: true,
      );

      final edited = pressed('tap:0 ⌫ ⌫ ⌫ ⌫ ⌫ 9 0 ft ft tap:0', tape: tape);

      expect(texts(edited), ['90ft²', 'Number of sheets2.81', 'Cost\$40.75']);
    });
  });

  test('while an earlier chip is still open the cost follows the answer the '
      'edit makes again, not the chip being typed: 5ft × 2ft = at \$12.30/ft² '
      'reads \$147.60 as soon as 5ft is 6ft (rule 4.8)', () {
    final tape = costed(pressed('5 ft × 2 ft ='), squareFoot);
    expect(texts(tape).last, 'Cost\$123.00');

    final open = pressed('tap:0 ⌫ ⌫ 6 ft', tape: tape);

    expect(open.editing, isNotNull);
    expect(texts(open), ['6ft', '×2ft', 'Calc12ft²', 'Cost\$147.60']);
  });

  group('a weight after a reopened chip is weighed again, as a cost is '
      'priced again (rules 4.7 and 4.8; Section 9, "Weight")', () {
    const concrete = NamedDensity(name: 'concrete', poundsPerCubicYard: 4050);
    const cubicYard = CostRate(unit: RateUnit.cubicYard, dollars: 150);

    Tape weighed(Tape tape) {
      final volume = switch (tape.chips.last) {
        ResultChip(value: final Volume volume) => volume,
        final ValueChip chip => chip.value(tape.parser)! as Volume,
        _ => throw StateError('nothing to weigh'),
      };
      final weight = trades
          .weightsFor(
            volume,
            [concrete],
            system: tape.preferences.system,
            isTyped: tape.chips.last is ValueChip,
          )
          .single;
      return changed(
        tape.landAnswer(MaterialWeight.key, weight.weight, density: concrete),
      );
    }

    test('an accepted weight carries the material it was weighed as and '
        'survives a chip before it opened and closed: 2yd³ stays 4.05 ton '
        'of concrete', () {
      final tape = weighed(pressed('2 yd yd yd'));

      final reopened = pressed('tap:0 tap:0', tape: tape);

      expect(texts(reopened), ['2yd³', 'Weight4.05 ton']);
      expect((reopened.chips.last as ResultChip).density, concrete);
    });

    test('a weight accepted while a chip is being edited lands with its '
        'material too, behind the edit it closes, and two weights of the same '
        'amount as different materials are different chips', () {
      final open = pressed('2 yd yd yd tap:0');
      final weight = trades.weightsFor(
        (open.chips.single as ValueChip).value(open.parser)! as Volume,
        [concrete],
        system: open.preferences.system,
      ).single;

      final landed = changed(
        open.landAnswer(MaterialWeight.key, weight.weight, density: concrete),
      );

      expect(landed.editing, isNull);
      expect((landed.chips.last as ResultChip).density, concrete);
      expect(
        ResultChip(
          key: MaterialWeight.key,
          value: weight.weight,
          density: concrete,
        ),
        isNot(
          ResultChip(
            key: MaterialWeight.key,
            value: weight.weight,
            density: const NamedDensity(
              name: 'gravel',
              poundsPerCubicYard: 4050,
            ),
          ),
        ),
      );
    });

    test('editing the volume weighs the new one as the same material: 2yd³ '
        'to 4yd³ makes 4.05 ton 8.1 ton', () {
      final tape = weighed(pressed('2 yd yd yd'));

      final edited = pressed('tap:0 ⌫ ⌫ ⌫ ⌫ 4 yd yd yd tap:0', tape: tape);

      expect(texts(edited), ['4yd³', 'Weight8.1 ton']);
      expect((edited.chips.last as ResultChip).density, concrete);
    });

    test('a typed volume is weighed again as it was typed: 2yd³ to 2.005yd³ '
        'makes 4.05 ton 4.06 ton', () {
      final tape = weighed(pressed('2 yd yd yd'));

      final edited = pressed(
        'tap:0 ⌫ ⌫ ⌫ ⌫ 2 . 0 0 5 yd yd yd tap:0',
        tape: tape,
      );

      expect(texts(edited), ['2.005yd³', 'Weight4.06 ton']);
    });

    test('an answer is weighed again as it reads: 4yd³ × 1 = edited to '
        '2.0049yd³ makes 8.1 ton 4.05 ton, never the 4.06 ton of the 2.0049yd³ '
        'behind its 2yd³', () {
      final volume = pressed('4 yd yd yd × 1 =');
      final weight = trades.weightsFor(
        (volume.chips.last as ResultChip).value as Volume,
        [concrete],
        system: volume.preferences.system,
      ).single;
      final landed = changed(
        volume.landAnswer(MaterialWeight.key, weight.weight, density: concrete),
      );
      expect(texts(landed).last, 'Weight8.1 ton');

      final edited = pressed(
        'tap:0 ⌫ ⌫ ⌫ ⌫ 2 . 0 0 4 9 yd yd yd tap:0',
        tape: landed,
      );

      expect(texts(edited), ['2.0049yd³', '×1', 'Calc2yd³', 'Weight4.05 ton']);
    });

    test('another material accepted right after a weight takes its place, so '
        'the tape holds one Weight (walkthrough 20.3)', () {
      const gravel = NamedDensity(name: 'gravel', poundsPerCubicYard: 3000);
      final concreteFirst = weighed(pressed('1 1 yd yd yd'));
      final weight = trades
          .weightsFor(
            (concreteFirst.chips.first as ValueChip).value(
                  concreteFirst.parser,
                )!
                as Volume,
            [gravel],
            system: MeasurementSystem.imperial,
            isTyped: true,
          )
          .single;

      final landed = changed(
        concreteFirst.landAnswer(
          MaterialWeight.key,
          weight.weight,
          density: gravel,
        ),
      );

      expect(texts(concreteFirst), ['11yd³', 'Weight22.28 ton']);
      expect(texts(landed), ['11yd³', 'Weight16.5 ton']);
      expect((landed.chips.last as ResultChip).density, gravel);
    });

    test('a weight that an edit takes above 19,999,999.99 ton stays as Too '
        'large, nothing is named as removed, and the edit taken back brings '
        'the number back (decision tree row 804)', () {
      final tape = weighed(pressed('9 0 0 0 0 0 0 yd yd yd × 1 ='));

      final closed =
          pressed(
                'tap:0 ${'⌫ ' * 10}9 9 9 9 9 9 9 yd yd yd',
                tape: tape,
              ).tapChip(0)
              as TapeChanged;
      final back = pressed(
        'tap:0 ${'⌫ ' * 10}9 0 0 0 0 0 0 yd yd yd tap:0',
        tape: closed.tape,
      );

      expect(texts(tape).last, 'Weight18,225,000 ton');
      expect(texts(closed.tape), [
        '9999999yd³',
        '×1',
        'Calc9,999,999yd³',
        'outOfRange',
      ]);
      expect(closed.removed, isEmpty);
      expect(closed.notice, isNull);
      expect(back.chips, tape.chips);
    });

    test('a cost after a weight that is Too large keeps its price, and '
        'follows the volume before the weight', () {
      final heavy = weighed(pressed('9 0 0 0 0 0 0 yd yd yd × 1 ='));
      final tape = costed(heavy, cubicYard);

      final edited = pressed('tap:1 ⌫ 1 . 1 tap:1', tape: tape);

      expect(texts(edited).skip(2), [
        'Calc9,900,000yd³',
        'outOfRange',
        'Cost\$1.5B',
      ]);
    });

    test('a weight and a cost of a value that an edit takes over the limit '
        'are Too large with it, and come back with it at the same density '
        'and price (rule 4.8; decision tree rows 665 and 803)', () {
      const cheap = CostRate(
        unit: RateUnit.cubicYard,
        dollars: 0.01,
        wastePercent: 7,
      );
      final volume = pressed('9 0 0 0 0 0 0 yd yd yd × 1 =');

      for (final tape in [weighed(volume), costed(volume, cheap)]) {
        final closed =
            pressed('tap:1 ⌫ 3', tape: tape).tapChip(1) as TapeChanged;

        expect(texts(closed.tape).skip(2), ['outOfRange', 'outOfRange']);
        expect(closed.removed, isEmpty);
        expect(closed.notice, isNull);
        expect(pressed('tap:1 ⌫ 1 tap:1', tape: closed.tape).chips, tape.chips);
      }
    });

    test('a weight that a unit key wrote in lbs comes back in lbs after it '
        'was Too large (rule 4.8)', () {
      final tape = pressed('lbs', tape: weighed(pressed('2 yd yd yd × 1 =')));

      final large = pressed('tap:1 ⌫ 9 9 9 9 9 9 9 tap:1', tape: tape);
      final back = pressed('tap:1 ${'⌫ ' * 7}1 tap:1', tape: large);

      expect(texts(tape).last, 'Weight8,100lbs');
      expect(texts(large).last, 'outOfRange');
      expect(back.chips, tape.chips);
    });

    test('a new System of units keeps what a cost, a weight and a count were '
        'made from, so an edit after it makes them again', () {
      const metric = CalculatorPreferences(system: MeasurementSystem.metric);
      final cost = costed(pressed('2 0 0 ft × 8 0 ft ='), squareFoot);
      final weight = weighed(pressed('2 yd yd yd'));
      final count = counted(pressed('1 8 0 ft ft'));

      expect(rateOf(cost.withPreferences(metric)), squareFoot);
      expect(
        texts(
          pressed(
            'tap:0 ⌫ ⌫ ⌫ ⌫ 1 0 0 ft tap:0',
            tape: cost.withPreferences(metric),
          ),
        ).last,
        'Cost\$98,400.00',
      );
      expect(
        (weight.withPreferences(metric).chips.last as ResultChip).density,
        concrete,
      );
      expect(
        (count.withPreferences(metric).chips.last as ResultChip).size,
        (count.chips.last as ResultChip).size,
      );
    });

    test('a unit key keeps the material of a weight, and an edit keeps the '
        'unit it was read in: 2yd³ of concrete is 8,100 lb, and 4yd³ '
        '16,200 lb', () {
      final read = pressed('lbs', tape: weighed(pressed('2 yd yd yd')));

      final untouched = pressed('tap:0 tap:0', tape: read);
      final edited = pressed('tap:0 ⌫ ⌫ ⌫ ⌫ 4 yd yd yd tap:0', tape: read);

      expect(texts(read), ['2yd³', 'Weight8,100lbs']);
      expect((read.chips.last as ResultChip).density, concrete);
      expect(untouched.chips, read.chips);
      expect(texts(edited), ['4yd³', 'Weight16,200lbs']);
      expect((edited.chips.last as ResultChip).density, concrete);
    });

    test('a new System of units writes an accepted weight in its own ton, '
        'the weight unchanged, and back (Appendix C); one a unit key read in '
        'pounds stays in pounds', () {
      const metric = CalculatorPreferences(system: MeasurementSystem.metric);
      final tape = weighed(pressed('2 yd yd yd'));
      final read = pressed('lbs', tape: tape);

      final switched = tape.withPreferences(metric);

      expect(texts(switched), ['2yd³', 'Weight3.67 m tons']);
      expect(pressed('tap:0 tap:0', tape: switched).chips, switched.chips);
      expect(
        switched.withPreferences(CalculatorPreferences.defaults).chips,
        tape.chips,
      );
      expect(texts(read.withPreferences(metric)).last, 'Weight8,100lbs');
    });

    test('a weight that only a new System of units carried above '
        '19,999,999.99 stays when an edit changes nothing, and is Too large '
        'when the edit makes another one (Section 5, "Too large")', () {
      const metric = CalculatorPreferences(system: MeasurementSystem.metric);
      final tape = weighed(
        pressed('8 0 0 0 0 0 0 m m m', tape: const Tape(preferences: metric)),
      ).withPreferences(CalculatorPreferences.defaults);

      final untouched = pressed('tap:0 tap:0', tape: tape);
      final edited = pressed('tap:0 ⌫ ⌫ ⌫ ⌫ 1 m m m tap:0', tape: tape);

      expect(
        formatter.isTooLarge((tape.chips.last as ResultChip).value as Weight),
        isTrue,
      );
      expect(untouched.chips, tape.chips);
      expect(texts(edited), ['8000001m³', 'outOfRange']);
    });

    test('an edit into board feet takes the weight away, as lumber is never '
        'weighed (row 680)', () {
      final tape = weighed(pressed('2 yd yd yd'));

      expect(texts(pressed('tap:0 ⌫ ⌫ ⌫ ⌫ 9 bf tap:0', tape: tape)), ['9bf']);
    });

    test('a cost accepted after a weight is priced from the volume before '
        'the weight, then and after an edit: 2yd³ at \$150.00/yd³ is '
        '\$300.00, and 4yd³ \$600.00', () {
      final tape = weighed(pressed('2 yd yd yd'));
      final cost = trades.costFor(
        (tape.chips.first as ValueChip).value(tape.parser)!,
        [cubicYard],
        isTyped: true,
      )!;
      final costed = changed(
        tape.landAnswer(MaterialCost.key, cost.cost, rate: cubicYard),
      );

      final edited = pressed('tap:0 ⌫ ⌫ ⌫ ⌫ 4 yd yd yd tap:0', tape: costed);

      expect(texts(costed), ['2yd³', 'Weight4.05 ton', 'Cost\$300.00']);
      expect(texts(edited), ['4yd³', 'Weight8.1 ton', 'Cost\$600.00']);
    });
  });
}
