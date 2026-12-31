import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/mappers/cost_item_cost_line_mapper.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_category.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_unit.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';
import 'package:flutter_test/flutter_test.dart';

final _moment = DateTime.utc(2026, 12, 22);

MaterialCostItem _material({
  required String id,
  required String name,
  required double price,
  required double quantity,
  required Unit unit,
  double? waste,
  double? total,
}) => MaterialCostItem(
  id: id,
  estimateId: 'estimate-1',
  itemName: name,
  calculation: const {},
  itemTotalCost: total ?? price * quantity,
  createdAt: _moment,
  updatedAt: _moment,
  currency: 'USD',
  unitPrice: Money(amount: price),
  quantity: Quantity(value: quantity, unit: unit),
  wastePercent: waste,
  rateStatus: RateStatus.ownRateConfirmed,
  quantityProvenance: QuantityProvenance.manual,
);

LaborCostItem _labor({
  required String id,
  required double total,
  required LaborCalculationMethodType method,
  double? hours,
  double? days,
  Map<String, double> calculation = const {},
}) => LaborCostItem(
  id: id,
  estimateId: 'estimate-1',
  itemName: 'Labor $id',
  calculation: calculation,
  itemTotalCost: total,
  createdAt: _moment,
  updatedAt: _moment,
  currency: 'USD',
  laborCalcMethod: method,
  laborValue: LaborValue(laborHours: hours, laborDays: days),
);

EquipmentCostItem _equipment({
  required String id,
  required EquipmentPricingMethod method,
  double? days,
  double? dailyRate,
  double? jobAmount,
  double? delivery,
}) => EquipmentCostItem(
  id: id,
  estimateId: 'estimate-1',
  itemName: 'Equipment $id',
  calculation: const {},
  itemTotalCost:
      (method == EquipmentPricingMethod.day
          ? (days ?? 0) * (dailyRate ?? 0)
          : jobAmount ?? 0) +
      (delivery ?? 0),
  createdAt: _moment,
  updatedAt: _moment,
  currency: 'USD',
  pricingMethod: method,
  duration: days,
  dailyRate: dailyRate == null ? null : Money(amount: dailyRate),
  jobAmount: jobAmount == null ? null : Money(amount: jobAmount),
  deliveryFee: delivery == null ? null : Money(amount: delivery),
  rateStatus: RateStatus.ownRateConfirmed,
);

