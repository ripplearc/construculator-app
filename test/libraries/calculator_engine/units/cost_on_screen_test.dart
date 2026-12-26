import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();
  const arbiter = Arbiter();
  const trades = Trades();
  const metric = CalculatorPreferences(system: MeasurementSystem.metric);

  const perSquareFoot = CostRate(unit: RateUnit.squareFoot, dollars: 12.3);
  const perSquareMetre = CostRate(unit: RateUnit.squareMetre, dollars: 132);
  const perCubicFoot = CostRate(unit: RateUnit.cubicFoot, dollars: 6.5);
  const perCubicYard = CostRate(unit: RateUnit.cubicYard, dollars: 150);
  const perCubicMetre = CostRate(unit: RateUnit.cubicMetre, dollars: 196);
  const perSheet = CostRate(unit: RateUnit.sheet, dollars: 14.5);
  const perThousand = CostRate(unit: RateUnit.thousandBoardFeet, dollars: 412);

  Tape pressed(String keys, {Tape tape = const Tape()}) {
    var current = tape;
    for (final key in keys.split(' ')) {
      final outcome = switch (key) {
        'ft' => current.pressUnit(Unit.foot),
        'yd' => current.pressUnit(Unit.yard),
        'in' => current.pressUnit(Unit.inch),
        'm' => current.pressUnit(Unit.metre),
        'bf' => current.pressUnit(Unit.boardFoot),
        'ac' => current.pressUnit(Unit.acre),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '×' => current.pressOperator(Operator.multiply),
        '/' => current.typeFraction(),
        '(' => current.pressBracket(),
        '=' => current.pressEquals(),
        '⌫' => current.backspace(),
        _ when key.startsWith('tap:') => current.tapChip(
          int.parse(key.substring(4)),
        ),
        _ => current.typeDigit(key),
      };
      current = switch (outcome) {
        TapeChanged(:final tape) => tape,
        _ => throw StateError('$key of "$keys" was refused: $outcome'),
      };
    }
    return current;
  }

  /// The number on the display of [tape], as its last chip writes it.
  String shown(Tape tape) => switch (tape.chips.last) {
    ResultChip(:final value) => tape.formatter.format(value),
    ValueChip(:final text) => text,
    final chip => throw StateError('no number on $chip'),
  };

  MaterialCost? offered(Tape tape, List<CostRate> rates) => arbiter
      .arbitrate(tape, TradeStores(rates: rates))
      .offers
      .where((offer) => offer.kind == StripOfferKind.cost)
      .firstOrNull
      ?.cost;

  /// The number on the display and the Cost the strip offers beside it.
  (String, String?) screen(Tape tape, List<CostRate> rates) => (
    shown(tape),
    switch (offered(tape, rates)) {
      final cost? => formatter.format(cost.cost),
      null => null,
    },
  );

  Tape accepted(Tape tape, List<CostRate> rates) {
    final cost = offered(tape, rates)!;
    final landed = tape.landAnswer(
      MaterialCost.key,
      cost.cost,
      rate: cost.rate,
    );
    return (landed as TapeChanged).tape;
  }

  String acceptedCost(Tape tape) => formatter.format(
    tape.chips
        .whereType<ResultChip>()
        .singleWhere((chip) => chip.key == MaterialCost.key)
        .value,
  );

  group('the cost is the number on screen × the price of the unit on screen '
      '(CA-1642; number display rules of 17 December 2026, part N10)', () {
    test('example 1, rows 1 and 2: 2ft³ from a price of \$150.00/yd³ costs '
        '\$11.11, 0.074yd³ after Yards \$11.10, and \$11.11 again after '
        'Feet', () {
      final typed = pressed('2 ft ft ft');
      final inYards = pressed('yd', tape: typed);
      final back = pressed('ft', tape: inYards);

      expect(screen(typed, [perCubicYard]), ('2ft³', '\$11.11'));
      expect(screen(inYards, [perCubicYard]), ('0.074yd³', '\$11.10'));
      expect(screen(back, [perCubicYard]), ('2ft³', '\$11.11'));
    });

    test('example 2: 5.63 sheets, stored as 5.625, at \$14.50 cost '
        '\$81.64', () {
      final cost = trades.costFor(const Scalar(5.625), const [
        perSheet,
      ], isSheetCount: true)!;

      expect(formatter.format(cost.cost), '\$81.64');
    });

    test('example 3: 2,000in³ has no cost, 0.043yd³ after Yards costs \$6.45, '
        'and 1.16ft³ after Feet \$6.44', () {
      final inches = pressed('1 0 0 in in in × 2 0 =');
      final inYards = pressed('yd', tape: inches);
      final inFeet = pressed('ft', tape: inYards);

      expect(screen(inches, [perCubicYard]), ('2,000in³', null));
      expect(screen(inYards, [perCubicYard]), ('0.043yd³', '\$6.45'));
      expect(screen(inFeet, [perCubicYard]), ('1.16ft³', '\$6.44'));
    });

    test('example 4: a new System of units changes the offer with the unit on '
        'screen, 20.76ft² \$255.35 and 1.93m² \$254.76, and Imperial again '
        'brings the first one back', () {
      const rates = [perSquareFoot, perSquareMetre];
      final imperial = pressed('1 m m + 1 0 ft ft =');
      final underMetric = imperial.withPreferences(metric);
      final again = underMetric.withPreferences(CalculatorPreferences.defaults);

      expect(screen(imperial, rates), ('20.76ft²', '\$255.35'));
      expect(screen(underMetric, rates), ('1.93m²', '\$254.76'));
      expect(screen(again, rates), ('20.76ft²', '\$255.35'));
    });

    group('example 5: the unit on screen decides the price', () {
      const rates = [perSquareFoot, perCubicFoot, perCubicMetre, perThousand];

      test('0.1184m³ then Bd Ft: 50.18bf costs \$20.67 (row 36)', () {
        expect(screen(pressed('0 . 1 1 8 4 m m m bf'), rates), (
          '50.18bf',
          '\$20.67',
        ));
      });

      test('2ft³ then Bd Ft: 24bf costs \$9.89', () {
        expect(screen(pressed('2 ft ft ft bf'), rates), ('24bf', '\$9.89'));
      });

      test('200ft × 80ft in acres, × 2, then Feet: 32,000ft² costs '
          '\$393,600.00', () {
        expect(screen(pressed('2 0 0 ft × 8 0 ft = ac × 2 = ft'), rates), (
          '32,000ft²',
          '\$393,600.00',
        ));
      });

      test('8000in³ then Feet: 4.63ft³ costs \$30.10', () {
        expect(screen(pressed('8 0 0 0 in in in ft'), rates), (
          '4.63ft³',
          '\$30.10',
        ));
      });

      test('8000in³ × 1 = then Feet: 4.63ft³ costs \$30.10', () {
        expect(screen(pressed('8 0 0 0 in in in × 1 = ft'), rates), (
          '4.63ft³',
          '\$30.10',
        ));
      });
    });

    test('example 6: 0.3673acre has no cost, and 16,000ft² after Feet costs '
        '\$196,800.00', () {
      final acres = pressed('2 0 0 ft × 8 0 ft = ac');

      expect(screen(acres, [perSquareFoot]), ('0.3673acre', null));
      expect(screen(pressed('ft', tape: acres), [perSquareFoot]), (
        '16,000ft²',
        '\$196,800.00',
      ));
    });

    test('row 20: 3.375yd³ × 1 = then Feet reads 91.13ft³ and costs \$592.35 '
        'at a typed \$6.50/ft³, and \$506.28 from \$150.00/yd³', () {
      final inFeet = pressed('3 . 3 7 5 yd yd yd × 1 = ft');

      expect(screen(inFeet, [perCubicFoot]), ('91.13ft³', '\$592.35'));
      expect(screen(inFeet, [perCubicYard]), ('91.13ft³', '\$506.28'));
    });

    test('rows 139 to 141: 2in², 100in² and 14400in² from \$12.30/ft² cost '
        '\$0.17, \$8.54 and \$1,230.00, by the exact price', () {
      for (final (keys, number, cost) in [
        ('2 in in', '2in²', '\$0.17'),
        ('1 0 0 in in', '100in²', '\$8.54'),
        ('1 4 4 0 0 in in', '14400in²', '\$1,230.00'),
      ]) {
        expect(screen(pressed(keys), [perSquareFoot]), (number, cost));
      }
    });

    test('rows 146 and 4: 450ft³ from \$150.00/yd³ costs \$2,500.00, and '
        '16.67yd³ after Yards \$2,500.50', () {
      final typed = pressed('4 5 0 ft ft ft');

      expect(screen(typed, [perCubicYard]), ('450ft³', '\$2,500.00'));
      expect(screen(pressed('yd', tape: typed), [perCubicYard]), (
        '16.67yd³',
        '\$2,500.50',
      ));
    });

    test('lumber typed in board feet and read in ft³ takes the ft³ price: '
        '24bf costs \$9.89 and 2ft³ \$13.00', () {
      const rates = [perCubicFoot, perThousand];
      final lumber = pressed('2 4 bf');

      expect(screen(lumber, rates), ('24bf', '\$9.89'));
      expect(screen(pressed('ft', tape: lumber), rates), ('2ft³', '\$13.00'));
    });

    test('a typed number is priced as typed, also with the unit key pressed '
        'three times: 0.0741yd³ costs \$11.12 (row 624)', () {
      expect(screen(pressed('0 . 0 7 4 1 yd yd yd'), [perCubicYard]), (
        '0.0741yd³',
        '\$11.12',
      ));
    });

    test('typed lumber is priced as typed too: 2.345bf at \$100,000.00 per '
        '1,000bf costs \$234.50', () {
      const price = CostRate(unit: RateUnit.thousandBoardFeet, dollars: 100000);

      expect(screen(pressed('2 . 3 4 5 bf'), [price]).$2, '\$234.50');
    });
  });

  test('row 153: a count uses the stored area, never the number on screen: '
      '10ft 1in × 10ft 1in reads 101.67ft² and takes 457.53 bricks of 4in × '
      '8in, not 457.52', () {
    final area = pressed('1 0 ft 1 in × 1 0 ft 1 in =');
    const brick = PieceSize(
      width: Length(4 * Length.ticksPerInch, unit: Unit.inch),
      height: Length(8 * Length.ticksPerInch, unit: Unit.inch),
    );
    final count = trades.countsFor(
      Trade.masonry,
      (area.chips.last as ResultChip).value as Area,
      const [brick],
    ).single;

    expect(shown(area), '101.67ft²');
    expect(formatter.format(count.value), '457.53');
  });

  group('small and zero amounts', () {
    test('1/8in × 1/8in reads 0.0001ft² and costs under a cent', () {
      expect(screen(pressed('1 / 8 in × 1 / 8 in ='), [perSquareFoot]), (
        '0.0001ft²',
        '<\$0.01',
      ));
    });

    test('a number shown in words is priced from the stored value: 1/8in × '
        '1/8in × 1/8in', () {
      final tiny = pressed('1 / 8 in × 1 / 8 in × 1 / 8 in =');

      expect(screen(tiny, [perCubicFoot]), ('Under 0.0001ft³', '<\$0.01'));
      expect(
        offered(tiny, [perCubicFoot])!.shownAmount,
        closeTo(1 / 512 / 1728, 1e-12),
      );
    });

    test('exactly half a cent rounds up, and once, after the waste: 1ft² at '
        '\$0.005 costs \$0.01, at \$0.0049 <\$0.01, and 1ft² at \$1.00 with '
        '0.5% waste \$1.01', () {
      String costAt(double dollars, {double waste = 0}) =>
          screen(pressed('1 ft ft'), [
            CostRate(
              unit: RateUnit.squareFoot,
              dollars: dollars,
              wastePercent: waste,
            ),
          ]).$2!;

      expect(costAt(0.005), '\$0.01');
      expect(costAt(0.0049), '<\$0.01');
      expect(costAt(1, waste: 0.5), '\$1.01');
      expect(costAt(1, waste: 0.4), '\$1.00');
    });

    test('half a cent through a converted price rounds up too: 27ft³ from '
        '\$0.005/yd³ costs \$0.01', () {
      const price = CostRate(unit: RateUnit.cubicYard, dollars: 0.005);

      expect(screen(pressed('2 7 ft ft ft'), [price]).$2, '\$0.01');
    });

    test('a price of \$0 costs \$0.00, converted or not', () {
      const free = CostRate(unit: RateUnit.squareFoot, dollars: 0);

      expect(screen(pressed('5 ft ft'), [free]).$2, '\$0.00');
      expect(screen(pressed('5 yd yd'), [free]).$2, '\$0.00');
    });

    test('a value of zero or less has no cost', () {
      for (final keys in [
        '0 ft ft',
        '5 ft ft − 5 ft ft =',
        '5 ft ft − 6 ft ft =',
      ]) {
        expect(offered(pressed(keys), [perSquareFoot]), isNull, reason: keys);
      }
    });
  });

  group('the price of a unit the user typed no price for', () {
    test('a unit with a typed price keeps it, whatever was saved last', () {
      final cost = offered(pressed('2 ft ft ft'), [
        perCubicFoot,
        perCubicYard,
      ])!;

      expect(cost.rate, perCubicFoot);
      expect(cost.isConverted, isFalse);
      expect(cost.rateOnScreen, perCubicFoot);
    });

    test('a unit without one takes the last price saved in its group (row '
        '593): 1yd² from \$12.30/ft² then \$132.00/m², and the other way '
        'round', () {
      final yard = pressed('1 yd yd');

      expect(screen(yard, [perSquareFoot, perSquareMetre]).$2, '\$110.37');
      expect(screen(yard, [perSquareMetre, perSquareFoot]).$2, '\$110.70');
    });

    test('an area takes no price per volume, and sheets and board feet are '
        'linked to nothing', () {
      expect(offered(pressed('1 yd yd'), [perCubicYard, perSheet]), isNull);
      expect(offered(pressed('1 yd yd yd'), [perSquareFoot]), isNull);
      expect(offered(pressed('2 4 bf'), [perCubicFoot]), isNull);
      expect(offered(pressed('2 ft ft ft'), [perThousand]), isNull);
      expect(
        trades.costFor(const Scalar(2), const [
          perThousand,
        ], isSheetCount: true),
        isNull,
      );
      expect(RateUnit.sheet.isLinkedTo(RateUnit.sheet), isFalse);
      expect(
        RateUnit.thousandBoardFeet.isLinkedTo(RateUnit.thousandBoardFeet),
        isFalse,
      );
    });

    test('a price that can price nothing gives no cost, converted or not', () {
      const broken = CostRate(unit: RateUnit.cubicYard, dollars: -1);

      expect(offered(pressed('2 yd yd yd'), [broken]), isNull);
      expect(offered(pressed('2 ft ft ft'), [broken]), isNull);
    });

    test('a converted price keeps the waste of the typed one: 27ft³ from '
        '\$150.00/yd³ with 7% waste costs \$160.50', () {
      final cost = offered(pressed('2 7 ft ft ft'), [
        perCubicYard.copyWith(wastePercent: 7),
      ])!;

      expect(formatter.format(cost.cost), '\$160.50');
      expect(cost.rateOnScreen.wastePercent, 7);
    });

    test('a value in cm² or mm² shows the m² price, typed or converted (row '
        '677)', () {
      const inCentimetres = Area(
        Area.squareTicksPerSquareInch * 1.0,
        unit: Unit.centimetre,
      );
      final typed = trades.costFor(inCentimetres, [perSquareMetre])!;
      final converted = trades.costFor(inCentimetres, [perSquareFoot])!;

      expect(typed.isConverted, isFalse);
      expect(converted.isConverted, isTrue);
      expect(converted.rateOnScreen.unit, RateUnit.squareMetre);
      expect(
        formatter.formatConvertedRate(converted.rateOnScreen),
        '\$132.3961/m²',
      );
    });

    test('a value in a unit with no price keeps the price it was accepted '
        'at', () {
      final acres = trades.costAt(
        perSquareFoot,
        (pressed('2 0 0 ft × 8 0 ft = ac').chips.last as ResultChip).value,
      )!;

      expect(acres.isConverted, isFalse);
      expect(acres.rateOnScreen, perSquareFoot);
    });

    test('24bf that a unit key wrote for 2ft³ keeps the ft³ price it was '
        'accepted at', () {
      final board = trades.costAt(
        perCubicFoot,
        const Volume(2).spelledIn(Unit.boardFoot),
      )!;

      expect(formatter.format(board.cost), '\$13.00');
      expect(board.isConverted, isFalse);
      expect(board.rateOnScreen, perCubicFoot);
    });
  });

  group('the text of a converted price', () {
    String price(String keys, CostRate typed) => formatter.formatConvertedRate(
      offered(pressed(keys), [typed])!.rateOnScreen,
    );
    CostRate perFoot(double dollars) =>
        CostRate(unit: RateUnit.squareFoot, dollars: dollars);

    test('rows 138 and 142 to 145: up to four decimals and at least two, two '
        'significant digits below \$0.001, and words below \$0.0000005', () {
      expect(price('2 in in', perSquareFoot), '\$0.0854/in²');
      expect(price('2 in in', perFoot(14.4)), '\$0.10/in²');
      expect(price('2 ft ft ft', perCubicYard), '\$5.5556/ft³');
      expect(price('2 in in', perFoot(0.1)), '\$0.00069/in²');
      expect(price('2 in in', perFoot(0.00005)), 'Under \$0.000001/in²');
    });

    test('its limits: \$0.001 keeps four decimals, \$0.0000005 is the '
        'smallest number, and a price of \$0 reads \$0.00', () {
      String written(double dollars) =>
          formatter.formatConvertedRate(perFoot(dollars));

      expect(written(0.00123), '\$0.0012/ft²');
      expect(written(0.000994), '\$0.00099/ft²');
      expect(written(0.0000005), '\$0.000001/ft²');
      expect(written(0.00000049), 'Under \$0.000001/ft²');
      expect(written(0), '\$0.00/ft²');
      expect(written(1234.5), '\$1,234.50/ft²');
    });

    test('the typed price shows as typed: \$0.00005/ft², \$0.085/ft² and '
        '\$12.30/ft²', () {
      expect(formatter.formatRate(perFoot(0.00005)), '\$0.00005/ft²');
      expect(formatter.formatRate(perFoot(0.085)), '\$0.085/ft²');
      expect(formatter.formatRate(perSquareFoot), '\$12.30/ft²');
    });
  });

  group('a cost already accepted on the tape', () {
    test('does not change after a later unit tap or a new System of units: '
        '11.11 dollars for 2ft³, then × 3 ft³ in yards', () {
      final cost = accepted(pressed('2 ft ft ft'), [perCubicYard]);
      final later = pressed('3 ft ft ft yd', tape: cost);

      expect(acceptedCost(cost), '\$11.11');
      expect(acceptedCost(later), '\$11.11');
      expect(acceptedCost(later.withPreferences(metric)), '\$11.11');
      expect(
        acceptedCost(
          accepted(pressed('1 m m + 1 0 ft ft ='), [
            perSquareFoot,
            perSquareMetre,
          ]).withPreferences(metric),
        ),
        '\$255.35',
      );
    });

    test('keeps the typed price it was made from, so a chip opened and closed '
        'unchanged keeps the cost: 2ft³, 0.074yd³ and 50.18bf', () {
      final cost = accepted(pressed('2 ft ft ft'), [perCubicYard]);
      final inYards = accepted(pressed('2 ft ft ft yd'), [perCubicYard]);
      final board = accepted(pressed('0 . 1 1 8 4 m m m bf'), [perThousand]);
      final lumberInFeet = accepted(pressed('2 4 bf ft'), [perCubicFoot]);

      expect((cost.chips.last as ResultChip).rate, perCubicYard);
      expect(acceptedCost(pressed('tap:0 tap:0', tape: cost)), '\$11.11');
      expect(acceptedCost(pressed('tap:0 tap:0', tape: board)), '\$20.67');
      expect(acceptedCost(pressed('tap:0 tap:0', tape: inYards)), '\$11.10');
      expect(
        acceptedCost(pressed('tap:0 tap:0', tape: lumberInFeet)),
        '\$13.00',
      );
    });

    test('is not priced again when a chip is opened and closed with no edit, '
        'also after a new System of units wrote its value in another unit '
        '(row 761)', () {
      final area = pressed('1 m m + 1 0 ft ft =');
      final inMetres = accepted(area, [
        perSquareFoot,
        perSquareMetre,
      ]).withPreferences(metric);
      final group = accepted(pressed('( 1 m m + 1 0 ft ft ( × 1 ='), [
        perSquareFoot,
      ]).withPreferences(metric);
      final volume = accepted(pressed('2 ft ft ft × 1 ='), [perCubicFoot]);

      expect(screen(area.withPreferences(metric), [perSquareMetre]), (
        '1.93m²',
        '\$254.76',
      ));
      expect(acceptedCost(inMetres), '\$255.35');
      expect(acceptedCost(pressed('tap:0 tap:0', tape: inMetres)), '\$255.35');
      expect(acceptedCost(pressed('tap:1 tap:1', tape: inMetres)), '\$255.35');
      expect(acceptedCost(pressed('tap:0 tap:0', tape: group)), '\$255.35');
      expect(acceptedCost(pressed('tap:0 tap:0', tape: volume)), '\$13.00');
    });

    test('is priced again by an edit, from the number and the price of the '
        'unit on screen: 9ft³ is \$50.00, 0.75ft³ \$4.17 and 25ft³ \$138.89 '
        '(row 723)', () {
      final cubicYard = accepted(pressed('3 ft × 3 ft × 3 ft ='), [
        perCubicYard,
      ]);
      final slab = accepted(pressed('5 0 ft ft × 9 ft ='), [perCubicYard]);

      expect(
        acceptedCost(pressed('tap:2 ⌫ ⌫ 1 ft tap:2', tape: cubicYard)),
        '\$50.00',
      );
      expect(
        acceptedCost(pressed('tap:2 ⌫ ⌫ 1 in tap:2', tape: cubicYard)),
        '\$4.17',
      );
      expect(
        acceptedCost(pressed('tap:1 ⌫ ⌫ 0 . 5 ft tap:1', tape: slab)),
        '\$138.89',
      );
    });

    test('follows a typed value it was made from while that value is edited, '
        'and an edit after a new System of units prices in the unit on screen '
        'then', () {
      final typed = accepted(pressed('2 ft ft ft'), [perCubicFoot]);
      final inMetres = accepted(pressed('1 m m + 1 0 ft ft × 2 ='), [
        perSquareMetre,
      ]).withPreferences(metric);

      expect(
        acceptedCost(pressed('tap:0 ⌫ ⌫ ⌫ ⌫ 4 ft ft ft', tape: typed)),
        '\$26.00',
      );
      expect(
        acceptedCost(pressed('tap:2 ⌫ 4 tap:2', tape: inMetres)),
        '\$1,019.04',
      );
    });
  });

  group('the Cost key on a value in a unit with no price', () {
    TapeNoPriceRefused refused(String keys) =>
        pressed(keys).pressMaterialsKey(MaterialsKey.cost)!
            as TapeNoPriceRefused;

    /// The key the refusal points to, and what the display reads after it.
    (Unit?, String?) wayOut(String keys) => switch (refused(keys).pricedAfter) {
      (:final key, :final value?) => (key, formatter.format(value)),
      _ => (null, null),
    };

    test('points to Feet: 0.3673acre is 16,000ft² and 2,000in³ 1.16ft³, a '
        'result or a typed value alike', () {
      expect(wayOut('2 0 0 ft × 8 0 ft = ac'), (Unit.foot, '16,000ft²'));
      expect(wayOut('1 0 0 in in in × 2 0 ='), (Unit.foot, '1.16ft³'));
      expect(wayOut('1 6 0 0 0 ft ft ac'), (Unit.foot, '16,000ft²'));
      expect(wayOut('2 0 0 0 in in in'), (Unit.foot, '1.16ft³'));
    });

    test('points to Yards above 19,999,999.99ft², which is 459.1368acre, and '
        'to no key above 19,999,999.99yd², which is 4,132.2314acre', () {
      expect(wayOut('4 9 9 9 ft × 4 0 0 0 ft = ac'), (
        Unit.foot,
        '19,996,000ft²',
      ));
      expect(wayOut('4 9 9 9 ft × 4 0 0 0 ft = ac × 2 ='), (
        Unit.yard,
        '4,443,555.56yd²',
      ));
      expect(wayOut('4 9 9 9 ft × 4 0 0 0 ft = ac × 9 ='), (
        Unit.yard,
        '19,996,000yd²',
      ));
      expect(wayOut('4 9 9 9 ft × 4 0 0 0 ft = ac × 1 0 ='), (null, null));
    });

    test('is the same after the key the refusal names is pressed', () {
      final acres = pressed('2 0 0 ft × 8 0 ft = ac');
      final after = pressed('ft', tape: acres);

      expect(
        refused('2 0 0 ft × 8 0 ft = ac').pricedAfter!.value,
        (after.chips.last as ResultChip).value,
      );
      expect(after.pressMaterialsKey(MaterialsKey.cost), isNull);
    });

    test('names no key for a closed bracket, which takes no unit key', () {
      expect(wayOut('( 2 0 0 0 in in in + 1 0 0 0 in in in ('), (null, null));
    });

    test('is refused for being zero first, and only Cost asks for a price', () {
      expect(
        pressed('0 in in in').pressMaterialsKey(MaterialsKey.cost),
        const TapeRefused(TapeRefusal.volumeMustBeMoreThanZero),
      );
      expect(
        pressed('1 6 0 0 0 ft ft ac').pressMaterialsKey(MaterialsKey.masonry),
        isNull,
      );
      expect(
        pressed('2 0 0 0 in in in').pressMaterialsKey(MaterialsKey.weight),
        isNull,
      );
    });

    test('two refusals are equal only for the same value and way out', () {
      final value = refused('2 in in in').value;

      expect(refused('2 in in in'), refused('2 in in in'));
      expect(refused('2 in in in'), isNot(refused('3 in in in')));
      expect(refused('2 in in in'), isNot(TapeNoPriceRefused(value)));
      expect(
        TapeNoPriceRefused(value),
        isNot(TapeNoPriceRefused(refused('3 in in in').value)),
      );
    });
  });
}
