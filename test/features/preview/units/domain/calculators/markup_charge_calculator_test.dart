import 'package:construculator/features/preview/domain/calculators/markup_charge_calculator.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_charge_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:flutter_test/flutter_test.dart';

const _flooring = MarkupLine(
  id: 'flooring',
  category: MarkupCategory.material,
  quantity: 410.67,
  unitPriceCents: 250,
  costCents: 102668,
);
const _paint = MarkupLine(
  id: 'paint',
  category: MarkupCategory.material,
  quantity: 3.3,
  unitPriceCents: 5200,
  costCents: 17160,
);
const _drywall = MarkupLine(
  id: 'drywall',
  category: MarkupCategory.material,
  quantity: 14.575,
  unitPriceCents: 1450,
  costCents: 21134,
);
const _seamTape = MarkupLine(
  id: 'seamTape',
  category: MarkupCategory.material,
  quantity: 3,
  unitPriceCents: 900,
  costCents: 2700,
);
const _hangAndFinish = MarkupLine(
  id: 'hangAndFinish',
  category: MarkupCategory.labor,
  quantity: 16,
  unitPriceCents: 5200,
  costCents: 83200,
);
const _closetShelving = MarkupLine(
  id: 'closetShelving',
  category: MarkupCategory.labor,
  quantity: 10,
  unitPriceCents: 7250,
  costCents: 72500,
);
const _excavator = MarkupLine(
  id: 'excavator',
  category: MarkupCategory.equipment,
  quantity: 4,
  unitPriceCents: 14500,
  costCents: 58000,
);
const _delivery = MarkupLine(
  id: 'delivery',
  category: MarkupCategory.equipment,
  quantity: 1,
  unitPriceCents: 8500,
  costCents: 8500,
);

const _estimate = [
  _flooring,
  _paint,
  _drywall,
  _seamTape,
  _hangAndFinish,
  _closetShelving,
  _excavator,
  _delivery,
];

MarkupValue _percent(double rate) =>
    MarkupValue(type: MarkupValueType.percentage, value: rate);

MarkupValue _dollars(double amount) =>
    MarkupValue(type: MarkupValueType.amount, value: amount);

MarkupConfiguration _overall(MarkupValue value) =>
    MarkupConfiguration(overallType: MarkupType.overall, overallValue: value);

MarkupConfiguration _granular({
  MarkupValue? material,
  MarkupValue? labor,
  MarkupValue? equipment,
}) => MarkupConfiguration(
  overallType: MarkupType.granular,
  overallValue: _percent(0),
  materialValue: material,
  laborValue: labor,
  equipmentValue: equipment,
);

MarkupCharge _charge(List<MarkupLine> lines, MarkupConfiguration config) =>
    const MarkupChargeCalculator().calculate(
      lines: lines,
      configuration: config,
    );

MarkupCategoryCharge _category(MarkupCharge charge, MarkupCategory category) =>
    charge.categories.firstWhere((entry) => entry.category == category);

int _amountOf(MarkupCharge charge, String lineId) => charge.categories
    .expand((category) => category.lines)
    .firstWhere((line) => line.lineId == lineId)
    .amountCents;

List<int> _categoryCharges(MarkupCharge charge) =>
    charge.categories.map((category) => category.chargeCents).toList();

List<int> _categoryMarkups(MarkupCharge charge) =>
    charge.categories.map((category) => category.markupCents).toList();

