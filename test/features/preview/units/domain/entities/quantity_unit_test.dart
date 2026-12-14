import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('soldByCount', () {
    const soldByCount = {
      QuantityUnit.pieces,
      QuantityUnit.pairs,
      QuantityUnit.dozens,
      QuantityUnit.bags,
      QuantityUnit.boxes,
      QuantityUnit.rolls,
      QuantityUnit.sheets,
      QuantityUnit.bundles,
      QuantityUnit.pallets,
      QuantityUnit.tubes,
      QuantityUnit.gallons,
    };

    for (final unit in QuantityUnit.values) {
      final expected = soldByCount.contains(unit);
      test('${unit.name} is ${expected ? '' : 'not '}sold by count', () {
        expect(unit.soldByCount, expected);
      });
    }
  });
}
