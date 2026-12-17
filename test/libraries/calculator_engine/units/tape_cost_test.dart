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
    final value = switch (tape.chips.last) {
      ResultChip(:final value) => value,
      final ValueChip chip => chip.value(tape.parser)!,
      _ => throw StateError('nothing to price'),
    };
    final cost = trades.costFor(
      value,
      [rate],
      isSheetCount: isSheetCount,
      system: tape.preferences.system,
    )!;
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

  group('a weight after a reopened chip is weighed again, as a cost is '
      'priced again (rules 4.7 and 4.8; Section 9, "Weight")', () {
    const concrete = NamedDensity(name: 'concrete', poundsPerCubicYard: 4050);
    const cubicYard = CostRate(unit: RateUnit.cubicYard, dollars: 150);

    Tape weighed(Tape tape) {
      final volume = switch (tape.chips.last) {
        final ValueChip chip => chip.value(tape.parser)! as Volume,
        _ => throw StateError('nothing to weigh'),
      };
      final weight = trades.weightsFor(volume, [
        concrete,
      ], system: tape.preferences.system).single;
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