void main() {
  group('MarkupChargeCalculator', () {
    group('cost', () {
      test('adds up to the estimate cost per category and in total', () {
        final charge = _charge(_estimate, _overall(_percent(0)));

        expect(_category(charge, MarkupCategory.material).costCents, 143662);
        expect(_category(charge, MarkupCategory.labor).costCents, 155700);
        expect(_category(charge, MarkupCategory.equipment).costCents, 66500);
        expect(charge.costCents, 365862);
      });

      test(
        r'is the cost of the line as the estimate shows it, and with 0% or '
        r'$0.00 the amount is the same (22.5 ft² at $8.75 with 10% waste)',
        () {
          const tile = MarkupLine(
            id: 'tile',
            category: MarkupCategory.material,
            quantity: 24.75,
            unitPriceCents: 875,
            costCents: 21657,
          );

          for (final markup in [
            _overall(_percent(0)),
            _overall(_dollars(0)),
            _granular(material: _percent(0)),
            _granular(material: _dollars(0)),
            _granular(),
          ]) {
            final charge = _charge([tile], markup);

            expect(charge.costCents, 21657);
            expect(_amountOf(charge, 'tile'), 21657);
          }
        },
      );

      test('weighs a flat amount by the cost of each line', () {
        final charge = _charge(const [
          MarkupLine(
            id: 'no-hours',
            category: MarkupCategory.labor,
            quantity: 0,
            unitPriceCents: 0,
            costCents: 30000,
          ),
          MarkupLine(
            id: 'paint',
            category: MarkupCategory.material,
            quantity: 1,
            unitPriceCents: 10000,
            costCents: 10000,
          ),
        ], _overall(_dollars(40)));

        expect(_categoryMarkups(charge), [1000, 3000, 0]);
      });
    });

    group('labor with a percentage', () {
      MarkupLine labor(double hours, int costCents) => MarkupLine(
        id: 'labor',
        category: MarkupCategory.labor,
        quantity: hours,
        unitPriceCents: hours == 0 ? 0 : (costCents / hours).round(),
        costCents: costCents,
      );

      test(r'rounds the price once, after the markup (10 h, $731.25 at 15% is '
          r'$84.09 an hour and $840.90)', () {
        final charge = _charge([labor(10, 73125)], _overall(_percent(15)));

        expect(_amountOf(charge, 'labor'), 84090);
        expect(charge.costCents, 73125);
      });

      test(r'counts a line with no hours as 1 ($500.00 at 15% is $575.00)', () {
        final charge = _charge([labor(0, 50000)], _overall(_percent(15)));

        expect(_amountOf(charge, 'labor'), 57500);
      });

      test('rounds the amount of part of an hour to the cent', () {
        final charge = _charge([labor(1.5, 10000)], _overall(_percent(10)));

        expect(_amountOf(charge, 'labor'), 11000);
      });

      test('uses the labor rate of a per category markup', () {
        final charge = _charge([
          labor(10, 73125),
        ], _granular(material: _percent(50), labor: _percent(15)));

        expect(_amountOf(charge, 'labor'), 84090);
      });

      test('leaves material on its own rounded unit price', () {
        final charge = _charge(const [
          MarkupLine(
            id: 'material',
            category: MarkupCategory.material,
            quantity: 10,
            unitPriceCents: 7313,
            costCents: 73125,
          ),
        ], _overall(_percent(15)));

        expect(_amountOf(charge, 'material'), 84100);
      });
    });

    group('overall percentage', () {
      test('0% charges exactly the cost', () {
        final charge = _charge(_estimate, _overall(_percent(0)));

        expect(charge.chargeCents, 365862);
        expect(charge.markupCents, 0);
      });

      test('10% matches the ticket example', () {
        final charge = _charge(_estimate, _overall(_percent(10)));

        expect(_categoryCharges(charge), [158027, 171270, 73150]);
        expect(charge.chargeCents, 402447);
        expect(charge.markupCents, 36585);
      });

      test('15% matches the ticket example', () {
        final charge = _charge(_estimate, _overall(_percent(15)));

        expect(_categoryCharges(charge), [165423, 179060, 76475]);
        expect(charge.chargeCents, 420958);
        expect(charge.markupCents, 55096);
      });

      test('20% matches the ticket example', () {
        final charge = _charge(_estimate, _overall(_percent(20)));

        expect(_categoryCharges(charge), [172394, 186840, 79800]);
        expect(charge.chargeCents, 439034);
        expect(charge.markupCents, 73172);
      });

      test('rounds the unit price before multiplying by the quantity', () {
        final charge = _charge([_flooring], _overall(_percent(15)));

        expect(_amountOf(charge, 'flooring'), 118273);
      });

      test('rounds a half cent of unit price up', () {
        final charge = _charge([_closetShelving], _overall(_percent(15)));

        expect(_amountOf(charge, 'closetShelving'), 83380);
      });

      test('marks up a single line', () {
        final charge = _charge([_seamTape], _overall(_percent(15)));

        expect(charge.chargeCents, 3105);
        expect(charge.markupCents, 405);
      });

      test('marks up the delivery fee line like any other line', () {
        final charge = _charge([_delivery], _overall(_percent(15)));

        expect(charge.chargeCents, 9775);
      });
    });

    group('per category percentage', () {
      test('20%, 15%, 15% matches the ticket example', () {
        final charge = _charge(
          _estimate,
          _granular(
            material: _percent(20),
            labor: _percent(15),
            equipment: _percent(15),
          ),
        );

        expect(_categoryMarkups(charge), [28732, 23360, 9975]);
        expect(charge.chargeCents, 427929);
        expect(charge.markupCents, 62067);
      });

      test('15%, 25%, 15% matches the ticket example', () {
        final charge = _charge(
          _estimate,
          _granular(
            material: _percent(15),
            labor: _percent(25),
            equipment: _percent(15),
          ),
        );

        expect(_categoryMarkups(charge), [21761, 38930, 9975]);
        expect(charge.chargeCents, 436528);
        expect(charge.markupCents, 70666);
      });

      test('a category without a value is charged at cost', () {
        final charge = _charge(_estimate, _granular(material: _percent(20)));

        expect(_categoryMarkups(charge), [28732, 0, 0]);
      });
    });

    group('flat amount for one category', () {
      test('labor \$200.00 splits by line cost between its two lines', () {
        final charge = _charge(
          _estimate,
          _granular(
            material: _percent(20),
            labor: _dollars(200),
            equipment: _percent(10),
          ),
        );

        expect(_amountOf(charge, 'hangAndFinish'), 93888);
        expect(_amountOf(charge, 'closetShelving'), 81810);
        expect(_categoryMarkups(charge), [28732, 19998, 6650]);
        expect(charge.chargeCents, 421242);
        expect(charge.markupCents, 55380);
      });

      test('gives the leftover cent to the larger remainder', () {
        final charge = _charge([
          _seamTape,
          _flooring,
        ], _granular(material: _dollars(0.01)));

        expect(_amountOf(charge, 'seamTape'), 2700);
        expect(_amountOf(charge, 'flooring'), 102668);
      });

      test('gives the leftover cent to the line entered first on a tie', () {
        const first = MarkupLine(
          id: 'first',
          category: MarkupCategory.material,
          quantity: 1,
          unitPriceCents: 1000,
          costCents: 1000,
        );
        const second = MarkupLine(
          id: 'second',
          category: MarkupCategory.material,
          quantity: 1,
          unitPriceCents: 1000,
          costCents: 1000,
        );

        final charge = _charge([
          first,
          second,
        ], _granular(material: _dollars(0.01)));

        expect(_amountOf(charge, 'first'), 1001);
        expect(_amountOf(charge, 'second'), 1000);
      });

      test(
        'a flat amount on one category can differ a little from the amount typed',
        () {
          final charge = _charge(
            _estimate,
            _granular(material: _dollars(333.33)),
          );

          expect(_category(charge, MarkupCategory.material).markupCents, 33325);
        },
      );

      test('is not applied to a category that has no lines', () {
        final charge = _charge([
          _hangAndFinish,
        ], _granular(material: _dollars(50)));

        expect(charge.markupCents, 0);
      });

      test(
        'a quantity 0 line keeps its cost, and a share below half a cent per unit rounds to 0',
        () {
          const freeA = MarkupLine(
            id: 'freeA',
            category: MarkupCategory.material,
            quantity: 0,
            unitPriceCents: 1000,
            costCents: 0,
          );
          const freeB = MarkupLine(
            id: 'freeB',
            category: MarkupCategory.material,
            quantity: 5,
            unitPriceCents: 0,
            costCents: 0,
          );

          final charge = _charge([
            freeA,
            freeB,
          ], _granular(material: _dollars(0.03)));

          expect(_amountOf(charge, 'freeA'), 0);
          expect(_amountOf(charge, 'freeB'), 0);
        },
      );
    });

    group('overall flat amount', () {
      test('\$500.00 matches the ticket example', () {
        final charge = _charge(_estimate, _overall(_dollars(500)));

        expect(_categoryCharges(charge), [163295, 176979, 75588]);
        expect(charge.chargeCents, 415862);
        expect(charge.markupCents, 50000);
      });

      test('splits across the categories first, then across the lines', () {
        final charge = _charge(_estimate, _overall(_dollars(500)));

        expect(_category(charge, MarkupCategory.material).markupCents, 19633);
        expect(_category(charge, MarkupCategory.labor).markupCents, 21279);
        expect(_category(charge, MarkupCategory.equipment).markupCents, 9088);
        expect(_amountOf(charge, 'flooring'), 116699);
        expect(_amountOf(charge, 'hangAndFinish'), 83200 + 11371);
        expect(_amountOf(charge, 'closetShelving'), 72500 + 9908);
      });

      test('\$300.00 gives the categories 117.80, 127.67 and 54.53', () {
        final charge = _charge(_estimate, _overall(_dollars(300)));

        expect(_categoryMarkups(charge), [11780, 12767, 5453]);
      });

      test('one cent goes to labor, the largest share', () {
        final charge = _charge(_estimate, _overall(_dollars(0.01)));

        expect(_categoryMarkups(charge), [0, 1, 0]);
      });

      test('gives a tied cent to the category listed first', () {
        const material = MarkupLine(
          id: 'material',
          category: MarkupCategory.material,
          quantity: 1,
          unitPriceCents: 1000,
          costCents: 1000,
        );
        const labor = MarkupLine(
          id: 'labor',
          category: MarkupCategory.labor,
          quantity: 1,
          unitPriceCents: 1000,
          costCents: 1000,
        );

        final charge = _charge([labor, material], _overall(_dollars(0.01)));

        expect(_categoryMarkups(charge), [1, 0, 0]);
      });

      test('skips a category that has no lines', () {
        final charge = _charge([
          _flooring,
          _hangAndFinish,
        ], _overall(_dollars(100)));

        expect(_category(charge, MarkupCategory.equipment).markupCents, 0);
        expect(charge.markupCents, 10000);
      });
    });

    group('edge cases', () {
      test('an estimate without lines has no money at all', () {
        final charge = _charge([], _overall(_percent(15)));

        expect(charge.costCents, 0);
        expect(charge.chargeCents, 0);
        expect(charge.categories.every((entry) => entry.lines.isEmpty), isTrue);
      });

      test('an amount on an estimate without lines is not applied', () {
        final charge = _charge([], _overall(_dollars(100)));

        expect(charge.chargeCents, 0);
      });

      test('keeps the lines in the order they were entered', () {
        final charge = _charge(_estimate, _overall(_percent(15)));

        expect(
          _category(
            charge,
            MarkupCategory.material,
          ).lines.map((line) => line.lineId),
          ['flooring', 'paint', 'drywall', 'seamTape'],
        );
      });

      test('does not overflow on a very large estimate', () {
        const huge = MarkupLine(
          id: 'huge',
          category: MarkupCategory.material,
          quantity: 5000000,
          unitPriceCents: 100000000,
          costCents: 500000000000000,
        );

        final charge = _charge([huge], _overall(_percent(10)));

        expect(charge.costCents, 500000000000000);
        expect(charge.chargeCents, 550000000000000);
      });
    });

    group('fractional rates', () {
      test('7.5% rounds a half cent of unit price up', () {
        final charge = _charge([_seamTape], _overall(_percent(7.5)));

        expect(_amountOf(charge, 'seamTape'), 2904);
      });

      test('12.25% keeps both decimals of the rate', () {
        final charge = _charge([_delivery], _overall(_percent(12.25)));

        expect(_amountOf(charge, 'delivery'), 9541);
      });

      test('1.1% is not pushed up by floating point noise in the rate', () {
        const line = MarkupLine(
          id: 'line',
          category: MarkupCategory.material,
          quantity: 1,
          unitPriceCents: 10000,
          costCents: 10000,
        );

        final charge = _charge([line], _overall(_percent(1.1)));

        expect(_amountOf(charge, 'line'), 10110);
      });

      test('1.15% is not lost to floating point noise in the rate', () {
        const line = MarkupLine(
          id: 'line',
          category: MarkupCategory.material,
          quantity: 1,
          unitPriceCents: 10000,
          costCents: 10000,
        );

        final charge = _charge([line], _overall(_percent(1.15)));

        expect(_amountOf(charge, 'line'), 10115);
      });
    });

    group('quantities and dollars that are not exact in binary', () {
      MarkupLine lineOf(double quantity, int unitPriceCents) => MarkupLine(
        id: 'line',
        category: MarkupCategory.material,
        quantity: quantity,
        unitPriceCents: unitPriceCents,
        costCents: (quantity * unitPriceCents).round(),
      );

      test('a quantity of 8.2 does not lose a cent', () {
        final charge = _charge([lineOf(8.2, 1000000)], _overall(_percent(100)));

        expect(_amountOf(charge, 'line'), 16400000);
      });

      test('a quantity of 0.1 + 0.2 does not gain a cent', () {
        final charge = _charge([
          lineOf(0.1 + 0.2, 1000000),
        ], _overall(_percent(100)));

        expect(_amountOf(charge, 'line'), 600000);
      });

      test('keeps six decimals of the quantity', () {
        final charge = _charge([
          lineOf(0.000123, 100000000),
        ], _overall(_percent(100)));

        expect(_amountOf(charge, 'line'), 24600);
      });

      test('a flat amount of \$1.15 is not lost to floating point noise', () {
        final charge = _charge([
          lineOf(1, 1000),
        ], _granular(material: _dollars(1.15)));

        expect(charge.markupCents, 115);
      });
    });

    group('zero is a real choice', () {
      test('granular 0% and a granular \$0.00 both charge the cost', () {
        final charge = _charge(
          _estimate,
          _granular(
            material: _percent(0),
            labor: _dollars(0),
            equipment: _percent(0),
          ),
        );

        expect(charge.chargeCents, 365862);
      });

      test('an overall \$0.00 charges the cost', () {
        final charge = _charge(_estimate, _overall(_dollars(0)));

        expect(charge.chargeCents, 365862);
      });
    });

    group('flat amount edge cases', () {
      MarkupLine lineOf(
        String id,
        MarkupCategory category,
        int unitPriceCents,
      ) => MarkupLine(
        id: id,
        category: category,
        quantity: 1,
        unitPriceCents: unitPriceCents,
        costCents: unitPriceCents,
      );

      test('a zero cost line gets nothing when a sibling costs money', () {
        final charge = _charge([
          lineOf('free', MarkupCategory.material, 0),
          lineOf('paid', MarkupCategory.material, 1000),
        ], _granular(material: _dollars(0.10)));

        expect(_amountOf(charge, 'free'), 0);
        expect(_amountOf(charge, 'paid'), 1010);
      });

      test('a zero cost line gets none of a large flat amount either', () {
        final charge = _charge([
          lineOf('free', MarkupCategory.material, 0),
          lineOf('paid', MarkupCategory.material, 10),
        ], _granular(material: _dollars(0.08)));

        expect(_amountOf(charge, 'free'), 0);
        expect(_amountOf(charge, 'paid'), 18);
      });

      test('a zero cost category gets nothing when another costs money', () {
        final charge = _charge([
          lineOf('free', MarkupCategory.material, 0),
          lineOf('paid', MarkupCategory.labor, 1000),
        ], _overall(_dollars(0.10)));

        expect(_categoryMarkups(charge), [0, 10, 0]);
      });

      test('a flat amount on every category in a granular markup', () {
        final charge = _charge(
          _estimate,
          _granular(
            material: _dollars(10),
            labor: _dollars(20),
            equipment: _dollars(30),
          ),
        );

        expect(_categoryMarkups(charge), [1104, 2002, 2999]);
      });

      test(
        'gives two leftover cents to the first two of three equal lines',
        () {
          final lines = [
            for (final id in ['a', 'b', 'c'])
              lineOf(id, MarkupCategory.material, 1000),
          ];

          final charge = _charge(lines, _granular(material: _dollars(0.02)));

          expect(
            [
              for (final id in ['a', 'b', 'c']) _amountOf(charge, id),
            ],
            [1001, 1001, 1000],
          );
        },
      );

      test('a tie between many equal lines goes to the earliest ones', () {
        final ids = [for (var i = 0; i < 100; i++) 'line$i'];
        final lines = [
          for (final id in ids) lineOf(id, MarkupCategory.material, 1000),
        ];

        final charge = _charge(lines, _granular(material: _dollars(0.07)));

        expect(
          [for (final id in ids) _amountOf(charge, id) - 1000],
          [...List.filled(7, 1), ...List.filled(93, 0)],
        );
      });

      test('an overall amount over zero cost lines still adds up', () {
        final lines = [
          MarkupLine(
            id: 'material',
            category: MarkupCategory.material,
            quantity: 0,
            unitPriceCents: 1000,
            costCents: 0,
          ),
          MarkupLine(
            id: 'labor',
            category: MarkupCategory.labor,
            quantity: 0,
            unitPriceCents: 1000,
            costCents: 0,
          ),
        ];

        final charge = _charge(lines, _overall(_dollars(0.03)));

        expect(_amountOf(charge, 'material'), 2);
        expect(_amountOf(charge, 'labor'), 1);
      });

      test('an overall amount over one zero cost line is fully applied', () {
        final charge = _charge([
          lineOf('only', MarkupCategory.material, 0),
        ], _overall(_dollars(0.03)));

        expect(charge.markupCents, 3);
      });
    });
  });
}
