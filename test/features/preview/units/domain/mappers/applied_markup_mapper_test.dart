import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/mappers/applied_markup_mapper.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('fromConfiguration', () {
    test('an overall percentage reads as Overall mode', () {
      const configuration = MarkupConfiguration(
        overallType: MarkupType.overall,
        overallValue: MarkupValue(type: MarkupValueType.percentage, value: 15),
      );

      final markup = AppliedMarkupMapper.fromConfiguration(configuration);

      expect(markup.mode, MarkupMode.overall);
      expect(markup.lastOverall, const PercentMarkupRate(15));
      expect(markup.perCategory, isEmpty);
    });

    test('an overall amount in dollars reads as cents', () {
      const configuration = MarkupConfiguration(
        overallType: MarkupType.overall,
        overallValue: MarkupValue(type: MarkupValueType.amount, value: 500.25),
      );

      expect(
        AppliedMarkupMapper.fromConfiguration(configuration).lastOverall,
        const AmountMarkupRate(50025),
      );
    });

    test('a dollar value with float noise rounds to the cent', () {
      const configuration = MarkupConfiguration(
        overallType: MarkupType.overall,
        overallValue: MarkupValue(type: MarkupValueType.amount, value: 0.29),
      );

      expect(
        AppliedMarkupMapper.fromConfiguration(configuration).lastOverall,
        const AmountMarkupRate(29),
      );
    });

    test('granular with every rate at zero reads as Overall', () {
      const configuration = MarkupConfiguration(
        overallType: MarkupType.granular,
        overallValue: MarkupValue(type: MarkupValueType.percentage, value: 12),
        materialValueType: MarkupType.granular,
        materialValue: MarkupValue(type: MarkupValueType.percentage, value: 0),
        laborValueType: MarkupType.granular,
        laborValue: MarkupValue(type: MarkupValueType.amount, value: 0),
      );

      final markup = AppliedMarkupMapper.fromConfiguration(configuration);

      expect(markup.mode, MarkupMode.overall);
      expect(markup.lastOverall, PercentMarkupRate.zero);
      expect(markup.isNone, isTrue);
    });

    test('granular with no per-category rate at all reads as Overall', () {
      const configuration = MarkupConfiguration(
        overallType: MarkupType.granular,
        overallValue: MarkupValue(type: MarkupValueType.percentage, value: 0),
      );

      expect(
        AppliedMarkupMapper.fromConfiguration(configuration).mode,
        MarkupMode.overall,
      );
    });

    test('granular reads as Per category and keeps the Overall rate', () {
      const configuration = MarkupConfiguration(
        overallType: MarkupType.granular,
        overallValue: MarkupValue(type: MarkupValueType.percentage, value: 15),
        materialValueType: MarkupType.granular,
        materialValue: MarkupValue(type: MarkupValueType.percentage, value: 20),
        laborValueType: MarkupType.granular,
        laborValue: MarkupValue(type: MarkupValueType.amount, value: 200),
      );

      final markup = AppliedMarkupMapper.fromConfiguration(configuration);

      expect(markup.mode, MarkupMode.perCategory);
      expect(markup.lastOverall, const PercentMarkupRate(15));
      expect(markup.perCategory, {
        MarkupCategory.material: const PercentMarkupRate(20),
        MarkupCategory.labor: const AmountMarkupRate(20000),
      });
    });

    test('a category with no value is left out', () {
      const configuration = MarkupConfiguration(
        overallType: MarkupType.granular,
        overallValue: MarkupValue(type: MarkupValueType.percentage, value: 0),
        equipmentValueType: MarkupType.granular,
        equipmentValue: MarkupValue(
          type: MarkupValueType.percentage,
          value: 10,
        ),
      );

      expect(
        AppliedMarkupMapper.fromConfiguration(configuration).perCategory.keys,
        [MarkupCategory.equipment],
      );
    });
  });

  group('bad stored values', () {
    for (final bad in [double.nan, double.infinity, -5.0]) {
      test('$bad reads as 0%', () {
        final configuration = MarkupConfiguration(
          overallType: MarkupType.overall,
          overallValue: MarkupValue(type: MarkupValueType.amount, value: bad),
        );

        expect(
          AppliedMarkupMapper.fromConfiguration(configuration).lastOverall,
          PercentMarkupRate.zero,
        );
      });
    }
  });

  test('a stored 0 dollars stays a dollar rate', () {
    const configuration = MarkupConfiguration(
      overallType: MarkupType.overall,
      overallValue: MarkupValue(type: MarkupValueType.amount, value: 0),
    );

    expect(
      AppliedMarkupMapper.fromConfiguration(configuration).lastOverall,
      const AmountMarkupRate(0),
    );
  });

  group('toConfiguration', () {
    test('no markup saves Overall at 0%', () {
      final configuration = AppliedMarkupMapper.toConfiguration(
        AppliedMarkup.none,
      );

      expect(configuration.overallType, MarkupType.overall);
      expect(
        configuration.overallValue,
        const MarkupValue(type: MarkupValueType.percentage, value: 0),
      );
      expect(configuration.materialValue, isNull);
      expect(configuration.laborValue, isNull);
      expect(configuration.equipmentValue, isNull);
    });

    test('Per category saves granular with the Overall rate kept', () {
      const markup = AppliedMarkup(
        mode: MarkupMode.perCategory,
        lastOverall: PercentMarkupRate(15),
        perCategory: {
          MarkupCategory.material: PercentMarkupRate(20),
          MarkupCategory.labor: AmountMarkupRate(20000),
        },
      );

      final configuration = AppliedMarkupMapper.toConfiguration(markup);

      expect(configuration.overallType, MarkupType.granular);
      expect(
        configuration.overallValue,
        const MarkupValue(type: MarkupValueType.percentage, value: 15),
      );
      expect(
        configuration.materialValue,
        const MarkupValue(type: MarkupValueType.percentage, value: 20),
      );
      expect(
        configuration.laborValue,
        const MarkupValue(type: MarkupValueType.amount, value: 200),
      );
      expect(configuration.equipmentValue, isNull);
      expect(configuration.materialValueType, MarkupType.granular);
      expect(configuration.equipmentValueType, isNull);
    });

    test('Overall keeps the held per-category rates', () {
      const markup = AppliedMarkup(
        mode: MarkupMode.overall,
        lastOverall: AmountMarkupRate(50000),
        perCategory: {MarkupCategory.equipment: PercentMarkupRate(10)},
      );

      final configuration = AppliedMarkupMapper.toConfiguration(markup);

      expect(configuration.overallType, MarkupType.overall);
      expect(
        configuration.overallValue,
        const MarkupValue(type: MarkupValueType.amount, value: 500),
      );
      expect(
        configuration.equipmentValue,
        const MarkupValue(type: MarkupValueType.percentage, value: 10),
      );
    });

    test('saving then reading gives the same markup back', () {
      const markup = AppliedMarkup(
        mode: MarkupMode.perCategory,
        lastOverall: AmountMarkupRate(50025),
        perCategory: {
          MarkupCategory.material: PercentMarkupRate(12.5),
          MarkupCategory.equipment: AmountMarkupRate(19998),
        },
      );

      expect(
        AppliedMarkupMapper.fromConfiguration(
          AppliedMarkupMapper.toConfiguration(markup),
        ),
        markup,
      );
    });
  });
}
