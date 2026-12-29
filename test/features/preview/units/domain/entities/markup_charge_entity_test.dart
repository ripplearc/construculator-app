import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_charge_entity.dart';
import 'package:flutter_test/flutter_test.dart';

const _flooring = MarkupLineAmount(
  lineId: 'flooring',
  costCents: 102668,
  amountCents: 118273,
  unitPriceCents: 288,
);
const _paint = MarkupLineAmount(
  lineId: 'paint',
  costCents: 17160,
  amountCents: 19734,
  unitPriceCents: 5980,
);

void main() {
  group('MarkupCategoryCharge', () {
    test('sums the line costs and the line amounts', () {
      const category = MarkupCategoryCharge(
        category: MarkupCategory.material,
        lines: [_flooring, _paint],
      );

      expect(category.costCents, 119828);
      expect(category.chargeCents, 138007);
    });

    test('markup is the charge minus the cost', () {
      const category = MarkupCategoryCharge(
        category: MarkupCategory.material,
        lines: [_flooring, _paint],
      );

      expect(category.markupCents, 18179);
    });

    test('a category without lines has no cost, charge or markup', () {
      const category = MarkupCategoryCharge(
        category: MarkupCategory.equipment,
        lines: [],
      );

      expect(category.costCents, 0);
      expect(category.chargeCents, 0);
      expect(category.markupCents, 0);
    });
  });

  group('MarkupLineAmount', () {
    test('two amounts with the same values are equal', () {
      expect(_flooringAmount(), _flooringAmount());
    });

    test('amounts that differ in any value are not equal', () {
      expect(_flooringAmount(), isNot(_flooringAmount(lineId: 'paint')));
      expect(_flooringAmount(), isNot(_flooringAmount(costCents: 1)));
      expect(_flooringAmount(), isNot(_flooringAmount(amountCents: 1)));
      expect(_flooringAmount(), isNot(_flooringAmount(unitPriceCents: 1)));
      expect(_flooringAmount(), isNot(_flooringAmount(unitPriceCents: null)));
    });
  });

  group('MarkupCharge', () {
    test('sums the cost and the charge of every category', () {
      expect(_charge().costCents, 203028);
      expect(_charge().chargeCents, 233687);
    });

    test('markup is the total charge minus the total cost', () {
      expect(_charge().markupCents, 30659);
    });

    test('two charges with the same amounts are equal', () {
      expect(_charge(), _charge());
    });

    test('charges that differ in a line amount are not equal', () {
      expect(_charge(), isNot(_charge(laborAmountCents: 95681)));
    });

    test('charges that differ in a category are not equal', () {
      expect(
        _charge(),
        isNot(_charge(laborCategory: MarkupCategory.equipment)),
      );
    });
  });
}

MarkupLineAmount _flooringAmount({
  String lineId = 'flooring',
  int costCents = 102668,
  int amountCents = 118273,
  int? unitPriceCents = 288,
}) => MarkupLineAmount(
  lineId: lineId,
  costCents: costCents,
  amountCents: amountCents,
  unitPriceCents: unitPriceCents,
);

MarkupCharge _charge({
  int laborAmountCents = 95680,
  MarkupCategory laborCategory = MarkupCategory.labor,
}) => MarkupCharge(
  categories: [
    const MarkupCategoryCharge(
      category: MarkupCategory.material,
      lines: [_flooring, _paint],
    ),
    MarkupCategoryCharge(
      category: laborCategory,
      lines: [
        MarkupLineAmount(
          lineId: 'labor',
          costCents: 83200,
          amountCents: laborAmountCents,
          unitPriceCents: 5980,
        ),
      ],
    ),
    const MarkupCategoryCharge(category: MarkupCategory.equipment, lines: []),
  ],
);
