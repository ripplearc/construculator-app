import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:construculator/features/preview/domain/mappers/quantity_list_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const line = QuantityLine(
    id: 'a',
    category: MarkupCategory.material,
    name: 'Paint',
    quantity: 3,
    unit: QuantityUnit.gallons,
  );

  test('a line has no waste until told otherwise', () {
    expect(line.wastePercent, 0);
  });

  test('lines with the same fields are equal', () {
    expect(
      line,
      const QuantityLine(
        id: 'a',
        category: MarkupCategory.material,
        name: 'Paint',
        quantity: 3,
        unit: QuantityUnit.gallons,
      ),
    );
  });

  test('a different waste makes a different line', () {
    expect(
      line,
      isNot(
        const QuantityLine(
          id: 'a',
          category: MarkupCategory.material,
          name: 'Paint',
          quantity: 3,
          unit: QuantityUnit.gallons,
          wastePercent: 10,
        ),
      ),
    );
  });

  group('the limits a repository must keep', () {
    QuantityLine build({double quantity = 1, double wastePercent = 0}) =>
        QuantityLine(
          id: 'a',
          category: MarkupCategory.material,
          name: 'Paint',
          quantity: quantity,
          unit: QuantityUnit.gallons,
          wastePercent: wastePercent,
        );

    test('a quantity at either limit is accepted', () {
      expect(build(quantity: 0).quantity, 0);
      expect(
        build(quantity: QuantityLine.maxQuantity).quantity,
        QuantityLine.maxQuantity,
      );
    });

    test('a negative, too large or non-finite quantity is refused', () {
      for (final quantity in [
        -0.5,
        QuantityLine.maxQuantity + 1,
        double.nan,
        double.infinity,
      ]) {
        expect(() => build(quantity: quantity), throwsAssertionError);
      }
    });

    test('a waste at either limit is accepted', () {
      expect(build(wastePercent: 0).wastePercent, 0);
      expect(
        build(wastePercent: QuantityLine.maxWastePercent).wastePercent,
        QuantityLine.maxWastePercent,
      );
    });

    test('a negative, too large or non-finite waste is refused', () {
      for (final waste in [
        -1.0,
        QuantityLine.maxWastePercent + 1,
        double.nan,
        double.infinity,
      ]) {
        expect(() => build(wastePercent: waste), throwsAssertionError);
      }
    });

    test('the largest allowed line still gets the right order line', () {
      final line = QuantityLine(
        id: 'a',
        category: MarkupCategory.material,
        name: 'Paint',
        quantity: QuantityLine.maxQuantity,
        unit: QuantityUnit.gallons,
        wastePercent: QuantityLine.maxWastePercent,
      );

      expect(
        const QuantityListMapper()
            .map([line])
            .sections
            .single
            .rows
            .single
            .orderQuantity,
        110000000,
      );
    });
  });
}
