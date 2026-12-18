import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/preview_quantity_list_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:construculator/features/preview/domain/mappers/quantity_list_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const mapper = QuantityListMapper();

  QuantityLine material({
    required double quantity,
    double waste = 0,
    QuantityUnit unit = QuantityUnit.sheets,
    String name = 'Drywall sheets',
  }) => QuantityLine(
    id: name,
    category: MarkupCategory.material,
    name: name,
    quantity: quantity,
    unit: unit,
    wastePercent: waste,
  );

  int? orderOf(QuantityLine line) =>
      mapper.map([line]).sections.single.rows.single.orderQuantity;

  group('order line', () {
    test('drywall 13.25 sheets with 10% waste orders 15', () {
      expect(orderOf(material(quantity: 13.25, waste: 10)), 15);
    });

    test('paint 3 gal with 10% waste orders 4', () {
      expect(
        orderOf(material(quantity: 3, waste: 10, unit: QuantityUnit.gallons)),
        4,
      );
    });

    test('exactly 13 sheets with no waste has no order line', () {
      expect(orderOf(material(quantity: 13)), isNull);
    });

    test('seam tape, 3 rolls with no waste, has no order line', () {
      expect(
        orderOf(
          material(quantity: 3, unit: QuantityUnit.rolls, name: 'Seam tape'),
        ),
        isNull,
      );
    });

    test('13.25 sheets with no waste orders 14', () {
      expect(orderOf(material(quantity: 13.25)), 14);
    });

    test('10 sheets with 10% waste orders 11, not 12', () {
      expect(orderOf(material(quantity: 10, waste: 10)), 11);
    });

    test('the smallest waste kept, 0.01%, still tips 10 sheets to 11', () {
      expect(orderOf(material(quantity: 10, waste: 0.01)), 11);
    });

    test('waste is rounded, not cut, to 0.01%: 0.29% of 10,000 is 29', () {
      expect(orderOf(material(quantity: 10000, waste: 0.29)), 10029);
    });

    test('a waste below 0.01% is not kept, so 10 sheets stay 10', () {
      expect(orderOf(material(quantity: 10, waste: 0.004)), isNull);
    });

    test('a unit sold by part never gets an order line', () {
      expect(
        orderOf(
          material(quantity: 410.67, waste: 10, unit: QuantityUnit.squareFeet),
        ),
        isNull,
      );
    });

    test('an order that matches the printed quantity has no order line', () {
      expect(orderOf(material(quantity: 12.996)), isNull);
    });

    test('a quantity of 0 has no order line', () {
      expect(orderOf(material(quantity: 0, waste: 10)), isNull);
    });
  });

  group('sections', () {
    QuantityLine line(MarkupCategory category, String name) => QuantityLine(
      id: name,
      category: category,
      name: name,
      quantity: 1,
      unit: QuantityUnit.hours,
    );

    test('keep the order Materials, Labor, Equipment', () {
      final list = mapper.map([
        line(MarkupCategory.equipment, 'Lift'),
        line(MarkupCategory.labor, 'Crew'),
        line(MarkupCategory.material, 'Paint'),
      ]);

      expect(list.sections.map((section) => section.category), [
        MarkupCategory.material,
        MarkupCategory.labor,
        MarkupCategory.equipment,
      ]);
    });

    test('hide a category with no line', () {
      final list = mapper.map([line(MarkupCategory.labor, 'Crew')]);

      expect(list.sections.map((section) => section.category), [
        MarkupCategory.labor,
      ]);
    });

    test('keep the entry order inside a category', () {
      final list = mapper.map([
        line(MarkupCategory.material, 'B'),
        line(MarkupCategory.labor, 'Crew'),
        line(MarkupCategory.material, 'A'),
      ]);

      expect(list.sections.first.rows.map((row) => row.name), ['B', 'A']);
    });

    test('an estimate with no line has no section', () {
      expect(mapper.map(const []), const PreviewQuantityList(sections: []));
    });

    test('carry the exact quantity and unit of the line', () {
      final row = mapper
          .map([material(quantity: 410.67, unit: QuantityUnit.squareFeet)])
          .sections
          .single
          .rows
          .single;

      expect(row.quantity, 410.67);
      expect(row.unit, QuantityUnit.squareFeet);
    });
  });
}
