import 'package:construculator/features/preview/data/repositories/preview_lines_repository_impl.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_lines_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:construculator/features/preview/domain/mappers/markup_line_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/quantity_line_mapper.dart';
import 'package:construculator/features/preview/domain/validators/estimate_cost_line_validator.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_category.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_unit.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:construculator/libraries/estimation/testing/fake_estimate_cost_lines_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeEstimateCostLinesRepository costLines;
  late PreviewLinesRepositoryImpl repository;

  setUp(() {
    costLines = FakeEstimateCostLinesRepository();
    repository = PreviewLinesRepositoryImpl(
      costLines,
      const MarkupLineMapper(EstimateCostLineValidator()),
      const QuantityLineMapper(EstimateCostLineValidator()),
      const EstimateCostLineValidator(),
    );
  });

  PreviewLines linesOf(Either<Failure, PreviewLines> result) => result.fold(
    (failure) => fail('expected the lines, got $failure'),
    (lines) => lines,
  );

  group('PreviewLinesRepositoryImpl', () {
    test('gives the priced lines with their waste and the printed lines with '
        'their exact quantity, from one read of the cost lines', () async {
      costLines.setLines('estimate-1', const [
        EstimateCostLine(
          id: 'drywall',
          category: CostLineCategory.material,
          name: 'Drywall sheets',
          quantity: 13.25,
          unit: CostLineUnit.sheets,
          wastePercent: 10,
          unitPriceCents: 1450,
          costCents: 21134,
        ),
        EstimateCostLine(
          id: 'excavator-delivery',
          category: CostLineCategory.equipment,
          name: 'Mini excavator',
          quantity: 1,
          unit: null,
          unitPriceCents: 8500,
          costCents: 8500,
        ),
      ]);

      final result = await repository.getPreviewLines('estimate-1');

      expect(costLines.readCount, 1);
      expect(linesOf(result).markupLines, const [
        MarkupLine(
          id: 'drywall',
          category: MarkupCategory.material,
          quantity: 14.575,
          unitPriceCents: 1450,
          costCents: 21134,
        ),
        MarkupLine(
          id: 'excavator-delivery',
          category: MarkupCategory.equipment,
          quantity: 1,
          unitPriceCents: 8500,
          costCents: 8500,
        ),
      ]);
      expect(linesOf(result).quantityLines, const [
        QuantityLine(
          id: 'drywall',
          category: MarkupCategory.material,
          name: 'Drywall sheets',
          quantity: 13.25,
          unit: QuantityUnit.sheets,
          wastePercent: 10,
        ),
      ]);
    });

    test('reads no lines for an estimate with no cost lines', () async {
      final result = await repository.getPreviewLines('estimate-1');

      expect(linesOf(result).markupLines, isEmpty);
      expect(linesOf(result).quantityLines, isEmpty);
    });

    test('reads the cost lines again on the next call', () async {
      await repository.getPreviewLines('estimate-1');
      costLines.setLines('estimate-1', const [
        EstimateCostLine(
          id: 'new',
          category: CostLineCategory.labor,
          name: 'New',
          quantity: 1,
          unit: CostLineUnit.hours,
          unitPriceCents: 100,
          costCents: 100,
        ),
      ]);

      final result = await repository.getPreviewLines('estimate-1');

      expect(linesOf(result).markupLines.single.id, 'new');
    });

    test('returns the failure of the cost lines read', () async {
      final failure = ServerFailure();
      costLines.failure = failure;

      final result = await repository.getPreviewLines('estimate-1');

      expect(result.getLeftOrNull(), failure);
    });

    test(
      'prices a cost line above the largest quantity, and does not print it',
      () async {
        costLines.setLines('estimate-1', const [
          EstimateCostLine(
            id: 'big',
            category: CostLineCategory.material,
            name: 'Big',
            quantity: 10000001,
            unit: CostLineUnit.pieces,
            unitPriceCents: 100,
            costCents: 1000000100,
          ),
        ]);

        final result = await repository.getPreviewLines('estimate-1');

        expect(linesOf(result).markupLines.single.id, 'big');
        expect(linesOf(result).quantityLines, isEmpty);
      },
    );

    test('fails when a cost line has a negative quantity', () async {
      costLines.setLines('estimate-1', const [
        EstimateCostLine(
          id: 'bad',
          category: CostLineCategory.material,
          name: 'Bad',
          quantity: -1,
          unit: CostLineUnit.pieces,
          unitPriceCents: 100,
          costCents: 100,
        ),
      ]);

      final result = await repository.getPreviewLines('estimate-1');

      expect(
        result.getLeftOrNull(),
        const EstimationFailure(errorType: EstimationErrorType.unexpectedError),
      );
    });
  });
}
