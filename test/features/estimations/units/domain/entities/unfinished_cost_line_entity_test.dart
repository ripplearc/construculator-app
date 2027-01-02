import 'dart:convert';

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
    isFromSampleFile: true,
    typedSearchName: 'Plywood',
    savedDefaultRate: 40,
    updatedAt: DateTime.utc(2026, 11, 10, 9).toLocal(),
  );

  final equipmentLine = UnfinishedCostLine(
    category: CostItemType.equipment,
    estimateId: 'estimate-1',
    itemName: 'Excavator',
    equipmentMethod: EquipmentPricingMethod.job,
    jobAmount: 450,
    deliveryFee: 75,
    updatedAt: line.updatedAt,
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
        'isFromSampleFile': true,
        'typedSearchName': 'Plywood',
        'savedDefaultRate': 40.0,
        'equipmentMethod': null,
        'jobAmount': null,
        'deliveryFee': null,
        'updatedAt': '2026-11-10T09:00:00.000Z',
      });
    });

    test('writes the Equipment method, job amount and delivery fee', () {
      expect(equipmentLine.toJson(), containsPair('equipmentMethod', 'job'));
      expect(equipmentLine.toJson(), containsPair('jobAmount', 450.0));
      expect(equipmentLine.toJson(), containsPair('deliveryFee', 75.0));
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
      bool isFromSampleFile = true,
      String typedSearchName = 'Plywood',
      double savedDefaultRate = 40,
      EquipmentPricingMethod equipmentMethod = EquipmentPricingMethod.job,
      double jobAmount = 450,
      double deliveryFee = 75,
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
      isFromSampleFile: isFromSampleFile,
      typedSearchName: typedSearchName,
      savedDefaultRate: savedDefaultRate,
      equipmentMethod: equipmentMethod,
      jobAmount: jobAmount,
      deliveryFee: deliveryFee,
      updatedAt: line.updatedAt.add(later),
    );

    final full = copy();

    test('lines with the same fields are equal', () {
      expect(copy(), full);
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
      ('sample file', copy(isFromSampleFile: false)),
      ('typed search name', copy(typedSearchName: 'Ply')),
      ('saved default rate', copy(savedDefaultRate: 41)),
      ('equipment method', copy(equipmentMethod: EquipmentPricingMethod.day)),
      ('job amount', copy(jobAmount: 451)),
      ('delivery fee', copy(deliveryFee: 76)),
      ('change time', copy(later: _oneSecond)),
    ]) {
      test('lines that differ only in $field are not equal', () {
        expect(changed, isNot(full));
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

  group('UnfinishedCostLine.fromJson', () {
    test('reads back what toJson wrote', () {
      expect(UnfinishedCostLine.fromJson(line.toJson()), line);
    });

    test('reads back every field, with each set to a value that is not its '
        'default', () {
      final everyField = UnfinishedCostLine(
        category: CostItemType.material,
        estimateId: 'estimate-1',
        costItemId: 'item-7',
        itemName: 'Interior paint · ProClassic',
        quantity: 3,
        unit: Unit.gallons,
        rate: 52,
        rateStatus: RateStatus.ownRateUnconfirmed,
        attachedBuyUnit: Unit.gallons,
        attachedMeasureUnit: Unit.squareFeet,
        wastePercent: 0,
        note: 'Two coats',
        isFromSampleFile: true,
        typedSearchName: 'Interior paint ',
        savedDefaultRate: 48.5,
        equipmentMethod: EquipmentPricingMethod.job,
        jobAmount: 450,
        deliveryFee: 75,
        updatedAt: DateTime.utc(2026, 11, 10, 9).toLocal(),
      );
      final bare = UnfinishedCostLine(
        category: CostItemType.labor,
        estimateId: '',
        updatedAt: DateTime.utc(2026).toLocal(),
      );
      for (final (index, value) in everyField.props.indexed) {
        expect(value, isNot(bare.props[index]), reason: 'props[$index] unset');
      }

      final stored = jsonDecode(jsonEncode(everyField.toJson()));

      expect(
        UnfinishedCostLine.fromJson(stored as Map<String, dynamic>),
        everyField,
      );
    });

    test('reads a record without the sample fields as a rate not from the '
        'sample file, with no typed name', () {
      final json = line.toJson()
        ..remove('isFromSampleFile')
        ..remove('typedSearchName');

      expect(
        UnfinishedCostLine.fromJson(json),
        isA<UnfinishedCostLine>()
            .having((l) => l.isFromSampleFile, 'isFromSampleFile', isFalse)
            .having((l) => l.typedSearchName, 'typedSearchName', isNull),
      );
    });

    test('reads a record written before the saved default was kept as having '
        'none', () {
      final json = line.toJson()..remove('savedDefaultRate');

      expect(
        UnfinishedCostLine.fromJson(json),
        isA<UnfinishedCostLine>().having(
          (l) => l.savedDefaultRate,
          'savedDefaultRate',
          isNull,
        ),
      );
    });

    for (final blank in const ['', '   ']) {
      test('reads a blank typed name "$blank" as no typed name', () {
        expect(
          UnfinishedCostLine.fromJson({
            ...line.toJson(),
            'typedSearchName': blank,
          }),
          isA<UnfinishedCostLine>().having(
            (l) => l.typedSearchName,
            'typedSearchName',
            isNull,
          ),
        );
      });
    }
    test('reads back an Equipment line priced by the job', () {
      expect(
        UnfinishedCostLine.fromJson(equipmentLine.toJson()),
        equipmentLine,
      );
    });

    test('reads back a free delivery as 0, not as no fee', () {
      final free = UnfinishedCostLine(
        category: CostItemType.equipment,
        estimateId: 'estimate-1',
        deliveryFee: 0,
        updatedAt: equipmentLine.updatedAt,
      );

      expect(
        UnfinishedCostLine.fromJson(free.toJson()),
        isA<UnfinishedCostLine>().having(
          (l) => l.deliveryFee,
          'deliveryFee',
          0,
        ),
      );
    });

    test('reads an Equipment line priced by the day', () {
      final json = {...equipmentLine.toJson(), 'equipmentMethod': 'day'};

      expect(
        UnfinishedCostLine.fromJson(json),
        _lineWith(
          'equipmentMethod',
          (l) => l.equipmentMethod,
          EquipmentPricingMethod.day,
        ),
      );
    });

    test('reads an unknown Equipment method as no method', () {
      final json = {...equipmentLine.toJson(), 'equipmentMethod': 'hourly'};

      expect(
        UnfinishedCostLine.fromJson(json),
        _lineWith('equipmentMethod', (l) => l.equipmentMethod, isNull),
      );
    });

    test('reads a line written before the Equipment fields were kept', () {
      final json = line.toJson()
        ..remove('equipmentMethod')
        ..remove('jobAmount')
        ..remove('deliveryFee');

      expect(UnfinishedCostLine.fromJson(json), line);
    });

    test('reads whole numbers written as ints', () {
      final json = {
        ...line.toJson(),
        'quantity': 13,
        'rate': 14,
        'wastePercent': 5,
      };

      expect(
        UnfinishedCostLine.fromJson(json),
        isA<UnfinishedCostLine>()
            .having((l) => l.quantity, 'quantity', 13.0)
            .having((l) => l.rate, 'rate', 14.0)
            .having((l) => l.wastePercent, 'wastePercent', 5.0),
      );
    });

    test('reads a time written in UTC back as the same local time', () {
      final json = {...line.toJson(), 'updatedAt': '2026-11-10T09:00:00Z'};

      expect(
        UnfinishedCostLine.fromJson(json),
        _lineWith(
          'updatedAt',
          (l) => l.updatedAt,
          DateTime.utc(2026, 11, 10, 9).toLocal(),
        ),
      );
    });

    test('reads an unknown unit as no unit', () {
      final json = {...line.toJson(), 'unit': 'furlongs'};

      expect(
        UnfinishedCostLine.fromJson(json),
        _lineWith('unit', (l) => l.unit, isNull),
      );
    });

    test('reads optional fields of the wrong type as empty', () {
      final json = {
        ...line.toJson(),
        'costItemId': 7,
        'itemName': 7,
        'quantity': '12',
        'rate': '42.5',
        'rateStatus': 3,
        'attachedBuyUnit': 7,
        'attachedMeasureUnit': true,
        'wastePercent': true,
        'note': 1,
        'isFromSampleFile': 'true',
        'typedSearchName': 7,
        'savedDefaultRate': '40',
        'equipmentMethod': 3,
        'jobAmount': '450',
        'deliveryFee': true,
      };

      expect(
        UnfinishedCostLine.fromJson(json),
        isA<UnfinishedCostLine>()
            .having((l) => l.costItemId, 'costItemId', isNull)
            .having((l) => l.itemName, 'itemName', '')
            .having((l) => l.quantity, 'quantity', isNull)
            .having((l) => l.rate, 'rate', isNull)
            .having((l) => l.rateStatus, 'rateStatus', isNull)
            .having((l) => l.attachedBuyUnit, 'attachedBuyUnit', isNull)
            .having((l) => l.attachedMeasureUnit, 'attachedMeasureUnit', isNull)
            .having((l) => l.wastePercent, 'wastePercent', isNull)
            .having((l) => l.note, 'note', isNull)
            .having((l) => l.isFromSampleFile, 'isFromSampleFile', isFalse)
            .having((l) => l.typedSearchName, 'typedSearchName', isNull)
            .having((l) => l.savedDefaultRate, 'savedDefaultRate', isNull)
            .having((l) => l.equipmentMethod, 'equipmentMethod', isNull)
            .having((l) => l.jobAmount, 'jobAmount', isNull)
            .having((l) => l.deliveryFee, 'deliveryFee', isNull),
      );
    });

    test('reads an unknown rate status as no rate', () {
      final json = {...line.toJson(), 'rateStatus': 'guessed'};

      expect(
        UnfinishedCostLine.fromJson(json),
        _lineWith('rateStatus', (l) => l.rateStatus, RateStatus.missing),
      );
    });

    test('reads a line with no rate status and no attached price', () {
      final json = {
        ...line.toJson(),
        'rateStatus': null,
        'attachedBuyUnit': null,
        'attachedMeasureUnit': null,
      };

      expect(
        UnfinishedCostLine.fromJson(json),
        isA<UnfinishedCostLine>()
            .having((l) => l.rateStatus, 'rateStatus', isNull)
            .having((l) => l.attachedBuyUnit, 'attachedBuyUnit', isNull)
            .having(
              (l) => l.attachedMeasureUnit,
              'attachedMeasureUnit',
              isNull,
            ),
      );
    });

    test('reads back the saved line id', () {
      final json = {...line.toJson(), 'costItemId': 'item-7'};

      expect(
        UnfinishedCostLine.fromJson(json),
        _lineWith('costItemId', (l) => l.costItemId, 'item-7'),
      );
    });

    for (final (name, change) in [
      ('category', <String, Object?>{'category': null}),
      ('estimate', <String, Object?>{'estimateId': 7}),
      ('change time', <String, Object?>{'updatedAt': null}),
      ('change time as text', <String, Object?>{'updatedAt': 20261110}),
    ]) {
      test('returns null without a usable $name', () {
        expect(
          UnfinishedCostLine.fromJson({...line.toJson(), ...change}),
          isNull,
        );
      });
    }
  });
}

const _oneSecond = Duration(seconds: 1);

Matcher _lineWith(
  String name,
  Object? Function(UnfinishedCostLine line) field,
  Object? value,
) => isA<UnfinishedCostLine>().having(field, name, value);
