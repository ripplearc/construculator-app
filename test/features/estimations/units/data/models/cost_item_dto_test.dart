import 'package:construculator/features/estimation/data/models/cost_item_dto.dart';
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/libraries/powersync/models/schema.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/cost_item_test_data_map_factory.dart';

void main() {
  group('CostItemDto', () {
    group('toJson id handling', () {
      CostItemDto dtoWithId(String id) => CostItemDto(
        id: id,
        estimateId: 'estimate-456',
        itemName: 'Concrete Mix',
        itemType: 'material',
        calculation: const {'base': 100.0},
        itemTotalCost: 100.0,
        createdAt: '2025-02-25T14:30:00.000Z',
        updatedAt: '2025-02-25T14:30:00.000Z',
        currency: 'USD',
      );

      test('an empty id omits the id key (so the uuid column default '
          'generates one)', () {
        final json = dtoWithId('').toJson();

        expect(json.containsKey('id'), isFalse);
      });

      test('a real id keeps the id key (so an update targets the right '
          'row)', () {
        final json = dtoWithId('item-123').toJson();

        expect(json['id'], 'item-123');
      });
    });

    group('the phone\'s cost_items table', () {
      test('has a column for every field toJson uploads except the id', () {
        const fullyFilled = CostItemDto(
          id: 'line-1',
          estimateId: 'estimate-1',
          itemName: 'Plywood',
          itemType: 'material',
          calculation: {'unit_price': 10.0},
          itemTotalCost: 20,
          createdAt: '2026-11-14T10:00:00.000Z',
          updatedAt: '2026-11-14T10:00:00.000Z',
          currency: 'USD',
          productLink: 'https://example.com',
          description: 'Sheet',
          unitPrice: 10,
          quantity: 2,
          unitMeasurement: 'pieces',
          pricingMethod: 'day',
          duration: 1,
          dailyRate: 1,
          jobAmount: 1,
          deliveryFee: 1,
          rateStatus: 'missing',
          laborCalcMethod: 'per_hour',
          laborDays: 1,
          laborHours: 1,
          laborUnitType: 'unit',
          laborUnitValue: 1,
          crewSize: 1,
          wastePercent: 1,
          quantityProvenance: 'manual',
          calculatorFormula: 'a * b',
          typedSearchName: 'Plywood',
        );
        final columns = schema.tables
            .singleWhere((table) => table.name == 'cost_items')
            .columns
            .map((column) => column.name);

        expect(
          columns,
          unorderedEquals(fullyFilled.toJson().keys.toSet()..remove('id')),
        );
      });
    });

    group('fromRow', () {
      Map<String, dynamic> row({Object? calculation}) => {
        'id': 'line-1',
        'estimate_id': 'estimate-456',
        'item_name': 'Concrete Mix',
        'item_type': 'material',
        'calculation': calculation,
        'item_total_cost': 100.0,
        'created_at': '2025-02-25T14:30:00.000Z',
        'updated_at': '2025-02-25T14:30:00.000Z',
        'currency': 'USD',
        'crew_size': null,
      };

      test('reads the calculation from the JSON text the phone stores', () {
        final dto = CostItemDto.fromRow(
          row(calculation: '{"unit_price":10.5,"quantity":2.0}'),
        );

        expect(dto.calculation, {'unit_price': 10.5, 'quantity': 2.0});
      });

      test('reads an empty calculation when the column holds no text', () {
        expect(CostItemDto.fromRow(row()).calculation, isEmpty);
      });

      test('fails on calculation text that is not JSON', () {
        expect(
          () => CostItemDto.fromRow(row(calculation: 'not json')),
          throwsFormatException,
        );
      });
    });

    group('MaterialCostItem', () {
      final testJson = CostItemTestDataMapFactory.createMaterialItemData(
        id: 'item-123',
        estimateId: 'estimate-456',
        itemName: 'Concrete Mix',
        description: 'High quality concrete mix',
        unitPrice: 100.0,
        quantity: 50.0,
        unit: 'pieces',
        productLink: 'https://example.com/concrete',
        calculation: {'base': 100.0, 'tax': 10.0},
        itemTotalCost: 5000.0,
        createdAt: '2025-02-25T14:30:00.000Z',
        updatedAt: '2025-02-25T14:30:00.000Z',
      );

      final testDto = CostItemDto(
        id: 'item-123',
        estimateId: 'estimate-456',
        itemName: 'Concrete Mix',
        itemType: 'material',
        calculation: {'base': 100.0, 'tax': 10.0},
        itemTotalCost: 5000.0,
        createdAt: '2025-02-25T14:30:00.000Z',
        updatedAt: '2025-02-25T14:30:00.000Z',
        currency: 'USD',
        unitPrice: 100.0,
        quantity: 50.0,
        unitMeasurement: 'pieces',
        rateStatus: 'missing',
        quantityProvenance: 'manual',
        productLink: 'https://example.com/concrete',
        description: 'High quality concrete mix',
      );

      final testEntity = MaterialCostItem(
        id: 'item-123',
        estimateId: 'estimate-456',
        itemName: 'Concrete Mix',
        calculation: const {'base': 100.0, 'tax': 10.0},
        itemTotalCost: 5000.0,
        createdAt: DateTime.parse('2025-02-25T14:30:00.000Z'),
        updatedAt: DateTime.parse('2025-02-25T14:30:00.000Z'),
        currency: 'USD',
        unitPrice: const Money(amount: 100.0, currency: 'USD'),
        quantity: const Quantity(value: 50.0, unit: Unit.pieces),
        rateStatus: RateStatus.missing,
        quantityProvenance: QuantityProvenance.manual,
        productLink: 'https://example.com/concrete',
        description: 'High quality concrete mix',
      );

      group('fromJson', () {
        test('creates MaterialCostItem DTO from complete JSON', () {
          final dto = CostItemDto.fromJson(testJson);

          expect(dto, testDto);
        });

        test('handles integer values for numeric fields', () {
          final jsonWithInts = {
            ...testJson,
            'unit_price': 100,
            'quantity': 50,
            'item_total_cost': 5000,
          };

          final dto = CostItemDto.fromJson(jsonWithInts);

          expect(dto.unitPrice, 100.0);
          expect(dto.quantity, 50.0);
          expect(dto, testDto);
        });
      });

      group('toJson', () {
        test('converts DTO to JSON with all fields', () {
          final json = testDto.toJson();

          expect(json, testJson);
        });

        test('uses snake_case for JSON keys', () {
          final json = testDto.toJson();

          expect(json.keys, contains('estimate_id'));
          expect(json.keys, contains('item_name'));
          expect(json.keys, contains('item_type'));
          expect(json.keys, contains('item_total_cost'));
          expect(json.keys, contains('created_at'));
          expect(json.keys, contains('updated_at'));
        });
      });

      group('toEntity', () {
        test('converts DTO to MaterialCostItem domain entity', () {
          final entity = testDto.toEntity();

          expect(entity, testEntity);
        });

        test('correctly instantiates MaterialCostItem based on item_type', () {
          final entity = testDto.toEntity();

          expect(entity, isA<MaterialCostItem>());
          expect(entity, testEntity);
        });
      });

      group('fromEntity', () {
        test('converts MaterialCostItem entity to DTO', () {
          final dto = CostItemDto.fromEntity(testEntity);

          expect(dto, testDto);
        });
      });

      group('v2 fields', () {
        final v2Json = CostItemTestDataMapFactory.createMaterialItemData(
          itemName: 'Interior paint · ProClassic',
          wastePercent: 12.5,
          rateStatus: 'sample_rate_unverified',
          quantityProvenance: 'from_calculator',
          calculatorFormula: '47.24in x 94.49in',
          typedSearchName: 'Interior paint',
        );

        final v2Entity = MaterialCostItem(
          id: 'item-material-1',
          estimateId: 'estimate-123',
          itemName: 'Interior paint · ProClassic',
          description: 'Test description',
          calculation: const {'unit_price': 100.0, 'quantity': 5.0},
          itemTotalCost: 500.0,
          createdAt: DateTime.parse('2024-01-01T00:00:00.000Z'),
          updatedAt: DateTime.parse('2024-01-01T00:00:00.000Z'),
          currency: 'USD',
          unitPrice: const Money(amount: 100.0, currency: 'USD'),
          quantity: const Quantity(value: 5.0, unit: Unit.pieces),
          wastePercent: 12.5,
          rateStatus: RateStatus.sampleRateUnverified,
          quantityProvenance: QuantityProvenance.fromCalculator,
          calculatorFormula: '47.24in x 94.49in',
          typedSearchName: 'Interior paint',
        );

        test('fromJson reads waste_percent, quantity_provenance, formula and '
            'typed name', () {
          final dto = CostItemDto.fromJson(v2Json);

          expect(dto.wastePercent, 12.5);
          expect(dto.rateStatus, 'sample_rate_unverified');
          expect(dto.quantityProvenance, 'from_calculator');
          expect(dto.calculatorFormula, '47.24in x 94.49in');
          expect(dto.typedSearchName, 'Interior paint');
        });

        test('a row saved before the typed name was kept reads as no typed '
            'name', () {
          final entity =
              CostItemDto.fromJson(
                    {...v2Json}..remove('typed_search_name'),
                  ).toEntity()
                  as MaterialCostItem;

          expect(entity.typedSearchName, isNull);
          expect(entity.itemName, 'Interior paint · ProClassic');
        });

        test('an empty typed name, from a pick with nothing typed, is read '
            'and written as empty', () {
          final json = {...v2Json, 'typed_search_name': ''};

          final entity =
              CostItemDto.fromJson(json).toEntity() as MaterialCostItem;

          expect(entity.typedSearchName, '');
          expect(
            CostItemDto.fromEntity(entity).toJson()['typed_search_name'],
            '',
          );
        });

        test('rows that differ only in the typed name are not equal', () {
          expect(
            CostItemDto.fromJson(v2Json),
            isNot(
              CostItemDto.fromJson({...v2Json, 'typed_search_name': 'Primer'}),
            ),
          );
        });

        test('toEntity maps every v2 field', () {
          expect(CostItemDto.fromJson(v2Json).toEntity(), v2Entity);
        });

        test('fromEntity writes every v2 field', () {
          final json = CostItemDto.fromEntity(v2Entity).toJson();

          expect(json['waste_percent'], 12.5);
          expect(json['rate_status'], 'sample_rate_unverified');
          expect(json['quantity_provenance'], 'from_calculator');
          expect(json['calculator_formula'], '47.24in x 94.49in');
          expect(json['typed_search_name'], 'Interior paint');
        });

        test('JSON -> DTO -> Entity -> DTO -> JSON round-trips', () {
          final dto = CostItemDto.fromJson(v2Json);
          final dtoAgain = CostItemDto.fromEntity(dto.toEntity());

          expect(dtoAgain, dto);
          expect(dtoAgain.toJson(), v2Json);
        });

        test('Entity -> DTO -> Entity round-trips', () {
          final entityAgain = CostItemDto.fromEntity(v2Entity).toEntity();

          expect(entityAgain, v2Entity);
        });

        test('reads an integer waste_percent as a double', () {
          final dto = CostItemDto.fromJson({...v2Json, 'waste_percent': 10});

          expect(dto.wastePercent, 10.0);
        });

        test('an explicit zero waste_percent stays zero', () {
          final json = CostItemTestDataMapFactory.createMaterialItemData(
            wastePercent: 0.0,
          );

          final entity =
              CostItemDto.fromJson(json).toEntity() as MaterialCostItem;

          expect(entity.wastePercent, 0.0);
        });

        test('an absent waste_percent stays unset', () {
          final entity =
              CostItemDto.fromJson(
                    CostItemTestDataMapFactory.createMaterialItemData(),
                  ).toEntity()
                  as MaterialCostItem;

          expect(entity.wastePercent, isNull);
        });

        test(
          'missing provenance and rate status read as manual and missing',
          () {
            final json = {
              ...CostItemTestDataMapFactory.createMaterialItemData(),
              'quantity_provenance': null,
              'rate_status': null,
            };

            final entity =
                CostItemDto.fromJson(json).toEntity() as MaterialCostItem;

            expect(entity.quantityProvenance, QuantityProvenance.manual);
            expect(entity.rateStatus, RateStatus.missing);
          },
        );

        test('an unknown quantity_provenance reads as manual', () {
          final json = {...v2Json, 'quantity_provenance': 'telepathy'};

          final entity =
              CostItemDto.fromJson(json).toEntity() as MaterialCostItem;

          expect(entity.quantityProvenance, QuantityProvenance.manual);
          expect(entity.calculatorFormula, isNull);
        });

        test(
          'a row with a formula but manual provenance drops the formula',
          () {
            final json = {...v2Json, 'quantity_provenance': 'manual'};

            final entity =
                CostItemDto.fromJson(json).toEntity() as MaterialCostItem;

            expect(entity.quantityProvenance, QuantityProvenance.manual);
            expect(entity.calculatorFormula, isNull);
          },
        );

        test('a calculator row with no formula keeps its provenance', () {
          final json = {...v2Json, 'calculator_formula': null};

          final entity =
              CostItemDto.fromJson(json).toEntity() as MaterialCostItem;

          expect(entity.quantityProvenance, QuantityProvenance.fromCalculator);
          expect(entity.calculatorFormula, isNull);
        });

        test('equipment and labor lines never write material-only fields', () {
          final equipmentEntity = CostItemDto.fromJson(
            CostItemTestDataMapFactory.createEquipmentItemData(),
          ).toEntity();
          final laborEntity = CostItemDto.fromJson(
            CostItemTestDataMapFactory.createLaborItemData(),
          ).toEntity();

          for (final entity in [equipmentEntity, laborEntity]) {
            final dto = CostItemDto.fromEntity(entity);

            expect(dto.wastePercent, isNull);
            expect(dto.quantityProvenance, isNull);
            expect(dto.calculatorFormula, isNull);
            expect(dto.typedSearchName, isNull);
          }
        });

        test('a labor line writes no rate_status', () {
          final entity = CostItemDto.fromJson(
            CostItemTestDataMapFactory.createLaborItemData(),
          ).toEntity();

          expect(CostItemDto.fromEntity(entity).rateStatus, isNull);
        });

        test('toJson no longer writes a brand key', () {
          expect(
            CostItemDto.fromJson(v2Json).toJson().containsKey('brand'),
            isFalse,
          );
        });

        test('a stored brand value is ignored when reading', () {
          final dto = CostItemDto.fromJson({...v2Json, 'brand': 'Acme'});

          expect(dto, CostItemDto.fromJson(v2Json));
        });

        test('product_link is unchanged', () {
          final json = {...v2Json, 'product_link': 'ProClassic'};

          final entity =
              CostItemDto.fromJson(json).toEntity() as MaterialCostItem;

          expect(entity.productLink, 'ProClassic');
          expect(
            CostItemDto.fromEntity(entity).toJson()['product_link'],
            'ProClassic',
          );
        });
      });
    });

    group('LaborCostItem', () {
      final testJson = CostItemTestDataMapFactory.createLaborItemData(
        id: 'item-789',
        estimateId: 'estimate-456',
        itemName: 'Electrician Work',
        description: 'Electrical installation',
        laborCalcMethod: 'per_hour',
        laborDays: 5.0,
        laborHours: 40.0,
        laborUnitType: 'hourly',
        laborUnitValue: 50.0,
        crewSize: 2,
        calculation: {'hours': 40.0, 'rate': 50.0},
        itemTotalCost: 2000.0,
        createdAt: '2025-02-25T15:00:00.000Z',
        updatedAt: '2025-02-25T15:00:00.000Z',
      );

      final testDto = CostItemDto(
        id: 'item-789',
        estimateId: 'estimate-456',
        itemName: 'Electrician Work',
        itemType: 'labor',
        calculation: {'hours': 40.0, 'rate': 50.0},
        itemTotalCost: 2000.0,
        createdAt: '2025-02-25T15:00:00.000Z',
        updatedAt: '2025-02-25T15:00:00.000Z',
        currency: 'USD',
        laborCalcMethod: 'per_hour',
        laborDays: 5.0,
        laborHours: 40.0,
        laborUnitType: 'hourly',
        laborUnitValue: 50.0,
        crewSize: 2,
        description: 'Electrical installation',
      );

      final testEntity = LaborCostItem(
        id: 'item-789',
        estimateId: 'estimate-456',
        itemName: 'Electrician Work',
        calculation: const {'hours': 40.0, 'rate': 50.0},
        itemTotalCost: 2000.0,
        createdAt: DateTime.parse('2025-02-25T15:00:00.000Z'),
        updatedAt: DateTime.parse('2025-02-25T15:00:00.000Z'),
        currency: 'USD',
        laborCalcMethod: LaborCalculationMethodType.perHour,
        laborValue: const LaborValue(
          laborDays: 5.0,
          laborHours: 40.0,
          laborUnitType: 'hourly',
          laborUnitValue: 50.0,
        ),
        crewSize: 2,
        description: 'Electrical installation',
      );

      group('fromJson', () {
        test('creates LaborCostItem DTO from complete JSON', () {
          final dto = CostItemDto.fromJson(testJson);

          expect(dto, testDto);
        });
      });

      group('toEntity', () {
        test('converts DTO to LaborCostItem domain entity', () {
          final entity = testDto.toEntity();

          expect(entity, testEntity);
        });

        test('correctly instantiates LaborCostItem based on item_type', () {
          final entity = testDto.toEntity();

          expect(entity, isA<LaborCostItem>());
          expect(entity, testEntity);
        });
      });

      group('fromEntity', () {
        test('converts LaborCostItem entity to DTO', () {
          final dto = CostItemDto.fromEntity(testEntity);

          expect(dto, testDto);
        });
      });

      test(
        'round-trip: JSON -> DTO -> Entity -> DTO -> JSON is consistent',
        () {
          final dto = CostItemDto.fromJson(testJson);
          final entity = dto.toEntity();
          final dtoAgain = CostItemDto.fromEntity(entity);
          final jsonAgain = dtoAgain.toJson();

          expect(dtoAgain, dto);
          expect(jsonAgain, testJson);
        },
      );
    });

    group('EquipmentCostItem', () {
      group('day pricing', () {
        final testJson = CostItemTestDataMapFactory.createEquipmentItemData(
          id: 'item-999',
          estimateId: 'estimate-456',
          itemName: 'Excavator Rental',
          description: 'Heavy equipment rental',
          pricingMethod: 'day',
          duration: 5.0,
          dailyRate: 500.0,
          deliveryFee: 50.0,
          rateStatus: 'own_rate_confirmed',
          productLink: 'https://example.com/excavator',
          calculation: {'daily_rate': 500.0, 'duration': 5.0},
          itemTotalCost: 2500.0,
          createdAt: '2025-02-25T16:00:00.000Z',
          updatedAt: '2025-02-25T16:00:00.000Z',
        );

        final testDto = CostItemDto(
          id: 'item-999',
          estimateId: 'estimate-456',
          itemName: 'Excavator Rental',
          itemType: 'equipment',
          calculation: {'daily_rate': 500.0, 'duration': 5.0},
          itemTotalCost: 2500.0,
          createdAt: '2025-02-25T16:00:00.000Z',
          updatedAt: '2025-02-25T16:00:00.000Z',
          currency: 'USD',
          pricingMethod: 'day',
          duration: 5.0,
          dailyRate: 500.0,
          deliveryFee: 50.0,
          rateStatus: 'own_rate_confirmed',
          productLink: 'https://example.com/excavator',
          description: 'Heavy equipment rental',
        );

        final testEntity = EquipmentCostItem(
          id: 'item-999',
          estimateId: 'estimate-456',
          itemName: 'Excavator Rental',
          calculation: const {'daily_rate': 500.0, 'duration': 5.0},
          itemTotalCost: 2500.0,
          createdAt: DateTime.parse('2025-02-25T16:00:00.000Z'),
          updatedAt: DateTime.parse('2025-02-25T16:00:00.000Z'),
          currency: 'USD',
          pricingMethod: EquipmentPricingMethod.day,
          duration: 5.0,
          dailyRate: const Money(amount: 500.0, currency: 'USD'),
          deliveryFee: const Money(amount: 50.0, currency: 'USD'),
          rateStatus: RateStatus.ownRateConfirmed,
          productLink: 'https://example.com/excavator',
          description: 'Heavy equipment rental',
        );

        group('fromJson', () {
          test('creates EquipmentCostItem DTO from complete JSON', () {
            final dto = CostItemDto.fromJson(testJson);

            expect(dto, testDto);
          });
        });

        group('toEntity', () {
          test('converts DTO to EquipmentCostItem domain entity', () {
            final entity = testDto.toEntity();

            expect(entity, testEntity);
          });

          test(
            'correctly instantiates EquipmentCostItem based on item_type',
            () {
              final entity = testDto.toEntity();

              expect(entity, isA<EquipmentCostItem>());
              expect(entity, testEntity);
            },
          );
        });

        group('fromEntity', () {
          test('converts EquipmentCostItem entity to DTO', () {
            final dto = CostItemDto.fromEntity(testEntity);

            expect(dto, testDto);
          });
        });

        test(
          'round-trip: JSON -> DTO -> Entity -> DTO -> JSON is consistent',
          () {
            final dto = CostItemDto.fromJson(testJson);
            final entity = dto.toEntity();
            final dtoAgain = CostItemDto.fromEntity(entity);
            final jsonAgain = dtoAgain.toJson();

            expect(dtoAgain, dto);
            expect(jsonAgain, testJson);
          },
        );
      });

      group('job pricing', () {
        final testJson = CostItemTestDataMapFactory.createEquipmentItemData(
          id: 'item-1000',
          estimateId: 'estimate-456',
          itemName: 'Crane Rental',
          description: 'Flat-rate crane job',
          pricingMethod: 'job',
          jobAmount: 3000.0,
          rateStatus: 'sample_rate_unverified',
          calculation: {'job_amount': 3000.0},
          itemTotalCost: 3000.0,
          createdAt: '2025-02-25T16:00:00.000Z',
          updatedAt: '2025-02-25T16:00:00.000Z',
        );

        final testDto = CostItemDto(
          id: 'item-1000',
          estimateId: 'estimate-456',
          itemName: 'Crane Rental',
          itemType: 'equipment',
          calculation: {'job_amount': 3000.0},
          itemTotalCost: 3000.0,
          createdAt: '2025-02-25T16:00:00.000Z',
          updatedAt: '2025-02-25T16:00:00.000Z',
          currency: 'USD',
          pricingMethod: 'job',
          jobAmount: 3000.0,
          rateStatus: 'sample_rate_unverified',
          description: 'Flat-rate crane job',
        );

        final testEntity = EquipmentCostItem(
          id: 'item-1000',
          estimateId: 'estimate-456',
          itemName: 'Crane Rental',
          calculation: const {'job_amount': 3000.0},
          itemTotalCost: 3000.0,
          createdAt: DateTime.parse('2025-02-25T16:00:00.000Z'),
          updatedAt: DateTime.parse('2025-02-25T16:00:00.000Z'),
          currency: 'USD',
          pricingMethod: EquipmentPricingMethod.job,
          jobAmount: const Money(amount: 3000.0, currency: 'USD'),
          rateStatus: RateStatus.sampleRateUnverified,
          description: 'Flat-rate crane job',
        );

        group('fromJson', () {
          test('creates EquipmentCostItem DTO from complete JSON', () {
            final dto = CostItemDto.fromJson(testJson);

            expect(dto, testDto);
          });
        });

        group('toEntity', () {
          test('converts DTO to EquipmentCostItem domain entity', () {
            final entity = testDto.toEntity();

            expect(entity, testEntity);
          });
        });

        group('fromEntity', () {
          test('converts EquipmentCostItem entity to DTO', () {
            final dto = CostItemDto.fromEntity(testEntity);

            expect(dto, testDto);
          });
        });

        test(
          'round-trip: JSON -> DTO -> Entity -> DTO -> JSON is consistent',
          () {
            final dto = CostItemDto.fromJson(testJson);
            final entity = dto.toEntity();
            final dtoAgain = CostItemDto.fromEntity(entity);
            final jsonAgain = dtoAgain.toJson();

            expect(dtoAgain, dto);
            expect(jsonAgain, testJson);
          },
        );
      });
    });

    group('round-trip conversion', () {
      test(
        'JSON -> DTO -> Entity conversion is consistent for MaterialCostItem',
        () {
          final json = CostItemTestDataMapFactory.createMaterialItemData(
            id: 'item-123',
            estimateId: 'estimate-456',
            itemName: 'Concrete Mix',
            unitPrice: 100.0,
            quantity: 50.0,
            unit: 'pieces',
            calculation: {'base': 100.0},
            itemTotalCost: 5000.0,
            createdAt: '2025-02-25T14:30:00.000Z',
            updatedAt: '2025-02-25T14:30:00.000Z',
          );

          final dto = CostItemDto.fromJson(json);
          final entity = dto.toEntity();
          final dtoAgain = CostItemDto.fromEntity(entity);
          final jsonAgain = dtoAgain.toJson();

          expect(dtoAgain, dto);
          expect(jsonAgain, json);
        },
      );

      test(
        'Entity -> DTO -> JSON conversion is consistent for LaborCostItem',
        () {
          final entity = LaborCostItem(
            id: 'item-789',
            estimateId: 'estimate-456',
            itemName: 'Electrician Work',
            calculation: const {'hours': 40.0},
            itemTotalCost: 2000.0,
            createdAt: DateTime.parse('2025-02-25T15:00:00.000Z'),
            updatedAt: DateTime.parse('2025-02-25T15:00:00.000Z'),
            currency: 'USD',
            laborCalcMethod: LaborCalculationMethodType.perHour,
            laborValue: const LaborValue(laborHours: 40.0),
          );

          final dto = CostItemDto.fromEntity(entity);
          final entityAgain = dto.toEntity();

          expect(entityAgain, entity);
          expect(dto, CostItemDto.fromJson(dto.toJson()));
        },
      );

      test('JSON -> DTO -> JSON produces identical result', () {
        final json = CostItemTestDataMapFactory.createEquipmentItemData(
          id: 'item-999',
          estimateId: 'estimate-456',
          itemName: 'Excavator Rental',
          pricingMethod: 'day',
          duration: 5.0,
          dailyRate: 500.0,
          calculation: {'daily_rate': 500.0, 'duration': 5.0},
          itemTotalCost: 2500.0,
          description: null,
          createdAt: '2025-02-25T16:00:00.000Z',
          updatedAt: '2025-02-25T16:00:00.000Z',
        );

        final dto = CostItemDto.fromJson(json);
        final resultJson = dto.toJson();

        expect(resultJson, json);
      });

      test('Entity -> DTO -> Entity produces equivalent result', () {
        final entity = MaterialCostItem(
          id: 'item-123',
          estimateId: 'estimate-456',
          itemName: 'Concrete Mix',
          calculation: const {'base': 100.0},
          itemTotalCost: 5000.0,
          createdAt: DateTime.parse('2025-02-25T14:30:00.000Z'),
          updatedAt: DateTime.parse('2025-02-25T14:30:00.000Z'),
          currency: 'USD',
          unitPrice: const Money(amount: 100.0, currency: 'USD'),
          quantity: const Quantity(value: 50.0, unit: Unit.pieces),
          rateStatus: RateStatus.ownRateConfirmed,
          quantityProvenance: QuantityProvenance.manual,
        );

        final dto = CostItemDto.fromEntity(entity);
        final resultEntity = dto.toEntity();

        expect(resultEntity, entity);
      });
    });

    group('malformed JSON handling', () {
      test('handles non-numeric values in calculation map', () {
        final json = CostItemTestDataMapFactory.createMaterialItemData(
          calculation: {
            'valid_number': 100.0,
            'invalid_string': 'not a number',
            'invalid_map': {'nested': 'value'},
          },
        );

        final dto = CostItemDto.fromJson(json);
        final entity = dto.toEntity();

        expect(entity.calculation, {'valid_number': 100.0});
      });

      test('handles unknown item_type by defaulting to material', () {
        final json = CostItemTestDataMapFactory.createMaterialItemData();
        json['item_type'] = 'unknown_type';

        final dto = CostItemDto.fromJson(json);
        final entity = dto.toEntity();

        expect(entity, isA<MaterialCostItem>());
        expect(entity.itemType, CostItemType.material);
      });

      test('handles unknown unit_measurement by defaulting to pieces', () {
        final json = CostItemTestDataMapFactory.createMaterialItemData();
        json['unit_measurement'] = 'unknown_unit';

        final dto = CostItemDto.fromJson(json);
        final entity = dto.toEntity() as MaterialCostItem;

        expect(entity.quantity.unit, Unit.pieces);
      });

      test('handles null unit_measurement by defaulting to pieces', () {
        final json = CostItemTestDataMapFactory.createMaterialItemData();
        json['unit_measurement'] = null;

        final dto = CostItemDto.fromJson(json);
        final entity = dto.toEntity() as MaterialCostItem;

        expect(entity.quantity.unit, Unit.pieces);
      });

      test('handles unknown labor_calc_method by defaulting to perHour', () {
        final json = CostItemTestDataMapFactory.createLaborItemData();
        json['labor_calc_method'] = 'unknown_method';

        final dto = CostItemDto.fromJson(json);
        final entity = dto.toEntity() as LaborCostItem;

        expect(entity.laborCalcMethod, LaborCalculationMethodType.perHour);
      });

      test('handles null labor_calc_method by defaulting to perHour', () {
        final json = CostItemTestDataMapFactory.createLaborItemData();
        json['labor_calc_method'] = null;

        final dto = CostItemDto.fromJson(json);
        final entity = dto.toEntity() as LaborCostItem;

        expect(entity.laborCalcMethod, LaborCalculationMethodType.perHour);
      });

      test('throws TypeError when item_total_cost is non-numeric', () {
        final json = CostItemTestDataMapFactory.createMaterialItemData();
        json['item_total_cost'] = 'not_a_number';

        expect(() => CostItemDto.fromJson(json), throwsA(isA<TypeError>()));
      });

      test('handles empty calculation map', () {
        final json = CostItemTestDataMapFactory.createMaterialItemData(
          calculation: {},
        );

        final dto = CostItemDto.fromJson(json);
        final entity = dto.toEntity();

        expect(entity.calculation, isEmpty);
      });
    });
  });
}
