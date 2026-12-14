import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
import 'package:flutter_test/flutter_test.dart';

PreviewPriceLine _line({
  String id = 'excavator',
  String name = 'Mini excavator',
  double quantity = 4,
  String quantityUnit = 'days',
  int amountCents = 66500,
  int? unitPriceCents = 14500,
  String rateUnit = 'day',
  int? deliveryFeeCents = 8500,
}) => PreviewPriceLine(
  id: id,
  name: name,
  quantity: quantity,
  quantityUnit: quantityUnit,
  amountCents: amountCents,
  unitPriceCents: unitPriceCents,
  rateUnit: rateUnit,
  deliveryFeeCents: deliveryFeeCents,
);

void main() {
  group('PreviewPriceLine', () {
    test('two lines with the same values are equal', () {
      expect(_line(), _line());
    });

    test('lines that differ in any value are not equal', () {
      expect(_line(), isNot(_line(id: 'other')));
      expect(_line(), isNot(_line(name: 'Loader')));
      expect(_line(), isNot(_line(quantity: 5)));
      expect(_line(), isNot(_line(quantityUnit: 'weeks')));
      expect(_line(), isNot(_line(amountCents: 1)));
      expect(_line(), isNot(_line(unitPriceCents: 1)));
      expect(_line(), isNot(_line(unitPriceCents: null)));
      expect(_line(), isNot(_line(rateUnit: 'week')));
      expect(_line(), isNot(_line(deliveryFeeCents: 1)));
      expect(_line(), isNot(_line(deliveryFeeCents: null)));
    });
  });

  group('PreviewPriceRow', () {
    test('has no lines unless it is given some', () {
      const row = PreviewPriceRow(
        category: MarkupCategory.labor,
        amountCents: 100,
      );

      expect(row.lines, isEmpty);
    });

    test('rows that differ in their lines are not equal', () {
      final withLine = PreviewPriceRow(
        category: MarkupCategory.labor,
        amountCents: 100,
        lines: [_line()],
      );
      const withoutLine = PreviewPriceRow(
        category: MarkupCategory.labor,
        amountCents: 100,
      );

      expect(withLine, isNot(withoutLine));
    });
  });
}