void main() {
  const mapper = CostItemCostLineMapper();

  group('CostItemCostLineMapper', () {
    group('material items', () {
      test('keeps the exact quantity, unit, waste and price of the storyboard '
          'flooring', () {
        final lines = mapper.map(
          _material(
            id: 'flooring',
            name: 'Flooring',
            price: 2.5,
            quantity: 410.67,
            unit: Unit.squareFeet,
          ),
        );

        expect(lines, const [
          EstimateCostLine(
            id: 'flooring',
            category: CostLineCategory.material,
            name: 'Flooring',
            quantity: 410.67,
            unit: CostLineUnit.squareFeet,
            unitPriceCents: 250,
            costCents: 102668,
          ),
        ]);
      });

      test('keeps the waste apart from the quantity (drywall 13.25 sheets '
          'with 10 percent)', () {
        final line = mapper
            .map(
              _material(
                id: 'drywall',
                name: 'Drywall sheets',
                price: 14.5,
                quantity: 13.25,
                unit: Unit.sheets,
                waste: 10,
              ),
            )
            .single;

        expect(line.quantity, 13.25);
        expect(line.wastePercent, 10);
        expect(line.unitPriceCents, 1450);
      });

      test('gives 0 waste when none was set', () {
        final line = mapper
            .map(
              _material(
                id: 'tape',
                name: 'Seam tape',
                price: 9,
                quantity: 3,
                unit: Unit.rolls,
              ),
            )
            .single;

        expect(line.wastePercent, 0);
      });

      test('costs the total of the estimate, where the cost and the waste are '
          r'rounded apart (22.5 ft² at $8.75 with 10 percent is $216.57)', () {
        final line = mapper
            .map(
              _material(
                id: 'tile',
                name: 'Tile',
                price: 8.75,
                quantity: 22.5,
                unit: Unit.squareFeet,
                waste: 10,
                total: 216.57,
              ),
            )
            .single;

        expect(line.costCents, 21657);
      });

      test('rounds the price half up to the cent', () {
        final line = mapper
            .map(
              _material(
                id: 'half',
                name: 'Half cent',
                price: 1.005,
                quantity: 1,
                unit: Unit.pieces,
              ),
            )
            .single;

        expect(line.unitPriceCents, 101);
      });

      test(
        'maps every estimation unit to the library unit of the same name',
        () {
          for (final unit in Unit.values) {
            final line = mapper
                .map(
                  _material(
                    id: 'u',
                    name: 'Unit',
                    price: 1,
                    quantity: 1,
                    unit: unit,
                  ),
                )
                .single;

            expect(line.unit, CostLineUnit.values.byName(unit.name));
          }
        },
      );
    });

    group('labor items', () {
      test('counts hours at the item total divided by the hours (16 h, '
          r'$832.00)', () {
        final line = mapper
            .map(
              _labor(
                id: 'hang',
                total: 832,
                method: LaborCalculationMethodType.perHour,
                hours: 16,
              ),
            )
            .single;

        expect(line.category, CostLineCategory.labor);
        expect(line.quantity, 16);
        expect(line.unit, CostLineUnit.hours);
        expect(line.unitPriceCents, 5200);
      });

      test('rounds the price of 3 hours at \$100.00 to \$33.33, a cent under '
          'a third', () {
        final line = mapper
            .map(
              _labor(
                id: 'thirds',
                total: 100,
                method: LaborCalculationMethodType.perHour,
                hours: 3,
              ),
            )
            .single;

        expect(line.unitPriceCents, 3333);
        expect(line.unitPriceCents * line.quantity, closeTo(9999, 1e-9));
      });

      test(
        'carries the burden because the price comes from the item total',
        () {
          final line = mapper
              .map(
                _labor(
                  id: 'burden',
                  total: 938.88,
                  method: LaborCalculationMethodType.perHour,
                  hours: 16,
                  calculation: const {'laborRate': 52},
                ),
              )
              .single;

          expect(line.unitPriceCents, 5868);
        },
      );

      test('costs the total of the estimate, not the hours times the rounded '
          r'price (10 h, $731.25)', () {
        final line = mapper
            .map(
              _labor(
                id: 'burdened',
                total: 731.25,
                method: LaborCalculationMethodType.perHour,
                hours: 10,
              ),
            )
            .single;

        expect(line.costCents, 73125);
      });

      test('keeps the total of a line with no hours', () {
        final line = mapper
            .map(
              _labor(
                id: 'no-hours',
                total: 500,
                method: LaborCalculationMethodType.perHour,
              ),
            )
            .single;

        expect(line.quantity, 0);
        expect(line.costCents, 50000);
      });

      test('counts days for labor priced per day', () {
        final line = mapper
            .map(
              _labor(
                id: 'days',
                total: 900,
                method: LaborCalculationMethodType.perDay,
                days: 3,
              ),
            )
            .single;

        expect(line.quantity, 3);
        expect(line.unit, CostLineUnit.days);
        expect(line.unitPriceCents, 30000);
      });

      test('has 0 days when a per-day line has no days', () {
        final line = mapper
            .map(
              _labor(
                id: 'nodays',
                total: 0,
                method: LaborCalculationMethodType.perDay,
              ),
            )
            .single;

        expect(line.quantity, 0);
      });

      test('keeps the whole item total on one line for labor priced per unit '
          'of work', () {
        final line = mapper
            .map(
              _labor(
                id: 'unit',
                total: 410.5,
                method: LaborCalculationMethodType.perUnit,
              ),
            )
            .single;

        expect(line.quantity, 1);
        expect(line.unit, isNull);
        expect(line.unitPriceCents, 41050);
      });

      test('falls back to the labor rate when there are no hours', () {
        final line = mapper
            .map(
              _labor(
                id: 'none',
                total: 0,
                method: LaborCalculationMethodType.perHour,
                hours: 0,
                calculation: const {'laborRate': 52},
              ),
            )
            .single;

        expect(line.quantity, 0);
        expect(line.unitPriceCents, 5200);
      });

      test('gives a price of 0 when there are no hours and no labor rate', () {
        final line = mapper
            .map(
              _labor(
                id: 'blank',
                total: 0,
                method: LaborCalculationMethodType.perHour,
              ),
            )
            .single;

        expect(line.quantity, 0);
        expect(line.unitPriceCents, 0);
      });
    });

    group('equipment items', () {
      test('gives the days line, then the delivery fee as its own line '
          r'(4 days at $145.00 and $85.00)', () {
        final lines = mapper.map(
          _equipment(
            id: 'excavator',
            method: EquipmentPricingMethod.day,
            days: 4,
            dailyRate: 145,
            delivery: 85,
          ),
        );

        expect(lines, const [
          EstimateCostLine(
            id: 'excavator',
            category: CostLineCategory.equipment,
            name: 'Equipment excavator',
            quantity: 4,
            unit: CostLineUnit.days,
            unitPriceCents: 14500,
            costCents: 58000,
          ),
          EstimateCostLine(
            id: 'excavator-delivery',
            category: CostLineCategory.equipment,
            name: 'Equipment excavator',
            quantity: 1,
            unit: null,
            unitPriceCents: 8500,
            costCents: 8500,
          ),
        ]);
      });

      test('prices a flat job as one line of quantity 1 with no unit', () {
        final lines = mapper.map(
          _equipment(
            id: 'job',
            method: EquipmentPricingMethod.job,
            jobAmount: 1200.5,
          ),
        );

        expect(lines, hasLength(1));
        expect(lines.single.quantity, 1);
        expect(lines.single.unit, isNull);
        expect(lines.single.unitPriceCents, 120050);
        expect(lines.single.costCents, 120050);
      });

      test('gives no delivery line when the fee is not quoted', () {
        final lines = mapper.map(
          _equipment(
            id: 'e',
            method: EquipmentPricingMethod.day,
            days: 2,
            dailyRate: 100,
          ),
        );

        expect(lines, hasLength(1));
      });

      test('gives no delivery line when delivery is free', () {
        final lines = mapper.map(
          _equipment(
            id: 'e',
            method: EquipmentPricingMethod.day,
            days: 2,
            dailyRate: 100,
            delivery: 0,
          ),
        );

        expect(lines, hasLength(1));
      });

      test('gives a price of 0 for a day line with no rate', () {
        final line = mapper
            .map(_equipment(id: 'e', method: EquipmentPricingMethod.day))
            .single;

        expect(line.quantity, 0);
        expect(line.unitPriceCents, 0);
      });

      test('gives a price of 0 for a job line with no amount', () {
        final line = mapper
            .map(_equipment(id: 'e', method: EquipmentPricingMethod.job))
            .single;

        expect(line.unitPriceCents, 0);
      });
    });

    test('rejects an amount that is not a number', () {
      expect(
        () => mapper.map(
          _material(
            id: 'nan',
            name: 'Broken',
            price: double.nan,
            quantity: 1,
            unit: Unit.pieces,
          ),
        ),
        throwsUnsupportedError,
      );
    });
  });
}
