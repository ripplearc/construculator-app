import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final line = UnfinishedCostLine(
    category: CostItemType.material,
    estimateId: 'estimate-1',
    itemName: 'Plywood 3/4 in',
    quantity: 12,
    unit: Unit.sheets,
    rate: 42.5,
    rateStatus: RateStatus.sampleRateUnverified,
    attachedBuyUnit: Unit.sheets,
    attachedMeasureUnit: Unit.squareFeet,
    wastePercent: 10,
    note: 'Cut to size',
    updatedAt: DateTime.utc(2026, 11, 10, 9).toLocal(),
  );

  group('UnfinishedCostLine.toJson', () {
    test('writes every field', () {
      expect(line.toJson(), {
        'category': 'material',
        'estimateId': 'estimate-1',
        'costItemId': null,
        'itemName': 'Plywood 3/4 in',
        'quantity': 12.0,
        'unit': 'sheets',
        'rate': 42.5,
        'rateStatus': 'sample_rate_unverified',
        'attachedBuyUnit': 'sheets',
        'attachedMeasureUnit': 'squareFeet',
        'wastePercent': 10.0,
        'note': 'Cut to size',
        'updatedAt': '2026-11-10T09:00:00.000Z',
      });
    });

    test('writes no unit and an empty name while neither is typed', () {
      final noUnit = UnfinishedCostLine(
        category: CostItemType.labor,
        estimateId: 'estimate-1',
        updatedAt: line.updatedAt,
      );

      expect(noUnit.toJson()['unit'], isNull);
      expect(noUnit.toJson()['itemName'], '');
    });

    test('writes no rate status and no attached price while none is set', () {
      final noPrice = UnfinishedCostLine(
        category: CostItemType.material,
        estimateId: 'estimate-1',
        updatedAt: line.updatedAt,
      );

      expect(noPrice.toJson()['rateStatus'], isNull);
      expect(noPrice.toJson()['attachedBuyUnit'], isNull);
      expect(noPrice.toJson()['attachedMeasureUnit'], isNull);
    });
  });

  group('UnfinishedCostLine equality', () {
    UnfinishedCostLine copy({
      CostItemType category = CostItemType.material,
      String estimateId = 'estimate-1',
      String? costItemId,
      String itemName = 'Plywood 3/4 in',
      double quantity = 12,
      Unit unit = Unit.sheets,
      double rate = 42.5,
      RateStatus rateStatus = RateStatus.sampleRateUnverified,
      Unit attachedBuyUnit = Unit.sheets,
      Unit attachedMeasureUnit = Unit.squareFeet,
      double wastePercent = 10,
      String note = 'Cut to size',
      Duration later = Duration.zero,
    }) => UnfinishedCostLine(
      category: category,
      estimateId: estimateId,
      costItemId: costItemId,
      itemName: itemName,
      quantity: quantity,
      unit: unit,
      rate: rate,
      rateStatus: rateStatus,
      attachedBuyUnit: attachedBuyUnit,
      attachedMeasureUnit: attachedMeasureUnit,
      wastePercent: wastePercent,
      note: note,
      updatedAt: line.updatedAt.add(later),
    );

    test('lines with the same fields are equal', () {
      expect(copy(), line);
    });

    for (final (field, changed) in [
      ('category', copy(category: CostItemType.labor)),
      ('estimate', copy(estimateId: 'estimate-2')),
      ('saved line', copy(costItemId: 'item-7')),
      ('item name', copy(itemName: 'Primer')),
      ('quantity', copy(quantity: 13)),
      ('unit', copy(unit: Unit.gallons)),
      ('rate', copy(rate: 42.6)),
      ('rate status', copy(rateStatus: RateStatus.ownRateConfirmed)),
      ('attached buy unit', copy(attachedBuyUnit: Unit.boxes)),
      ('attached measure unit', copy(attachedMeasureUnit: Unit.squareMeters)),
      ('waste', copy(wastePercent: 5)),
      ('note', copy(note: 'Leave whole')),
      ('change time', copy(later: _oneSecond)),
    ]) {
      test('lines that differ only in $field are not equal', () {
        expect(changed, isNot(line));
      });
    }
  });

  group('UnfinishedCostLine.isChangeToSavedLine', () {
    test('is false for a line not added yet', () {
      expect(line.isChangeToSavedLine, isFalse);
    });

    test('is true for a change to a saved line', () {
      final change = UnfinishedCostLine(
        category: CostItemType.material,
        estimateId: 'estimate-1',
        costItemId: 'item-7',
        updatedAt: line.updatedAt,
      );

      expect(change.isChangeToSavedLine, isTrue);
    });
  });
}

const _oneSecond = Duration(seconds: 1);
