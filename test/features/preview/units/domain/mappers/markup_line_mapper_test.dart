import 'package:construculator/features/preview/domain/calculators/markup_charge_calculator.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/mappers/markup_line_mapper.dart';
import 'package:construculator/features/preview/domain/validators/estimate_cost_line_validator.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_category.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_unit.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:flutter_test/flutter_test.dart';

const _storyboardLines = [
  EstimateCostLine(
    id: 'flooring',
    category: CostLineCategory.material,
    name: 'Flooring',
    quantity: 410.67,
    unit: CostLineUnit.squareFeet,
    unitPriceCents: 250,
    costCents: 102668,
  ),
  EstimateCostLine(
    id: 'paint',
    category: CostLineCategory.material,
    name: 'Interior paint',
    quantity: 3.3,
    unit: CostLineUnit.gallons,
    unitPriceCents: 5200,
    costCents: 17160,
  ),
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
    id: 'tape',
    category: CostLineCategory.material,
    name: 'Seam tape',
    quantity: 3,
    unit: CostLineUnit.rolls,
    unitPriceCents: 900,
    costCents: 2700,
  ),
  EstimateCostLine(
    id: 'hang',
    category: CostLineCategory.labor,
    name: 'Hang & finish',
    quantity: 16,
    unit: CostLineUnit.hours,
    unitPriceCents: 5200,
    costCents: 83200,
  ),
  EstimateCostLine(
    id: 'closet',
    category: CostLineCategory.labor,
    name: 'Closet shelving',
    quantity: 10,
    unit: CostLineUnit.hours,
    unitPriceCents: 7250,
    costCents: 72500,
  ),
  EstimateCostLine(
    id: 'excavator',
    category: CostLineCategory.equipment,
    name: 'Mini excavator',
    quantity: 4,
    unit: CostLineUnit.days,
    unitPriceCents: 14500,
    costCents: 58000,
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
];

void main() {
  const mapper = MarkupLineMapper(EstimateCostLineValidator());

  List<MarkupLine> map(List<EstimateCostLine> lines) => mapper
      .mapAll(lines)
      .fold(
        (failure) => fail('Expected lines, got $failure'),
        (mapped) => mapped,
      );

  group('MarkupLineMapper', () {
    test('keeps the id, price and category of a line', () {
      final lines = map(const [
        EstimateCostLine(
          id: 'hang',
          category: CostLineCategory.labor,
          name: 'Hang & finish',
          quantity: 16,
          unit: CostLineUnit.hours,
          unitPriceCents: 5200,
          costCents: 83200,
        ),
      ]);

      expect(lines, const [
        MarkupLine(
          id: 'hang',
          category: MarkupCategory.labor,
          quantity: 16,
          unitPriceCents: 5200,
          costCents: 83200,
        ),
      ]);
    });

    test('maps every library category to the Preview category of the same '
        'name', () {
      for (final category in CostLineCategory.values) {
        final lines = map([
          EstimateCostLine(
            id: 'c',
            category: category,
            name: 'Line',
            quantity: 1,
            unit: null,
            unitPriceCents: 100,
            costCents: 100,
          ),
        ]);

        expect(lines.single.category.name, category.name);
      }
    });

    test('adds the waste to the quantity (13.25 sheets and 10 percent are '
        '14.575)', () {
      final drywall = map(
        _storyboardLines,
      ).firstWhere((l) => l.id == 'drywall');

      expect(drywall.quantity, 14.575);
    });

    test('keeps the quantity when there is no waste', () {
      final flooring = map(
        _storyboardLines,
      ).firstWhere((l) => l.id == 'flooring');

      expect(flooring.quantity, 410.67);
    });

    test('rounds the quantity with waste to six decimals', () {
      final lines = map(const [
        EstimateCostLine(
          id: 'long',
          category: CostLineCategory.material,
          name: 'Long',
          quantity: 1,
          unit: CostLineUnit.pieces,
          wastePercent: 33.3333335,
          unitPriceCents: 100,
          costCents: 133,
        ),
      ]);

      expect(lines.single.quantity, 1.333333);
    });

    test('rounds the sixth decimal up when the next digit is 5 or more', () {
      final lines = map(const [
        EstimateCostLine(
          id: 'up',
          category: CostLineCategory.material,
          name: 'Up',
          quantity: 1,
          unit: CostLineUnit.pieces,
          wastePercent: 33.33336,
          unitPriceCents: 100,
          costCents: 133,
        ),
      ]);

      expect(lines.single.quantity, 1.333334);
    });

    test('keeps the order of the lines and a delivery fee as its own line', () {
      final lines = map(_storyboardLines);

      expect(lines.map((l) => l.id), [
        'flooring',
        'paint',
        'drywall',
        'tape',
        'hang',
        'closet',
        'excavator',
        'excavator-delivery',
      ]);
      expect(lines.last.quantity, 1);
    });

    test('fails when a line is outside its limits', () {
      final result = mapper.mapAll(const [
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

      expect(
        result.getLeftOrNull(),
        const EstimationFailure(errorType: EstimationErrorType.unexpectedError),
      );
    });

    test(
      'fails the whole read when one of many lines is outside its limits',
      () {
        final result = mapper.mapAll([
          ..._storyboardLines,
          const EstimateCostLine(
            id: 'bad',
            category: CostLineCategory.labor,
            name: 'Bad',
            quantity: 1,
            unit: CostLineUnit.hours,
            wastePercent: 2000,
            unitPriceCents: 100,
            costCents: 2100,
          ),
        ]);

        expect(result.isLeft(), isTrue);
      },
    );

    test('gives no lines for no cost lines', () {
      expect(map(const []), isEmpty);
    });

    group('with the storyboard lines (CUJ 7, screen 1b)', () {
      final charge = const MarkupChargeCalculator().calculate(
        lines: map(_storyboardLines),
        configuration: const MarkupConfiguration(
          overallType: MarkupType.overall,
          overallValue: MarkupValue(
            type: MarkupValueType.percentage,
            value: 15,
          ),
        ),
      );

      test(r'costs $3,658.62', () {
        expect(charge.costCents, 365862);
      });

      test(r'adds $550.96 of markup at 15 percent', () {
        expect(charge.markupCents, 55096);
      });

      test(r'totals $4,209.58', () {
        expect(charge.chargeCents, 420958);
      });
    });
  });
}
