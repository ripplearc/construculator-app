import 'dart:convert';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/cost_item_repository.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_category.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_line_unit.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_cost_line_entity.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:construculator/libraries/estimation/domain/repositories/estimate_cost_lines_repository.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../../utils/fake_cost_items_database.dart';
import '../../../helpers/cost_item_test_data_map_factory.dart';

void main() {
  const estimateId = 'estimate-1';

  late FakeSupabaseWrapper fakeSupabase;
  late EstimateCostLinesRepository repository;
  late FakeCostItemsDatabase database;

  setUp(() {
    fakeSupabase = FakeSupabaseWrapper(clock: FakeClockImpl());
    Modular.init(
      EstimationModule(
        FakeAppBootstrapFactory.create(supabaseWrapper: fakeSupabase),
      ),
    );
    database = FakeCostItemsDatabase();
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(database);
    repository = Modular.get<EstimateCostLinesRepository>();
  });

  tearDown(Modular.destroy);

  group('EstimateCostLinesRepositoryImpl', () {
    test('includes a line that is only on this phone', () async {
      await Modular.get<CostItemRepository>().addCostItemOnPhone(
        MaterialCostItem(
          id: 'phone-only',
          estimateId: estimateId,
          itemName: 'Cement',
          calculation: const {'unit_price': 10.0, 'quantity': 10.0},
          itemTotalCost: 100,
          createdAt: DateTime.utc(2026, 11, 14),
          updatedAt: DateTime.utc(2026, 11, 14),
          currency: 'USD',
          unitPrice: const Money(amount: 10),
          quantity: const Quantity(value: 10, unit: Unit.bags),
          rateStatus: RateStatus.ownRateUnconfirmed,
          quantityProvenance: QuantityProvenance.manual,
        ),
      );

      final result = await repository.getCostLines(estimateId);

      expect(
        result.fold(
          (failure) => fail('Expected cost lines, got $failure'),
          (lines) => lines.map((line) => line.id),
        ),
        ['phone-only'],
      );
    });

    test('counts a line the server refused, so the lines add up to the total '
        r'of the estimate ($1,214.94)', () async {
      fakeSupabase.addTableData(DatabaseConstants.costItemsTable, [
        CostItemTestDataMapFactory.createMaterialItemData(
          id: 'drywall',
          estimateId: estimateId,
          itemTotalCost: 211.34,
        ),
        CostItemTestDataMapFactory.createLaborItemData(
          id: 'hang',
          estimateId: estimateId,
          itemTotalCost: 832,
        ),
      ]);
      database.seedRefusal({
        'id': 'paint',
        'estimate_id': estimateId,
        'line': jsonEncode({
          ...CostItemTestDataMapFactory.createMaterialItemData(
            id: 'paint',
            estimateId: estimateId,
            itemName: 'Interior paint',
            itemTotalCost: 171.6,
          ),
          'calculation': 'not json',
        }),
        'reason': '42501',
        'refused_at': '2026-11-18T09:30:00.000Z',
      });

      final lines = (await repository.getCostLines(
        estimateId,
      )).fold((failure) => fail('Expected cost lines, got $failure'), (l) => l);
      final total = await Modular.get<CostItemRepository>()
          .getEstimateItemsTotal(estimateId);

      expect(lines.map((line) => line.id), ['drywall', 'hang', 'paint']);
      expect(lines.last.name, 'Interior paint');
      expect(lines.last.costCents, 17160);
      expect(lines.fold<int>(0, (sum, line) => sum + line.costCents), 121494);
      expect(total.getRightOrNull(), 1214.94);
    });

    test('gives no lines for an estimate with no cost items', () async {
      final result = await repository.getCostLines(estimateId);

      expect(result.getRightOrNull(), isEmpty);
    });

    test('turns a stored material, labor and equipment item into lines, the '
        'delivery fee after its equipment line', () async {
      fakeSupabase.addTableData(DatabaseConstants.costItemsTable, [
        CostItemTestDataMapFactory.createMaterialItemData(
          id: 'flooring',
          createdAt: '2026-11-01T00:00:00Z',
          estimateId: estimateId,
          itemName: 'Flooring',
          unitPrice: 2.5,
          quantity: 410.67,
          unit: 'squareFeet',
          itemTotalCost: 1026.68,
        ),
        CostItemTestDataMapFactory.createLaborItemData(
          id: 'hang',
          createdAt: '2026-11-02T00:00:00Z',
          estimateId: estimateId,
          itemName: 'Hang & finish',
          laborHours: 16,
          itemTotalCost: 832,
        ),
        CostItemTestDataMapFactory.createEquipmentItemData(
          id: 'excavator',
          createdAt: '2026-11-03T00:00:00Z',
          estimateId: estimateId,
          itemName: 'Mini excavator',
          duration: 4,
          dailyRate: 145,
          deliveryFee: 85,
          itemTotalCost: 665,
        ),
      ]);

      final lines = (await repository.getCostLines(
        estimateId,
      )).getRightOrNull();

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
      ]);
    });

    test('fails when a stored amount is not a number', () async {
      fakeSupabase.addTableData(DatabaseConstants.costItemsTable, [
        CostItemTestDataMapFactory.createMaterialItemData(
          id: 'broken',
          estimateId: estimateId,
          unitPrice: double.nan,
        ),
      ]);

      final result = await repository.getCostLines(estimateId);

      expect(
        result.getLeftOrNull(),
        const EstimationFailure(errorType: EstimationErrorType.unexpectedError),
      );
    });

    test('returns the failure when the cost items cannot be read', () async {
      fakeSupabase.shouldThrowOnSelectMatch = true;

      final result = await repository.getCostLines(estimateId);

      expect(result.isLeft(), isTrue);
    });
  });
}
