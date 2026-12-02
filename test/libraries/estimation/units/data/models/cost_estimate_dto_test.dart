import 'package:construculator/libraries/estimation/data/models/cost_estimate_dto.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/lock_status_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/estimation_test_data_map_factory.dart';

void main() {
  const jsonWithNulls = {
    'id': '123',
    'project_id': 'p1',
    'estimate_name': 'Test Estimate',
    'estimate_description': null,
    'creator_user_id': 'user1',
    'markup_type': null,
    'overall_markup_value_type': null,
    'overall_markup_value': null,
    'material_markup_value_type': null,
    'material_markup_value': null,
    'labor_markup_value_type': null,
    'labor_markup_value': null,
    'equipment_markup_value_type': null,
    'equipment_markup_value': null,
    'total_cost': null,
    'is_locked': false,
    'locked_by_user_id': null,
    'locked_at': null,
    'created_at': '2025-09-19T10:00:00Z',
    'updated_at': '2025-09-20T10:00:00Z',
  };

  group('CostEstimateDto', () {
    test('fromJson should parse all fields correctly', () {
      final sampleData = EstimationTestDataMapFactory.createFakeEstimationData(
        isLocked: true,
        lockedByUserId: 'locking-user',
        lockedAt: '2025-01-01T10:00:00.000Z',
      );
      final dto = CostEstimateDto.fromJson(sampleData);

      const expected = CostEstimateDto(
        id: estimateIdDefault,
        projectId: testProjectId,
        estimateName: estimateNameDefault,
        estimateDescription: estimateDescDefault,
        creatorUserId: userIdDefault,
        markupType: markupTypeOverall,
        overallMarkupValueType: markupValueTypePercentage,
        overallMarkupValue: overallMarkupDefault,
        materialMarkupValueType: markupValueTypePercentage,
        materialMarkupValue: materialMarkupDefault,
        laborMarkupValueType: markupValueTypePercentage,
        laborMarkupValue: laborMarkupDefault,
        equipmentMarkupValueType: markupValueTypePercentage,
        equipmentMarkupValue: equipmentMarkupDefault,
        totalCost: totalCostDefault,
        isLocked: true,
        lockedByUserID: 'locking-user',
        lockedAt: '2025-01-01T10:00:00.000Z',
        createdAt: timestampDefault,
        updatedAt: timestampDefault,
      );

      expect(dto, equals(expected));
    });

    test('toJson should output the same map as input with out the id', () {
      final sampleData =
          EstimationTestDataMapFactory.createFakeEstimationData();
      final dto = CostEstimateDto.fromJson(sampleData);
      final json = dto.toJson();

      expect(json, equals(sampleData..remove('id')));
    });

    test(
      'toDomain should map all fields and types correctly (nullable granular parts)',
      () {
        final sampleData =
            EstimationTestDataMapFactory.createFakeEstimationData(
              isLocked: true,
              lockedByUserId: 'locking-user',
              lockedAt: '2025-01-01T10:00:00.000Z',
            );
        final dto = CostEstimateDto.fromJson(sampleData);
        final domain = dto.toDomain();

        final expected = CostEstimate(
          id: dto.id,
          projectId: dto.projectId,
          estimateName: dto.estimateName,
          estimateDescription: dto.estimateDescription,
          creatorUserId: dto.creatorUserId,
          markupConfiguration: MarkupConfiguration(
            overallType: MarkupType.overall,
            overallValue: const MarkupValue(
              type: MarkupValueType.percentage,
              value: overallMarkupDefault,
            ),
            materialValue: const MarkupValue(
              type: MarkupValueType.percentage,
              value: materialMarkupDefault,
            ),
            laborValue: const MarkupValue(
              type: MarkupValueType.percentage,
              value: laborMarkupDefault,
            ),
            equipmentValue: const MarkupValue(
              type: MarkupValueType.percentage,
              value: equipmentMarkupDefault,
            ),
          ),
          totalCost: dto.totalCost,
          lockStatus: LockedStatus(
            'locking-user',
            DateTime.parse('2025-01-01T10:00:00.000Z'),
          ),
          createdAt: DateTime.parse(timestampDefault),
          updatedAt: DateTime.parse(timestampDefault),
        );

        expect(domain, equals(expected));
      },
    );

    test(
      'toDomain should create CostEstimate with UnlockedStatus when isLocked is false',
      () {
        final unlockedJson = Map<String, dynamic>.from(
          EstimationTestDataMapFactory.createFakeEstimationData(),
        )..['is_locked'] = false;

        final dto = CostEstimateDto.fromJson(unlockedJson);
        final domain = dto.toDomain();

        expect(domain.lockStatus.isLocked, false);
        expect(domain.lockStatus, isA<UnlockedStatus>());
        expect(domain.lockStatus, equals(UnlockedStatus()));
        expect(domain.lockStatus.isLockedBy('any-user'), isFalse);
      },
    );

    test('two CostEstimateDto instances from identical data are equal', () {
      final data = EstimationTestDataMapFactory.createFakeEstimationData();

      expect(
        CostEstimateDto.fromJson(data),
        equals(CostEstimateDto.fromJson(data)),
      );
    });

    test('toDomain maps markup type: overall', () {
      final data = EstimationTestDataMapFactory.createFakeEstimationData(
        markupType: 'overall',
      );
      final domain = CostEstimateDto.fromJson(data).toDomain();
      expect(domain.markupConfiguration.overallType, MarkupType.overall);
    });

    test('toDomain maps markup type: granular', () {
      final data = EstimationTestDataMapFactory.createFakeEstimationData(
        markupType: 'granular',
      );
      final domain = CostEstimateDto.fromJson(data).toDomain();
      expect(domain.markupConfiguration.overallType, MarkupType.granular);
    });

    test('toDomain maps overall markup value type: percentage', () {
      final data = EstimationTestDataMapFactory.createFakeEstimationData(
        overallMarkupValueType: 'percentage',
      );
      final domain = CostEstimateDto.fromJson(data).toDomain();
      expect(
        domain.markupConfiguration.overallValue.type,
        MarkupValueType.percentage,
      );
    });

    test('toDomain maps overall markup value type: amount', () {
      final data = EstimationTestDataMapFactory.createFakeEstimationData(
        overallMarkupValueType: 'amount',
      );
      final domain = CostEstimateDto.fromJson(data).toDomain();
      expect(
        domain.markupConfiguration.overallValue.type,
        MarkupValueType.amount,
      );
    });

    test('toDomain throws ArgumentError for unknown markup type', () {
      final data = EstimationTestDataMapFactory.createFakeEstimationData(
        markupType: 'unknown-type',
      );
      expect(
        () => CostEstimateDto.fromJson(data).toDomain(),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('toDomain throws ArgumentError for unknown markup value type', () {
      final data = EstimationTestDataMapFactory.createFakeEstimationData(
        overallMarkupValueType: 'unknown-value',
      );
      expect(
        () => CostEstimateDto.fromJson(data).toDomain(),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('fromJson should handle null numeric fields gracefully', () {
      final dto = CostEstimateDto.fromJson(jsonWithNulls);

      const expected = CostEstimateDto(
        id: '123',
        projectId: 'p1',
        estimateName: 'Test Estimate',
        estimateDescription: null,
        creatorUserId: 'user1',
        markupType: null,
        overallMarkupValueType: null,
        overallMarkupValue: null,
        materialMarkupValueType: null,
        materialMarkupValue: null,
        laborMarkupValueType: null,
        laborMarkupValue: null,
        equipmentMarkupValueType: null,
        equipmentMarkupValue: null,
        totalCost: null,
        isLocked: false,
        lockedByUserID: null,
        lockedAt: null,
        createdAt: '2025-09-19T10:00:00Z',
        updatedAt: '2025-09-20T10:00:00Z',
      );

      expect(dto, equals(expected));
    });

    test('toDomain should handle null fields with default values', () {
      final dto = CostEstimateDto.fromJson(jsonWithNulls);
      final domain = dto.toDomain();

      final expected = CostEstimate(
        id: '123',
        projectId: 'p1',
        estimateName: 'Test Estimate',
        estimateDescription: null,
        creatorUserId: 'user1',
        markupConfiguration: const MarkupConfiguration(
          overallType: MarkupType.overall,
          overallValue: MarkupValue(
            type: MarkupValueType.percentage,
            value: 0.0,
          ),
        ),
        totalCost: 0.0,
        lockStatus: const UnlockedStatus(),
        createdAt: DateTime.parse('2025-09-19T10:00:00Z'),
        updatedAt: DateTime.parse('2025-09-20T10:00:00Z'),
      );

      expect(domain, equals(expected));
    });

    test('fromDomain should convert domain entity to DTO correctly', () {
      final sampleData = EstimationTestDataMapFactory.createFakeEstimationData(
        isLocked: true,
        lockedByUserId: 'locking-user',
        lockedAt: '2025-01-01T10:00:00.000Z',
      );
      final originalDto = CostEstimateDto.fromJson(sampleData);
      final domain = originalDto.toDomain();

      final convertedDto = CostEstimateDto.fromDomain(domain);

      expect(convertedDto, equals(originalDto));
    });

    test('fromDomain should map MarkupType.granular correctly', () {
      final sampleData = EstimationTestDataMapFactory.createFakeEstimationData(
        markupType: 'granular',
      );
      final originalDto = CostEstimateDto.fromJson(sampleData);
      final domain = originalDto.toDomain();

      final convertedDto = CostEstimateDto.fromDomain(domain);

      expect(convertedDto.markupType, equals('granular'));
      expect(domain.markupConfiguration.overallType, MarkupType.granular);
    });

    test('fromDomain should map MarkupValueType.amount correctly', () {
      final sampleData = EstimationTestDataMapFactory.createFakeEstimationData(
        overallMarkupValueType: 'amount',
        materialMarkupValueType: 'amount',
        laborMarkupValueType: 'amount',
        equipmentMarkupValueType: 'amount',
        isLocked: true,
        lockedByUserId: 'locking-user',
        lockedAt: '2025-01-01T10:00:00.000Z',
      );
      final originalDto = CostEstimateDto.fromJson(sampleData);
      final domain = originalDto.toDomain();

      final convertedDto = CostEstimateDto.fromDomain(domain);

      expect(convertedDto, equals(originalDto));
    });

    group('fromRow (SQLite encoding)', () {
      Map<String, dynamic> sqliteRow({int isLocked = 0}) {
        return Map<String, dynamic>.from(
            EstimationTestDataMapFactory.createFakeEstimationData(),
          )
          ..['is_locked'] = isLocked
          ..['show_markup'] = 0;
      }

      test('decodes is_locked integer 1 to a true bool', () {
        final dto = CostEstimateDto.fromRow(sqliteRow(isLocked: 1));

        expect(dto.isLocked, isTrue);
      });

      test('decodes is_locked integer 0 to a false bool', () {
        final dto = CostEstimateDto.fromRow(sqliteRow(isLocked: 0));

        expect(dto.isLocked, isFalse);
      });

      test('throws when is_locked is missing', () {
        final row = Map<String, dynamic>.from(
          EstimationTestDataMapFactory.createFakeEstimationData(),
        )..remove('is_locked');

        expect(() => CostEstimateDto.fromRow(row), throwsA(isA<TypeError>()));
      });

      test('maps the remaining columns identically to fromJson', () {
        final row = sqliteRow(isLocked: 1);

        final expected = CostEstimateDto.fromJson({
          ...row,
          'is_locked': true,
          'show_markup': false,
        });

        expect(CostEstimateDto.fromRow(row), equals(expected));
      });

      test('decodes show_markup integer 1 to a true bool', () {
        final row = sqliteRow()..['show_markup'] = 1;

        expect(CostEstimateDto.fromRow(row).showMarkup, isTrue);
      });

      test('decodes show_markup integer 0 to a false bool', () {
        final row = sqliteRow()..['show_markup'] = 0;

        expect(CostEstimateDto.fromRow(row).showMarkup, isFalse);
      });

      test('reads a row with no show_markup yet as off', () {
        final row = sqliteRow()..['show_markup'] = null;

        expect(CostEstimateDto.fromRow(row).showMarkup, isFalse);
      });
    });

    group('detail level and show markup', () {
      CostEstimateDto dtoWith({String? detailLevel, bool showMarkup = false}) =>
          CostEstimateDto.fromJson(
            EstimationTestDataMapFactory.createFakeEstimationData(
              detailLevel: detailLevel,
              showMarkup: showMarkup,
            ),
          );

      test('fromJson reads the level and the switch', () {
        final dto = dtoWith(detailLevel: 'quantities', showMarkup: true);

        expect(dto.detailLevel, 'quantities');
        expect(dto.showMarkup, isTrue);
      });

      test('fromJson reads a missing level as no saved level', () {
        final dto = CostEstimateDto.fromJson(jsonWithNulls);

        expect(dto.detailLevel, isNull);
        expect(dto.showMarkup, isFalse);
      });

      test('toJson writes the level and the switch', () {
        final json = dtoWith(detailLevel: 'summary', showMarkup: true).toJson();

        expect(json['detail_level'], 'summary');
        expect(json['show_markup'], isTrue);
      });

      test('toDomain maps every detail level', () {
        expect(
          dtoWith(detailLevel: 'detailed').toDomain().detailLevel,
          EstimateDetailLevel.detailed,
        );
        expect(
          dtoWith(detailLevel: 'summary').toDomain().detailLevel,
          EstimateDetailLevel.summary,
        );
        expect(
          dtoWith(detailLevel: 'quantities').toDomain().detailLevel,
          EstimateDetailLevel.quantities,
        );
      });

      test('toDomain keeps no saved level as null', () {
        expect(dtoWith().toDomain().detailLevel, isNull);
      });

      test('toDomain maps the switch', () {
        expect(dtoWith(showMarkup: true).toDomain().showMarkup, isTrue);
        expect(dtoWith(showMarkup: false).toDomain().showMarkup, isFalse);
      });

      test('toDomain reads an unknown detail level as no saved level', () {
        expect(
          dtoWith(detailLevel: 'everything').toDomain().detailLevel,
          isNull,
        );
      });

      test('fromDomain keeps every detail level and the switch', () {
        for (final level in EstimateDetailLevel.values) {
          final estimate = CostEstimate.defaultEstimate(
            detailLevel: level,
            showMarkup: true,
          );

          final dto = CostEstimateDto.fromDomain(estimate);

          expect(dto.toDomain().detailLevel, level);
          expect(dto.showMarkup, isTrue);
        }
      });

      test('fromDomain writes the level as the server spells it', () {
        String? spelled(EstimateDetailLevel? level) =>
            CostEstimateDto.fromDomain(
              CostEstimate.defaultEstimate(detailLevel: level),
            ).detailLevel;

        expect(spelled(EstimateDetailLevel.detailed), 'detailed');
        expect(spelled(EstimateDetailLevel.summary), 'summary');
        expect(spelled(EstimateDetailLevel.quantities), 'quantities');
        expect(spelled(null), isNull);
      });

      test('markupColumns names every markup column with its value', () {
        const markup = MarkupConfiguration(
          overallType: MarkupType.granular,
          overallValue: MarkupValue(type: MarkupValueType.amount, value: 500),
          materialValue: MarkupValue(
            type: MarkupValueType.percentage,
            value: 20,
          ),
          laborValue: MarkupValue(type: MarkupValueType.amount, value: 200),
          equipmentValue: MarkupValue(
            type: MarkupValueType.percentage,
            value: 10,
          ),
        );

        expect(CostEstimateDto.markupColumns(markup), {
          'markup_type': 'granular',
          'overall_markup_value_type': 'amount',
          'overall_markup_value': 500.0,
          'material_markup_value_type': 'percentage',
          'material_markup_value': 20.0,
          'labor_markup_value_type': 'amount',
          'labor_markup_value': 200.0,
          'equipment_markup_value_type': 'percentage',
          'equipment_markup_value': 10.0,
        });
      });

      test('markupColumns leaves a missing granular part null', () {
        const markup = MarkupConfiguration(
          overallType: MarkupType.overall,
          overallValue: MarkupValue(
            type: MarkupValueType.percentage,
            value: 15,
          ),
        );

        expect(CostEstimateDto.markupColumns(markup), {
          'markup_type': 'overall',
          'overall_markup_value_type': 'percentage',
          'overall_markup_value': 15.0,
          'material_markup_value_type': null,
          'material_markup_value': null,
          'labor_markup_value_type': null,
          'labor_markup_value': null,
          'equipment_markup_value_type': null,
          'equipment_markup_value': null,
        });
      });

      test('dtos that differ only in level or switch are not equal', () {
        expect(dtoWith(detailLevel: 'summary'), isNot(dtoWith()));
        expect(dtoWith(showMarkup: true), isNot(dtoWith()));
      });
    });
  });
}
