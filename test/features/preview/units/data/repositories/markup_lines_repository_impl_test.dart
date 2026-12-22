import 'package:construculator/features/preview/data/repositories/markup_lines_repository_impl.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/mappers/markup_line_mapper.dart';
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
  late MarkupLinesRepositoryImpl repository;

  setUp(() {
    costLines = FakeEstimateCostLinesRepository();
    repository = MarkupLinesRepositoryImpl(
      costLines,
      const MarkupLineMapper(EstimateCostLineValidator()),
      const EstimateCostLineValidator(),
    );
  });

  group('MarkupLinesRepositoryImpl', () {
    test(
      'reads the lines of an estimate with their waste in the quantity',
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
        ]);

        final result = await repository.getMarkupLines('estimate-1');

        expect(result.getRightOrNull(), const [
          MarkupLine(
            id: 'drywall',
            category: MarkupCategory.material,
            quantity: 14.575,
            unitPriceCents: 1450,
          ),
        ]);
      },
    );

    test('reads no lines for an estimate with no cost lines', () async {
      final result = await repository.getMarkupLines('estimate-1');

      expect(result.getRightOrNull(), isEmpty);
    });

    test('returns the failure of the cost lines read', () async {
      final failure = ServerFailure();
      costLines.failure = failure;

      final result = await repository.getMarkupLines('estimate-1');

      expect(result.getLeftOrNull(), failure);
    });

    test('fails when a cost line is outside its limits', () async {
      costLines.setLines('estimate-1', const [
        EstimateCostLine(
          id: 'bad',
          category: CostLineCategory.labor,
          name: 'Bad',
          quantity: -1,
          unit: CostLineUnit.hours,
          unitPriceCents: 100,
        ),
      ]);

      final result = await repository.getMarkupLines('estimate-1');

      expect(
        result.getLeftOrNull(),
        const EstimationFailure(errorType: EstimationErrorType.unexpectedError),
      );
    });
  });
}
