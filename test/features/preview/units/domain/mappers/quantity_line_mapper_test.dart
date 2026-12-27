import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:construculator/features/preview/domain/mappers/quantity_line_mapper.dart';
import 'package:construculator/features/preview/domain/validators/estimate_cost_line_validator.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_category.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_unit.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:flutter_test/flutter_test.dart';

EstimateCostLine _line({
  String id = 'line',
  CostLineCategory category = CostLineCategory.material,
  double quantity = 1,
  CostLineUnit? unit = CostLineUnit.pieces,
  double wastePercent = 0,
}) => EstimateCostLine(
  id: id,
  category: category,
  name: 'Name of $id',
  quantity: quantity,
  unit: unit,
  wastePercent: wastePercent,
  unitPriceCents: 100,
  costCents: 100,
);

void main() {
  const mapper = QuantityLineMapper(EstimateCostLineValidator());

  List<QuantityLine> map(List<EstimateCostLine> lines) => mapper
      .mapAll(lines)
      .fold(
        (failure) => fail('Expected lines, got $failure'),
        (mapped) => mapped,
      );

  group('QuantityLineMapper', () {
    test(
      'keeps the name, exact quantity, unit and waste of a material line',
      () {
        final lines = map([
          _line(
            id: 'drywall',
            quantity: 13.25,
            unit: CostLineUnit.sheets,
            wastePercent: 10,
          ),
        ]);

        expect(lines, const [
          QuantityLine(
            id: 'drywall',
            category: MarkupCategory.material,
            name: 'Name of drywall',
            quantity: 13.25,
            unit: QuantityUnit.sheets,
            wastePercent: 10,
          ),
        ]);
      },
    );

    test('prints labor in hours and equipment in the days it was entered', () {
      final lines = map([
        _line(
          id: 'hang',
          category: CostLineCategory.labor,
          quantity: 16,
          unit: CostLineUnit.hours,
        ),
        _line(
          id: 'excavator',
          category: CostLineCategory.equipment,
          quantity: 4,
          unit: CostLineUnit.days,
        ),
      ]);

      expect(lines.map((l) => (l.category, l.quantity, l.unit)), [
        (MarkupCategory.labor, 16.0, QuantityUnit.hours),
        (MarkupCategory.equipment, 4.0, QuantityUnit.days),
      ]);
    });

    test('maps every library unit to the Preview unit of the same name', () {
      for (final unit in CostLineUnit.values) {
        final lines = map([_line(unit: unit)]);

        expect(lines.single.unit.name, unit.name);
      }
    });

    test('leaves out a line with no unit, such as a delivery fee', () {
      final lines = map([
        _line(id: 'excavator', unit: CostLineUnit.days),
        _line(id: 'excavator-delivery', unit: null),
      ]);

      expect(lines.map((l) => l.id), ['excavator']);
    });

    test('keeps the order of the lines', () {
      final lines = map([_line(id: 'b'), _line(id: 'a'), _line(id: 'c')]);

      expect(lines.map((l) => l.id), ['b', 'a', 'c']);
    });

    test('accepts the largest quantity, 10,000,000', () {
      expect(map([_line(quantity: QuantityLine.maxQuantity)]), hasLength(1));
    });

    test('leaves out a quantity just above 10,000,000', () {
      final lines = map([
        _line(id: 'big', quantity: 10000000.01),
        _line(id: 'ok'),
      ]);

      expect(lines.map((l) => l.id), ['ok']);
    });

    group('idsAboveQuantityLimit', () {
      test('names a line above 10,000,000 that has a unit', () {
        final ids = mapper.idsAboveQuantityLimit([
          _line(id: 'big', quantity: 10000000.01),
          _line(id: 'ok', quantity: QuantityLine.maxQuantity),
        ]);

        expect(ids, ['big']);
      });

      test('does not name a line that has no unit to print', () {
        final ids = mapper.idsAboveQuantityLimit([
          _line(id: 'job', quantity: 20000000, unit: null),
        ]);

        expect(ids, isEmpty);
      });

      test('does not name a line that fails for another reason', () {
        final ids = mapper.idsAboveQuantityLimit([
          _line(id: 'bad', quantity: 20000000, wastePercent: 2000),
        ]);

        expect(ids, isEmpty);
      });
    });

    test('fails for a waste above 1000', () {
      final result = mapper.mapAll([_line(wastePercent: 1000.5)]);

      expect(
        result.getLeftOrNull(),
        const EstimationFailure(errorType: EstimationErrorType.unexpectedError),
      );
    });

    test('fails for a quantity that is not a number', () {
      final result = mapper.mapAll([_line(quantity: double.nan)]);

      expect(
        result.getLeftOrNull(),
        const EstimationFailure(errorType: EstimationErrorType.unexpectedError),
      );
    });

    test('does not fail for an unprinted line outside the limits', () {
      final result = mapper.mapAll([_line(unit: null, quantity: -5)]);

      expect(result.getRightOrNull(), isEmpty);
    });

    test('gives no lines for no cost lines', () {
      expect(map(const []), isEmpty);
    });
  });
}
