import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:flutter_test/flutter_test.dart';

MarkupLine _line({
  String id = 'flooring',
  MarkupCategory category = MarkupCategory.material,
  double quantity = 410.67,
  int unitPriceCents = 250,
  int costCents = 102668,
}) => MarkupLine(
  id: id,
  category: category,
  quantity: quantity,
  unitPriceCents: unitPriceCents,
  costCents: costCents,
);

void main() {
  group('MarkupLine', () {
    test('two lines with the same values are equal', () {
      expect(_line(), _line());
    });

    test('lines that differ in any value are not equal', () {
      expect(_line(), isNot(_line(id: 'paint')));
      expect(_line(), isNot(_line(category: MarkupCategory.labor)));
      expect(_line(), isNot(_line(quantity: 410.68)));
      expect(_line(), isNot(_line(unitPriceCents: 251)));
      expect(_line(), isNot(_line(costCents: 102669)));
    });
  });
}
