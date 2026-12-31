import 'package:construculator/features/preview/domain/validators/estimate_cost_line_validator.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_category.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_unit.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';
import 'package:flutter_test/flutter_test.dart';

EstimateCostLine _line({
  String id = 'line',
  double quantity = 1,
  double wastePercent = 0,
  int unitPriceCents = 100,
  int costCents = 100,
}) => EstimateCostLine(
  id: id,
  category: CostLineCategory.material,
  name: 'Line',
  quantity: quantity,
  unit: CostLineUnit.pieces,
  wastePercent: wastePercent,
  unitPriceCents: unitPriceCents,
  costCents: costCents,
);

void main() {
  const validator = EstimateCostLineValidator();

  group('EstimateCostLineValidator', () {
    test('accepts an ordinary line', () {
      expect(validator.isWithinLimits(_line()), isTrue);
    });

    group('idsOutsideLimits', () {
      test('names each line outside the limits, in order', () {
        final ids = validator.idsOutsideLimits([
          _line(id: 'a', quantity: -1),
          _line(id: 'ok'),
          _line(id: 'b', unitPriceCents: -1),
        ]);

        expect(ids, ['a', 'b']);
      });

      test('is empty when every line is within the limits', () {
        expect(validator.idsOutsideLimits([_line(id: 'ok')]), isEmpty);
      });
    });

    group('cost', () {
      test('accepts 0', () {
        expect(validator.isWithinLimits(_line(costCents: 0)), isTrue);
      });

      test('rejects a cost below 0', () {
        expect(validator.isWithinLimits(_line(costCents: -1)), isFalse);
      });
    });

    group('quantity', () {
      test('accepts 0', () {
        expect(validator.isWithinLimits(_line(quantity: 0)), isTrue);
      });

      test('rejects a negative quantity', () {
        expect(validator.isWithinLimits(_line(quantity: -0.01)), isFalse);
      });

      test('rejects infinity', () {
        expect(
          validator.isWithinLimits(_line(quantity: double.infinity)),
          isFalse,
        );
      });

      test('rejects a number that is not a number', () {
        expect(validator.isWithinLimits(_line(quantity: double.nan)), isFalse);
      });
    });

    group('waste', () {
      test('accepts 0', () {
        expect(validator.isWithinLimits(_line(wastePercent: 0)), isTrue);
      });

      test('accepts 1000, the largest waste', () {
        expect(validator.isWithinLimits(_line(wastePercent: 1000)), isTrue);
      });

      test('rejects a waste just above 1000', () {
        expect(validator.isWithinLimits(_line(wastePercent: 1000.01)), isFalse);
      });

      test('rejects a negative waste', () {
        expect(validator.isWithinLimits(_line(wastePercent: -1)), isFalse);
      });

      test('rejects infinity', () {
        expect(
          validator.isWithinLimits(_line(wastePercent: double.infinity)),
          isFalse,
        );
      });

      test('rejects a number that is not a number', () {
        expect(
          validator.isWithinLimits(_line(wastePercent: double.nan)),
          isFalse,
        );
      });
    });

    group('price', () {
      test('accepts 0', () {
        expect(validator.isWithinLimits(_line(unitPriceCents: 0)), isTrue);
      });

      test('rejects a negative price', () {
        expect(validator.isWithinLimits(_line(unitPriceCents: -1)), isFalse);
      });
    });
  });
}
