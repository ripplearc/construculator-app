import 'package:construculator/features/preview/data/repositories/quantity_lines_repository_impl.dart';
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
import 'package:construculator/libraries/estimation/testing/fake_estimate_cost_lines_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeEstimateCostLinesRepository costLines;
  late QuantityLinesRepositoryImpl repository;

  setUp(() {
    costLines = FakeEstimateCostLinesRepository();
    repository = QuantityLinesRepositoryImpl(
      costLines,
      const QuantityLineMapper(EstimateCostLineValidator()),
    );
  });

  group('QuantityLinesRepositoryImpl', () {
    test(
      'reads the printed lines of an estimate with the exact quantity',
      () async {
        costLines.setLines('estimate-1', const [
          EstimateCostLine(
            id: 'drywall',
            category: CostLineCategory.material,
            name: 'Drywall sheets',
            quantity: 13.25,
            unit: CostLineUnit.sheets,
            wastePercent: 10,
            unitPriceCents: 1450,
          ),
          EstimateCostLine(
            id: 'excavator-delivery',
            category: CostLineCategory.equipment,
            name: 'Mini excavator',
            quantity: 1,
            unit: null,
            unitPriceCents: 8500,
          ),
        ]);

        final result = await repository.getQuantityLines('estimate-1');

        expect(result.getRightOrNull(), const [
          QuantityLine(
            id: 'drywall',
            category: MarkupCategory.material,
            name: 'Drywall sheets',
            quantity: 13.25,
            unit: QuantityUnit.sheets,
            wastePercent: 10,
          ),
        ]);
      },
    );

    test('reads no lines for an estimate with no cost lines', () async {
      final result = await repository.getQuantityLines('estimate-1');

      expect(result.getRightOrNull(), isEmpty);
    });

    test('returns the failure of the cost lines read', () async {
      final failure = ServerFailure();
      costLines.failure = failure;

      final result = await repository.getQuantityLines('estimate-1');

      expect(result.getLeftOrNull(), failure);
    });

    test('leaves out a cost line above the largest quantity', () async {
      costLines.setLines('estimate-1', const [
        EstimateCostLine(
          id: 'big',
          category: CostLineCategory.material,
          name: 'Big',
          quantity: 10000001,
          unit: CostLineUnit.pieces,
          unitPriceCents: 100,
        ),
      ]);

      final result = await repository.getQuantityLines('estimate-1');

      expect(result.getRightOrNull(), isEmpty);
    });

    test('fails when a cost line has a negative quantity', () async {
      costLines.setLines('estimate-1', const [
        EstimateCostLine(
          id: 'bad',
          category: CostLineCategory.material,
          name: 'Bad',
          quantity: -1,
          unit: CostLineUnit.pieces,
          unitPriceCents: 100,
        ),
      ]);

      final result = await repository.getQuantityLines('estimate-1');

      expect(
        result.getLeftOrNull(),
        const EstimationFailure(errorType: EstimationErrorType.unexpectedError),
      );
    });
  });
}
