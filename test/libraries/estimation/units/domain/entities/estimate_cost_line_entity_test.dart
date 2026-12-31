import 'package:construculator/libraries/estimation/domain/entities/cost_line_category.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_unit.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';
import 'package:flutter_test/flutter_test.dart';

EstimateCostLine _line({
  String id = 'a',
  CostLineCategory category = CostLineCategory.material,
  String name = 'Name',
  double quantity = 1,
  CostLineUnit? unit = CostLineUnit.pieces,
  double wastePercent = 0,
  int unitPriceCents = 100,
  int costCents = 100,
}) => EstimateCostLine(
  id: id,
  category: category,
  name: name,
  quantity: quantity,
  unit: unit,
  wastePercent: wastePercent,
  unitPriceCents: unitPriceCents,
  costCents: costCents,
);

void main() {
  group('EstimateCostLine', () {
    test('equals a line with the same values', () {
      expect(_line(), _line());
    });

    test('has 0 waste unless told otherwise', () {
      expect(
        const EstimateCostLine(
          id: 'a',
          category: CostLineCategory.labor,
          name: 'Name',
          quantity: 1,
          unit: null,
          unitPriceCents: 1,
          costCents: 1,
        ).wastePercent,
        0,
      );
    });

    final changes = <String, EstimateCostLine>{
      'id': _line(id: 'b'),
      'category': _line(category: CostLineCategory.labor),
      'name': _line(name: 'Other'),
      'quantity': _line(quantity: 2),
      'unit': _line(unit: null),
      'waste': _line(wastePercent: 5),
      'price': _line(unitPriceCents: 101),
      'cost': _line(costCents: 101),
    };
    changes.forEach((field, changed) {
      test('differs from a line with another $field', () {
        expect(changed, isNot(_line()));
      });
    });
  });
}
