import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();
  const trades = Trades();
  const squareTicksPerSquareFoot =
      Area.squareTicksPerSquareInch * Area.squareInchesPerSquareFoot;

  /// Appendix B's seed rates (decision tree row 236).
  const rates = [
    CostRate(unit: RateUnit.squareFoot, dollars: 12.3),
    CostRate(unit: RateUnit.squareYard, dollars: 123),
    CostRate(unit: RateUnit.squareMetre, dollars: 132),
    CostRate(unit: RateUnit.squareInch, dollars: 0.09),
    CostRate(unit: RateUnit.cubicFoot, dollars: 6.5),
    CostRate(unit: RateUnit.cubicYard, dollars: 150),
    CostRate(unit: RateUnit.cubicMetre, dollars: 196),
    CostRate(unit: RateUnit.sheet, dollars: 14.5),
    CostRate(unit: RateUnit.thousandBoardFeet, dollars: 412),
  ];

  Area squareFeet(double squareFeet, {Unit unit = Unit.foot}) =>
      Area(squareFeet * squareTicksPerSquareFoot, unit: unit);

  Volume cubicFeet(double cubicFeet, {Unit unit = Unit.foot}) =>
      Volume(cubicFeet, unit: unit);

  String priced(Quantity value, {bool isSheetCount = false}) {
    final cost = trades.costFor(value, rates, isSheetCount: isSheetCount);
    return cost == null ? 'no cost' : formatter.format(cost.cost);
  }

  group('RateUnit', () {
    test('a value is priced per the unit it is shown in: ft², yd², m², in², '
        'ft³, yd³, m³ and board feet, per thousand (Section 9, "Cost")', () {
      expect(RateUnit.of(squareFeet(1)), RateUnit.squareFoot);
      expect(RateUnit.of(squareFeet(1, unit: Unit.yard)), RateUnit.squareYard);
      expect(
        RateUnit.of(squareFeet(1, unit: Unit.metre)),
        RateUnit.squareMetre,
      );
      expect(RateUnit.of(squareFeet(1, unit: Unit.inch)), RateUnit.squareInch);
      expect(RateUnit.of(cubicFeet(1)), RateUnit.cubicFoot);
      expect(RateUnit.of(cubicFeet(1, unit: Unit.yard)), RateUnit.cubicYard);
      expect(RateUnit.of(cubicFeet(1, unit: Unit.metre)), RateUnit.cubicMetre);
      expect(
        RateUnit.of(cubicFeet(1, unit: Unit.boardFoot)),
        RateUnit.thousandBoardFeet,
      );
      expect(RateUnit.thousandBoardFeet.quantityPer, 1000);
    });

    test('an area in cm² or mm² is priced at the m² rate and a volume in cm³ '
        'or mm³ at the m³ rate; there is no smaller price unit (row 677)', () {
      expect(
        RateUnit.of(squareFeet(1, unit: Unit.centimetre)),
        RateUnit.squareMetre,
      );
      expect(
        RateUnit.of(squareFeet(1, unit: Unit.millimetre)),
        RateUnit.squareMetre,
      );
      expect(
        RateUnit.of(cubicFeet(1, unit: Unit.centimetre)),
        RateUnit.cubicMetre,
      );
      expect(
        RateUnit.of(cubicFeet(1, unit: Unit.millimetre)),
        RateUnit.cubicMetre,
      );
    });

    test('an acre, an in³ (row 589), a length, a weight, an angle and a bare '
        'number are priced per nothing', () {
      expect(RateUnit.of(squareFeet(1, unit: Unit.acre)), isNull);
      expect(RateUnit.of(cubicFeet(1, unit: Unit.inch)), isNull);
      expect(RateUnit.of(const Length(768, unit: Unit.foot)), isNull);
      expect(RateUnit.of(const Weight(100)), isNull);
      expect(RateUnit.of(const Angle(30)), isNull);
      expect(RateUnit.of(const Scalar(5)), isNull);
    });

    test('the basis after the slash: ft², yd³, sheet, 1,000bf', () {
      expect(RateUnit.squareFoot.basis, 'ft²');
      expect(RateUnit.squareInch.basis, 'in²');
      expect(RateUnit.cubicYard.basis, 'yd³');
      expect(RateUnit.cubicMetre.basis, 'm³');
      expect(RateUnit.sheet.basis, 'sheet');
      expect(RateUnit.thousandBoardFeet.basis, '1,000bf');
    });
  });

  group('CostRate', () {
    test('a rate of zero or more dollars with a waste of zero or more '
        'prices; a rate or a waste below zero, or not a number, does not', () {
      const unit = RateUnit.squareFoot;
      expect(const CostRate(unit: unit, dollars: 0).isUsable, isTrue);
      expect(const CostRate(unit: unit, dollars: 12.3).isUsable, isTrue);
      expect(
        const CostRate(unit: unit, dollars: 12.3, wastePercent: 0).isUsable,
        isTrue,
      );
      expect(const CostRate(unit: unit, dollars: -0.01).isUsable, isFalse);
      expect(
        const CostRate(unit: unit, dollars: 12.3, wastePercent: -1).isUsable,
        isFalse,
      );
      expect(const CostRate(unit: unit, dollars: double.nan).isUsable, isFalse);
      expect(
        const CostRate(unit: unit, dollars: double.infinity).isUsable,
        isFalse,
      );
      expect(
        const CostRate(
          unit: unit,
          dollars: 1,
          wastePercent: double.infinity,
        ).isUsable,
        isFalse,
      );
    });

    test('copyWith keeps the unit and replaces the dollars or the waste', () {
      const rate = CostRate(unit: RateUnit.cubicYard, dollars: 150);
      expect(
        rate.copyWith(dollars: 15),
        const CostRate(unit: RateUnit.cubicYard, dollars: 15),
      );
      expect(
        rate.copyWith(wastePercent: 7),
        const CostRate(unit: RateUnit.cubicYard, dollars: 150, wastePercent: 7),
      );
    });
  });

  group('MaterialCost (Section 9, "Cost"; requirement R10)', () {
    test('an area costs the shown square feet times the ft² rate: 16,000ft² '
        'at \$12.30/ft² is \$196,800.00 (walkthrough 20.1; row 231)', () {
      expect(priced(squareFeet(16000)), '\$196,800.00');
      expect(priced(squareFeet(60)), '\$738.00');
    });

    test('each area unit takes its own rate, over the shown amount in that '
        'unit: yd², m² and in² (row 232: 2in² is \$0.18)', () {
      expect(priced(squareFeet(9, unit: Unit.yard)), '\$123.00');
      expect(priced(squareFeet(1, unit: Unit.inch)), '\$12.96');
      expect(priced(squareFeet(2 / 144, unit: Unit.inch)), '\$0.18');
      expect(
        priced(Area(squareTicksPerSquareFoot / 0.09290304, unit: Unit.metre)),
        '\$132.00',
      );
    });

    test('an area in cm² or mm² is counted in m² and priced at the m² rate '
        '(decision tree row 677): 10,000cm² and 1,000,000mm² are 1m², '
        '\$132.00, never \$1,320,000.00; 2,500cm² and 250,000mm² are '
        '\$33.00', () {
      const squareMetre = squareTicksPerSquareFoot / 0.09290304;
      expect(
        priced(const Area(squareMetre, unit: Unit.centimetre)),
        '\$132.00',
      );
      expect(
        priced(const Area(squareMetre / 4, unit: Unit.centimetre)),
        '\$33.00',
      );
      expect(
        priced(const Area(squareMetre, unit: Unit.millimetre)),
        '\$132.00',
      );
      expect(
        priced(const Area(squareMetre / 4, unit: Unit.millimetre)),
        '\$33.00',
      );
    });

    test('a volume in cm³ or mm³ is counted in m³ and priced at the m³ rate '
        '(row 677): 1,000,000cm³ and 10⁹mm³ are 1m³, \$196.00; half of it '
        '\$98.00', () {
      const cubicMetre = 1 / 0.028316846592;
      for (final unit in [Unit.centimetre, Unit.millimetre]) {
        expect(priced(cubicFeet(cubicMetre, unit: unit)), '\$196.00');
        expect(priced(cubicFeet(cubicMetre / 2, unit: unit)), '\$98.00');
      }
    });

    test('a volume costs the shown amount in its unit: 20ft³ at \$6.50 is '
        '\$130.00 (row 231), 1750.7yd³ at \$150.00 is \$262,605.00 '
        '(walkthrough 20.2), 1m³ at \$196.00', () {
      expect(priced(cubicFeet(20)), '\$130.00');
      expect(priced(cubicFeet(1750.7 * 27, unit: Unit.yard)), '\$262,605.00');
      expect(
        priced(cubicFeet(1 / 0.028316846592, unit: Unit.metre)),
        '\$196.00',
      );
    });

    test('lumber is priced per thousand board feet: 56bf at \$412 is '
        '\$23.07 (S54; doc 10.1), and 50.1751bf costs its shown 50.18bf, '
        '\$20.67 (row 232)', () {
      expect(priced(cubicFeet(56 / 12, unit: Unit.boardFoot)), '\$23.07');
      expect(priced(cubicFeet(50.1751 / 12, unit: Unit.boardFoot)), '\$20.67');
    });

    test('a sheet count is priced by the count it shows, never by the stored '
        'fraction: 5.63 sheets are \$81.64 (row 468), 1.5625 sheets cost '
        '1.56 (row 464), and 0.00 sheets cost \$0.00 (row 467)', () {
      expect(priced(const Scalar(5.625), isSheetCount: true), '\$81.64');
      final tenDollars = [const CostRate(unit: RateUnit.sheet, dollars: 10)];
      expect(
        formatter.format(
          trades
              .costFor(const Scalar(1.5625), tenDollars, isSheetCount: true)!
              .cost,
        ),
        '\$15.60',
      );
      expect(priced(const Scalar(0.003125), isSheetCount: true), '\$0.00');
      expect(priced(const Scalar(5.625)), 'no cost');
    });

    test('a sheet count of zero or less, or one that is not a finite number, '
        'has no cost, as an area or a volume of zero or less has none (rows '
        '407, 457 and 460: "must be more than zero")', () {
      for (final count in [0.0, -1.0, double.nan, double.infinity]) {
        expect(
          priced(Scalar(count), isSheetCount: true),
          'no cost',
          reason: '$count',
        );
      }
    });

    test('a cost that falls on a half cent rounds half up from the exact '
        'product, though the binary product falls a hair under it: 0.35 '
        'sheets at \$14.50 is 507.5 cents, \$5.08, never \$5.07, and 0.57 '
        'sheets \$8.27, never \$8.26 (Section 6, "Nothing is rounded until '
        'it is displayed"; decision tree row 545)', () {
      final halfCent = trades.costFor(
        const Scalar(0.35),
        rates,
        isSheetCount: true,
      )!;
      expect(0.35 * 14.5 * 100, lessThan(507.5));
      expect(halfCent.cost.cents, 507.5);
      expect(formatter.format(halfCent.cost), '\$5.08');
      expect(priced(const Scalar(0.57), isSheetCount: true), '\$8.27');
    });

    test('the waste is added on top: 60ft² at 10% is \$811.80 (row 235), '
        '1750.7yd³ at 7% is \$280,987.35 (walkthrough 20.2)', () {
      final tenPercent = [
        const CostRate(
          unit: RateUnit.squareFoot,
          dollars: 12.3,
          wastePercent: 10,
        ),
      ];
      expect(
        formatter.format(trades.costFor(squareFeet(60), tenPercent)!.cost),
        '\$811.80',
      );
      final sevenPercent = [
        const CostRate(unit: RateUnit.cubicYard, dollars: 150, wastePercent: 7),
      ];
      expect(
        formatter.format(
          trades
              .costFor(cubicFeet(1750.7 * 27, unit: Unit.yard), sevenPercent)!
              .cost,
        ),
        '\$280,987.35',
      );
    });

    test('an in³ result, an acre, a length, a weight, a bare number and a '
        'unit the store has no rate for have no cost (row 589)', () {
      expect(priced(cubicFeet(450 / 1728, unit: Unit.inch)), 'no cost');
      expect(priced(squareFeet(43560, unit: Unit.acre)), 'no cost');
      expect(priced(const Length(768, unit: Unit.foot)), 'no cost');
      expect(priced(const Weight(200000, unit: Unit.ton)), 'no cost');
      expect(priced(const Scalar(12)), 'no cost');
      expect(
        trades.costFor(squareFeet(16000), [
          const CostRate(unit: RateUnit.cubicYard, dollars: 150),
        ]),
        isNull,
      );
    });

    test('a rate that can price nothing, and a value that is not a number, '
        'have no cost', () {
      expect(
        trades.costFor(squareFeet(16000), [
          const CostRate(unit: RateUnit.squareFoot, dollars: -1),
        ]),
        isNull,
      );
      expect(trades.costFor(squareFeet(double.nan), rates), isNull);
      expect(trades.costFor(cubicFeet(double.infinity), rates), isNull);
    });

    test('an area or a volume of zero or less has no cost, as it has no '
        'weight: the strip never offers a Cost chip the key would refuse '
        '(decision tree row 407: "a volume of 0 then Weight (also Cost)" is '
        '"Volume must be more than zero"; row 460: a zero area "then Cost" '
        'lands no Cost chip)', () {
      expect(priced(squareFeet(0)), 'no cost');
      expect(priced(squareFeet(-100)), 'no cost');
      expect(priced(cubicFeet(0)), 'no cost');
      expect(priced(cubicFeet(-2)), 'no cost');
      expect(priced(cubicFeet(0, unit: Unit.boardFoot)), 'no cost');
      expect(priced(squareFeet(1 / 9216)), '<\$0.01');
    });

    test('an area is priced at the amount its text shows, rounded half up on '
        'its decimal text as the formatter writes it: 1.015ft² reads '
        '1.02ft² and costs 1.02 × \$12.30 = \$12.55, never the \$12.42 of '
        'a binary 1.01; a volume rounds the same way, so 1.015ft³ reads '
        '1.02ft³ and costs 1.02 × \$6.50 (rows 237 and 464: "each cost '
        'uses the shown quantity")', () {
      final area = squareFeet(1.015);
      expect(formatter.format(area), '1.02ft²');
      expect(trades.costFor(area, rates)!.shownAmount, 1.02);
      expect(priced(area), '\$12.55');
      expect(priced(squareFeet(10.005)), '\$123.12');
      final volume = cubicFeet(1.015);
      expect(formatter.format(volume), '1.02ft³');
      expect(priced(volume), '\$6.63');
    });

    test('the quantity is priced as the display shows it, at two decimals '
        'in the unit on screen, half up (rows 237 and 238: 113.1ft² is '
        '\$1,391.13, 0.72yd³ is \$108.00); a volume that shows 0.00 is '
        'priced as stored', () {
      expect(priced(squareFeet(113.097335529)), '\$1,391.13');
      expect(priced(cubicFeet(0.7243 * 27, unit: Unit.yard)), '\$108.00');
      final cost = trades.costFor(
        cubicFeet(0.001 * 27, unit: Unit.yard),
        rates,
      )!;
      expect(cost.shownAmount, closeTo(0.001, 1e-9));
      expect(formatter.format(cost.cost), '\$0.15');
    });

    test('a typed value is priced as it was typed, in every unit, with no '
        'rounding: 0.0741yd³ typed costs 0.0741 × \$150.00 = \$11.12, '
        'never the \$10.50 of 0.07yd³; the same volume as a result is '
        'priced as shown (row 624: "Cost prices the amount on screen")', () {
      final volume = cubicFeet(0.0741 * 27, unit: Unit.yard);
      final typed = trades.costFor(volume, rates, isTyped: true)!;
      expect(typed.shownAmount, closeTo(0.0741, 1e-9));
      expect(formatter.format(typed.cost), '\$11.12');
      expect(priced(volume), '\$10.50');
      final area = squareFeet(2.345);
      expect(
        formatter.format(trades.costFor(area, rates, isTyped: true)!.cost),
        '\$28.84',
      );
      expect(priced(area), '\$28.91');
    });

    test('an area in cm² or mm² is rounded as the screen shows it and then '
        'counted in m²: 50cm² costs 0.005 × \$132.00 = \$0.66, never the '
        '\$1.32 of 0.01m² (rule 4.15: "Cost prices the amount on screen")', () {
      const squareMetre = squareTicksPerSquareFoot / 0.09290304;
      MaterialCost costOf(double squareMetres, Unit unit) =>
          trades.costFor(Area(squareMetres * squareMetre, unit: unit), rates)!;

      final small = costOf(0.005, Unit.centimetre);
      expect(formatter.format(small.quantity), '50cm²');
      expect(small.shownAmount, 0.005);
      expect(formatter.format(small.cost), '\$0.66');

      final larger = costOf(0.135, Unit.centimetre);
      expect(formatter.format(larger.quantity), '1,350cm²');
      expect(formatter.format(larger.cost), '\$17.82');

      final third = costOf(1 / 300, Unit.centimetre);
      expect(formatter.format(third.quantity), '33.33cm²');
      expect(third.shownAmount, 0.003333);

      final inMillimetres = costOf(0.0006, Unit.millimetre);
      expect(formatter.format(inMillimetres.quantity), '600mm²');
      expect(formatter.format(inMillimetres.cost), '\$0.08');
    });

    test('a volume in cm³ or mm³ is rounded as the screen shows it and then '
        'counted in m³: 14,400cm³ costs 0.0144 × \$196.00 = \$2.82 and '
        '12,000,000mm³ \$2.35, never the \$1.96 of 0.01m³', () {
      const cubicMetre = 1 / 0.028316846592;
      MaterialCost costOf(double cubicMetres, Unit unit) => trades.costFor(
        cubicFeet(cubicMetres * cubicMetre, unit: unit),
        rates,
      )!;

      final inCentimetres = costOf(0.0144, Unit.centimetre);
      expect(formatter.format(inCentimetres.quantity), '14,400cm³');
      expect(inCentimetres.shownAmount, 0.0144);
      expect(formatter.format(inCentimetres.cost), '\$2.82');

      final inMillimetres = costOf(0.012, Unit.millimetre);
      expect(formatter.format(inMillimetres.quantity), '12,000,000mm³');
      expect(formatter.format(inMillimetres.cost), '\$2.35');
    });

    test('a typed cm² is priced as it was typed, counted in m²: 50.125cm² is '
        '0.0050125m²', () {
      const squareMetre = squareTicksPerSquareFoot / 0.09290304;
      final typed = trades.costFor(
        const Area(0.0050125 * squareMetre, unit: Unit.centimetre),
        rates,
        isTyped: true,
      )!;
      expect(typed.shownAmount, closeTo(0.0050125, 1e-15));
      expect(formatter.format(typed.cost), '\$0.66');
    });

    test('a quantity in acres or board feet at the rate of another unit is '
        'priced by the number on screen: 0.2548acre costs 0.2548 × 43,560 × '
        '\$12.30 = \$136,518.78, never the \$136,530.00 of 11,100ft², 10bf '
        '10 ÷ 12 × \$6.50 = \$5.42, never the \$5.40 of 0.83ft³, and '
        '0.83ft³ of lumber 0.83 × 12 ÷ 1,000 × \$412.00 = \$4.10', () {
      final inAcres = MaterialCost(
        quantity: squareFeet(11100, unit: Unit.acre),
        rate: const CostRate(unit: RateUnit.squareFoot, dollars: 12.3),
      );
      final inBoardFeet = MaterialCost(
        quantity: cubicFeet(10 / 12, unit: Unit.boardFoot),
        rate: const CostRate(unit: RateUnit.cubicFoot, dollars: 6.5),
      );
      final lumber = MaterialCost(
        quantity: cubicFeet(10 / 12),
        rate: const CostRate(unit: RateUnit.thousandBoardFeet, dollars: 412),
      );

      expect(formatter.format(inAcres.quantity), '0.2548acre');
      expect(inAcres.shownAmount, closeTo(11099.088, 1e-9));
      expect(formatter.format(inAcres.cost), '\$136,518.78');
      expect(formatter.format(inBoardFeet.quantity), '10bf');
      expect(formatter.format(inBoardFeet.cost), '\$5.42');
      expect(formatter.format(lumber.quantity), '0.83ft³');
      expect(formatter.format(lumber.cost), '\$4.10');
    });

    test('the cost is worked out exactly and rounded to the cent one time, on '
        'the screen (decision tree row 722): 33.036yd³ at \$17.23 with 7% '
        'waste is 60,905.49996 cents and reads \$609.05, never \$609.06', () {
      const rate = CostRate(
        unit: RateUnit.cubicYard,
        dollars: 17.23,
        wastePercent: 7,
      );
      final cost = trades.costFor(cubicFeet(33.036 * 27, unit: Unit.yard), [
        rate,
      ], isTyped: true)!;
      expect(cost.cost.cents, 60905.49996);
      expect(formatter.format(cost.cost), '\$609.05');
    });

    test('a half cent still rounds up: 2.81 sheets at \$14.50 is 4,074.5 '
        'cents and reads \$40.75', () {
      final cost = trades.costFor(
        const Scalar(2.8125),
        rates,
        isSheetCount: true,
      )!;
      expect(cost.cost.cents, 4074.5);
      expect(formatter.format(cost.cost), '\$40.75');
    });

    test('a long product stays exact: 123,456.78yd³ at \$98.765 with 7.125% '
        'waste is 1,306,197,500.9164875 cents, and 2 × 10¹⁵ sheets cost '
        '2.9 × 10¹⁸ cents', () {
      const rate = CostRate(
        unit: RateUnit.cubicYard,
        dollars: 98.765,
        wastePercent: 7.125,
      );
      final cost = trades.costFor(cubicFeet(123456.78 * 27, unit: Unit.yard), [
        rate,
      ])!;
      expect(cost.cost.cents, 1306197500.9164875);
      expect(formatter.format(cost.cost), '\$13,061,975.01');
      final sheets = trades.costFor(
        const Scalar(2e15),
        rates,
        isSheetCount: true,
      )!;
      expect(sheets.cost.cents, 2.9e18);
    });

    test('every one of the fifteen digits a number can have counts: a typed '
        'count of 1,234,567.89012345 at \$1.00 a sheet is 123,456,789.012345 '
        'cents', () {
      final cost = trades.costFor(
        const Scalar(1234567.89012345),
        const [CostRate(unit: RateUnit.sheet, dollars: 1)],
        isSheetCount: true,
        isTyped: true,
      )!;
      expect(cost.cost.cents, 123456789.012345);
    });

    test('a volume is priced in the unit it was first made in, so a unit tap '
        'never changes its cost: 2ft³ with \$150.00/yd³ saved costs \$11.11, '
        'and still \$11.11 once Yards writes it as 0.07yd³, never \$10.50 '
        '(row 624, Case 4; CA-1517 criterion 4)', () {
      const yards = CostRate(unit: RateUnit.cubicYard, dollars: 150);
      const feet = CostRate(unit: RateUnit.cubicFoot, dollars: 150 / 27);
      const madeInFeet = Volume(2);
      final tapped = madeInFeet.spelledIn(Unit.yard);

      final before = trades.costFor(madeInFeet, [yards, feet], isTyped: true)!;
      final after = trades.costFor(tapped, [yards, feet], isTyped: true)!;

      expect(formatter.format(before.cost), '\$11.11');
      expect(formatter.format(after.cost), '\$11.11');
      expect(after.rate, feet);
      expect(after.quantity, madeInFeet);
      expect(trades.costFor(tapped, [yards]), isNull);
    });

    test('an area is priced in the unit it was first made in, so a unit tap '
        'never changes its cost: 100ft² with \$12.30/ft² saved costs '
        '\$1,230.00, and still \$1,230.00 once Yards writes it as 11.11yd² '
        'or Acres as 0.0023 acres, never the \$1,366.67 of 11.11yd² at '
        '\$123.00/yd² (row 624)', () {
      const feet = CostRate(unit: RateUnit.squareFoot, dollars: 12.3);
      const yards = CostRate(unit: RateUnit.squareYard, dollars: 123);
      final madeInFeet = squareFeet(100);
      final inYards = madeInFeet.spelledIn(Unit.yard);
      final inAcres = madeInFeet.spelledIn(Unit.acre);

      final before = trades.costFor(madeInFeet, [yards, feet], isTyped: true)!;
      final afterYards = trades.costFor(inYards, [yards, feet], isTyped: true)!;
      final afterAcres = trades.costFor(inAcres, [yards, feet], isTyped: true)!;

      expect(formatter.format(before.cost), '\$1,230.00');
      expect(formatter.format(afterYards.cost), '\$1,230.00');
      expect(formatter.format(afterAcres.cost), '\$1,230.00');
      expect(afterYards.rate, feet);
      expect(afterYards.quantity, madeInFeet);
      expect(inYards.firstMadeIn, Unit.foot);
      expect(inYards, isNot(squareFeet(100, unit: Unit.yard)));
      expect(trades.costFor(inYards, [yards]), isNull);
    });

    test('the cost uses the exact converted price: 2in² at \$12.30/ft² '
        'converted to in², 0.085417, is \$0.17, never the \$0.18 of a '
        'rounded \$0.09/in² (row 626)', () {
      const converted = CostRate(
        unit: RateUnit.squareInch,
        dollars: 12.3 / 144,
      );
      final cost = trades.costFor(squareFeet(2 / 144, unit: Unit.inch), const [
        converted,
      ], isTyped: true)!;
      expect(formatter.format(cost.cost), '\$0.17');
    });

    test('a slab of 1.98yd³ at \$150.00/yd³ costs the 1.98yd³ on screen, '
        '\$297.00, never an order amount rounded up to 2yd³ (rows 624 and '
        '625)', () {
      expect(priced(cubicFeet(1.98 * 27, unit: Unit.yard)), '\$297.00');
    });

    test('a volume that lands in yd³ is priced in yd³, the unit it was '
        'first shown in: 450ft³ lands as 16.67yd³ and costs 16.67yd³ × '
        '\$150.00 = \$2,500.50, never the \$2,500.00 of 450ft³ at the ft³ '
        'price, and still \$2,500.50 after Feet writes it as 450ft³ (rows '
        '624 and 625)', () {
      const yards = CostRate(unit: RateUnit.cubicYard, dollars: 150);
      const feet = CostRate(unit: RateUnit.cubicFoot, dollars: 150 / 27);
      final landed = const Volume(
        450,
      ).shownAsAnswerUnder(MeasurementSystem.imperial, writtenCubicFeet: 450);
      final tapped = landed.spelledIn(Unit.foot);

      final cost = trades.costFor(landed, const [feet, yards])!;
      final afterTap = trades.costFor(tapped, const [feet, yards])!;

      expect(landed.unit, Unit.yard);
      expect(landed.firstMadeIn, Unit.foot);
      expect(formatter.format(cost.cost), '\$2,500.50');
      expect(cost.rate, yards);
      expect(formatter.format(afterTap.cost), '\$2,500.50');
      expect(trades.costFor(landed, const [feet]), isNull);
    });

    test('under Metric, and for a typed volume, the unit first shown is the '
        'unit it was made in: 450ft³ costs 450ft³ at the ft³ price, and '
        '30ft³ typed costs \$195.00 at \$6.50/ft³ with no yd³ price saved', () {
      const feet = CostRate(unit: RateUnit.cubicFoot, dollars: 6.5);
      const yards = CostRate(unit: RateUnit.cubicYard, dollars: 150);

      final metric = trades.costFor(
        const Volume(
          450,
        ).shownAsAnswerUnder(MeasurementSystem.metric, writtenCubicFeet: 450),
        const [feet, yards],
      )!;
      final typed = trades.costFor(const Volume(30), const [
        feet,
      ], isTyped: true)!;

      expect(metric.rate, feet);
      expect(formatter.format(metric.cost), '\$2,925.00');
      expect(formatter.format(typed.cost), '\$195.00');
    });

    test('a volume of less than one cubic yard in ft³ shows in ft³ and is '
        'priced there, and one first made in yd³ in yd³: 26ft³ at '
        '\$6.50/ft³ is \$169.00, 27ft³ lands as 1.00yd³ at \$150.00', () {
      const feet = CostRate(unit: RateUnit.cubicFoot, dollars: 6.5);
      const yards = CostRate(unit: RateUnit.cubicYard, dollars: 150);

      Volume landed(double cubicFeet) => Volume(cubicFeet).shownAsAnswerUnder(
        MeasurementSystem.imperial,
        writtenCubicFeet: cubicFeet,
      );
      final under = trades.costFor(landed(26), const [feet, yards])!;
      final atOne = trades.costFor(landed(27), const [feet, yards])!;

      expect(formatter.format(under.cost), '\$169.00');
      expect(formatter.format(atOne.cost), '\$150.00');
      expect(
        const Volume(27, unit: Unit.inch)
            .shownAsAnswerUnder(
              MeasurementSystem.imperial,
              writtenCubicFeet: 27,
            )
            .unit,
        Unit.inch,
      );
    });

    group('the volume a tape lands, at \$6.50/ft³ and \$150.00/yd³', () {
      const saved = [
        CostRate(unit: RateUnit.cubicFoot, dollars: 6.5),
        CostRate(unit: RateUnit.cubicYard, dollars: 150),
      ];
      const metric = CalculatorPreferences(system: MeasurementSystem.metric);

      Tape press(String keys, {Tape tape = const Tape()}) {
        var current = tape;
        for (final key in keys.split(' ')) {
          final outcome = switch (key) {
            'ft' => current.pressUnit(Unit.foot),
            'yd' => current.pressUnit(Unit.yard),
            'm' => current.pressUnit(Unit.metre),
            '+' => current.pressOperator(Operator.add),
            '×' => current.pressOperator(Operator.multiply),
            '(' => current.openNewBracket(),
            '=' => current.pressEquals(),
            _ => current.typeDigit(key),
          };
          current = switch (outcome) {
            TapeChanged(:final tape) => tape,
            _ => throw StateError('$key was refused: $outcome'),
          };
        }
        return current;
      }

      Quantity landed(Tape tape) => (tape.chips.last as ResultChip).value;

      String shownAndCost(Tape tape) =>
          '${formatter.format(landed(tape))} '
          '${formatter.format(trades.costFor(landed(tape), saved)!.cost)}';

      test('( 50 Feet Feet Feet ) = stays 50ft³ on screen and costs 50ft³ × '
          '\$6.50 = \$325.00, never the \$277.50 of 1.85yd³; 30ft³ costs '
          '\$195.00', () {
        expect(shownAndCost(press('( 5 0 ft ft ft =')), '50ft³ \$325.00');
        expect(shownAndCost(press('( 3 0 ft ft ft =')), '30ft³ \$195.00');
      });

      test('( 50 Feet Feet Feet ) = keeps its \$325.00 once Yards writes it '
          'as 1.85yd³', () {
        expect(shownAndCost(press('( 5 0 ft ft ft = yd')), '1.85yd³ \$325.00');
      });

      test('50 Feet Feet × 9 Feet = lands as 16.67yd³ and costs \$2,500.50, '
          'and still \$2,500.50 once Feet writes it as 450ft³', () {
        expect(
          shownAndCost(press('5 0 ft ft × 9 ft =')),
          '16.67yd³ \$2,500.50',
        );
        expect(
          shownAndCost(press('5 0 ft ft × 9 ft = ft')),
          '450ft³ \$2,500.50',
        );
      });

      test('a new System of units never changes the cost: 12 Feet × 12 Feet × '
          '3.125 Feet = costs \$2,500.50 under Imperial, once Metric arrives, '
          'and back under Imperial', () {
        final tape = press('1 2 ft × 1 2 ft × 3 . 1 2 5 ft =');
        final underMetric = tape.withPreferences(metric);

        expect(shownAndCost(tape), '16.67yd³ \$2,500.50');
        expect(shownAndCost(underMetric), '16.67yd³ \$2,500.50');
        expect(
          shownAndCost(
            underMetric.withPreferences(CalculatorPreferences.defaults),
          ),
          '16.67yd³ \$2,500.50',
        );
      });

      test('nor does it change the cost of a volume it writes in another '
          'unit: 2 Meters × 3 Feet × 1 Foot = reads 19.69ft³, then 0.56m³ '
          'once Metric arrives, and costs \$127.99 both times', () {
        final tape = press('2 m × 3 ft × 1 ft =');

        expect(shownAndCost(tape), '19.69ft³ \$127.99');
        expect(shownAndCost(tape.withPreferences(metric)), '0.56m³ \$127.99');
      });

      test('the same volume landed under Metric stays in ft³ and is priced '
          'there, also once Imperial arrives: 450ft³ costs \$2,925.00', () {
        final tape = press(
          '5 0 ft ft × 9 ft =',
          tape: const Tape(preferences: metric),
        );

        expect(shownAndCost(tape), '450ft³ \$2,925.00');
        expect(
          shownAndCost(tape.withPreferences(CalculatorPreferences.defaults)),
          '450ft³ \$2,925.00',
        );
      });
    });

    test('recount prices the same quantity at another rate or waste, and '
        'refuses a rate per another unit or one that prices nothing, so '
        'the pill keeps the last good one', () {
      final cost = trades.costFor(squareFeet(16000), rates)!;

      final fifteen = cost.recount(cost.rate.copyWith(dollars: 15))!;
      expect(formatter.format(fifteen.cost), '\$240,000.00');
      expect(fifteen.quantity, cost.quantity);

      final wasted = cost.recount(cost.rate.copyWith(wastePercent: 10))!;
      expect(formatter.format(wasted.cost), '\$216,480.00');

      expect(
        cost.recount(const CostRate(unit: RateUnit.cubicYard, dollars: 15)),
        isNull,
      );
      expect(cost.recount(cost.rate.copyWith(dollars: -5)), isNull);
      expect(cost.recount(cost.rate.copyWith(wastePercent: -5)), isNull);
    });

    test('a value is priced at a given rate by the number on screen, in '
        'whatever unit it is written: at \$6.50/ft³ 36ft³ costs \$234.00 and '
        'its 1.33yd³ 1.33 × 27 × \$6.50 = \$233.42, a half cent rounded up; '
        '9ft³ costs \$50.00 at \$150.00/yd³; and at \$31.00/yd² 9ft² costs '
        '\$31.00 and 5ft² \$17.22, never the \$17.36 of 0.56yd²', () {
      const perCubicFoot = CostRate(unit: RateUnit.cubicFoot, dollars: 6.5);
      const perSquareYard = CostRate(unit: RateUnit.squareYard, dollars: 31);
      String? costAt(CostRate rate, Quantity value) =>
          switch (trades.costAt(rate, value)) {
            final cost? => formatter.format(cost.cost),
            null => null,
          };

      expect(costAt(perCubicFoot, const Volume(36)), '\$234.00');
      expect(
        costAt(perCubicFoot, const Volume(36, unit: Unit.yard)),
        '\$233.42',
      );
      expect(
        trades
            .costAt(perCubicFoot, const Volume(36, unit: Unit.yard))!
            .cost
            .cents,
        23341.5,
      );
      expect(
        costAt(
          const CostRate(unit: RateUnit.cubicYard, dollars: 150),
          const Volume(9),
        ),
        '\$50.00',
      );
      expect(costAt(perSquareYard, squareFeet(9)), '\$31.00');
      expect(costAt(perSquareYard, squareFeet(5)), '\$17.22');
    });

    test('a value written in acres or in board feet is priced by the number '
        'on screen at a given rate too: 11,100ft² written as 0.2548acre '
        'costs \$136,518.78 at \$12.30/ft², 10bf that is no lumber '
        '0.83333… × \$6.50 = \$5.42, and 56bf of lumber written as 4.67ft³ '
        '56.04 × \$0.412 = \$23.09', () {
      const perSquareFoot = CostRate(unit: RateUnit.squareFoot, dollars: 12.3);
      const perCubicFoot = CostRate(unit: RateUnit.cubicFoot, dollars: 6.5);
      const perThousand = CostRate(
        unit: RateUnit.thousandBoardFeet,
        dollars: 412,
      );

      final inAcres = trades.costAt(
        perSquareFoot,
        squareFeet(11100).spelledIn(Unit.acre),
      )!;
      final inBoardFeet = trades.costAt(
        perCubicFoot,
        const Volume(10 / 12).spelledIn(Unit.boardFoot),
      )!;
      final lumber = trades.costAt(
        perThousand,
        const Volume(56 / 12, unit: Unit.boardFoot).spelledIn(Unit.foot),
      )!;

      expect(formatter.format(inAcres.cost), '\$136,518.78');
      expect(formatter.format(inBoardFeet.cost), '\$5.42');
      expect(formatter.format(lumber.cost), '\$23.09');
    });

    test('a given rate prices its own kind of quantity only: no area at a '
        'volume rate, no lumber per cubic foot nor cubic feet per thousand '
        'board feet, no bare number, and nothing of zero or less or at a '
        'rate below zero', () {
      const perCubicFoot = CostRate(unit: RateUnit.cubicFoot, dollars: 6.5);
      const perSheet = CostRate(unit: RateUnit.sheet, dollars: 14.5);
      const perThousand = CostRate(
        unit: RateUnit.thousandBoardFeet,
        dollars: 412,
      );
      const lumber = Volume(1000 / 12, unit: Unit.boardFoot);

      expect(trades.costAt(perCubicFoot, squareFeet(9)), isNull);
      expect(trades.costAt(perCubicFoot, lumber.spelledIn(Unit.foot)), isNull);
      expect(trades.costAt(perCubicFoot, lumber), isNull);
      expect(trades.costAt(perThousand, const Volume(36)), isNull);
      expect(
        formatter.format(trades.costAt(perThousand, lumber)!.cost),
        '\$412.00',
      );
      expect(trades.costAt(perSheet, const Scalar(2)), isNull);
      expect(
        trades.costAt(perCubicFoot, const Scalar(2), isSheetCount: true),
        isNull,
      );
      expect(
        formatter.format(
          trades.costAt(perSheet, const Scalar(2), isSheetCount: true)!.cost,
        ),
        '\$29.00',
      );
      expect(trades.costAt(perCubicFoot, const Volume(0)), isNull);
      expect(
        trades.costAt(perCubicFoot.copyWith(dollars: -1), const Volume(36)),
        isNull,
      );
    });

    test('a cost is equal to another of the same quantity and rate, and to '
        'nothing else', () {
      final one = trades.costFor(squareFeet(16000), rates)!;
      final same = trades.costFor(squareFeet(16000), rates)!;
      final other = trades.costFor(squareFeet(60), rates)!;
      expect(one, same);
      expect(one, isNot(other));
      expect(one.recount(one.rate.copyWith(dollars: 15)), isNot(one));
      final typed = trades.costFor(squareFeet(16000), rates, isTyped: true)!;
      expect(typed, isNot(one));
      expect(typed.recount(typed.rate.copyWith(dollars: 15))!.isTyped, isTrue);
    });
  });
}
