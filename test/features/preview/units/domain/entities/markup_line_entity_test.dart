import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:flutter_test/flutter_test.dart';

MarkupLine _line({
  String id = 'flooring',
  MarkupCategory category = MarkupCategory.material,
  double quantity = 410.67,
  int unitPriceCents = 250,
  String name = 'Flooring',
  double? printedQuantity,
  String quantityUnit = 'ft²',
  String rateUnit = 'ft²',
  String? deliveryOfLineId,
}) => MarkupLine(
  id: id,
  category: category,
  quantity: quantity,
  unitPriceCents: unitPriceCents,
  name: name,
  printedQuantity: printedQuantity,
  quantityUnit: quantityUnit,
  rateUnit: rateUnit,
  deliveryOfLineId: deliveryOfLineId,
);

void main() {
  group('MarkupLine', () {
    test('two lines with the same values are equal', () {
      expect(_line(), _line());
    });

    test('a line made with only the maths fields has no display values', () {
      const line = MarkupLine(
        id: 'flooring',
        category: MarkupCategory.material,
        quantity: 410.67,
        unitPriceCents: 250,
      );

      expect(line.name, isEmpty);
      expect(line.quantityUnit, isEmpty);
      expect(line.rateUnit, isEmpty);
      expect(line.printedQuantity, isNull);
      expect(line.deliveryOfLineId, isNull);
    });

    test('lines that differ in any value are not equal', () {
      expect(_line(), isNot(_line(id: 'paint')));
      expect(_line(), isNot(_line(category: MarkupCategory.labor)));
      expect(_line(), isNot(_line(quantity: 410.68)));
      expect(_line(), isNot(_line(unitPriceCents: 251)));
      expect(_line(), isNot(_line(name: 'Paint')));
      expect(_line(), isNot(_line(printedQuantity: 400)));
      expect(_line(), isNot(_line(quantityUnit: 'gal')));
      expect(_line(), isNot(_line(rateUnit: 'gal')));
      expect(_line(), isNot(_line(deliveryOfLineId: 'excavator')));
    });
  });
}
