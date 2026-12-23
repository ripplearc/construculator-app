import 'package:construculator/features/preview/data/mappers/kept_markup_rates_mapper.dart';
import 'package:construculator/features/preview/domain/entities/kept_markup_rates_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('KeptMarkupRatesMapper', () {
    test('reads back what it writes', () {
      const rates = KeptMarkupRates(
        overall: PercentMarkupRate(12.5),
        perCategory: {
          MarkupCategory.material: PercentMarkupRate(20),
          MarkupCategory.labor: AmountMarkupRate(20000),
          MarkupCategory.equipment: PercentMarkupRate.zero,
        },
      );

      final read = KeptMarkupRatesMapper.fromJson(
        KeptMarkupRatesMapper.toJson(rates),
      );

      expect(read, rates);
    });

    test('writes nothing for an account that keeps nothing', () {
      expect(KeptMarkupRatesMapper.toJson(KeptMarkupRates.none), isEmpty);
    });

    test('reads a whole percentage and zero cents', () {
      final read = KeptMarkupRatesMapper.fromJson({
        'overall': {'percent': 15},
        'per_category': {
          'material': {'cents': 0},
        },
      });

      expect(read.overall, const PercentMarkupRate(15));
      expect(read.perCategory, {
        MarkupCategory.material: const AmountMarkupRate(0),
      });
    });

    test('reads a value that is not an object as nothing kept', () {
      for (final json in <Object?>[null, 'markup', 3]) {
        expect(KeptMarkupRatesMapper.fromJson(json), KeptMarkupRates.none);
      }
    });

    test('leaves out each rate it cannot read', () {
      final damaged = <Object?>[
        15,
        <String, Object?>{},
        {'percent': -1},
        {'percent': double.infinity},
        {'percent': '15'},
        {'cents': -1},
        {'cents': 1.5},
      ];

      for (final rate in damaged) {
        final read = KeptMarkupRatesMapper.fromJson({
          'overall': rate,
          'per_category': {'material': rate},
        });

        expect(read, KeptMarkupRates.none, reason: '$rate');
      }
    });

    test('keeps the Overall rate when the categories are not an object', () {
      final read = KeptMarkupRatesMapper.fromJson({
        'overall': {'percent': 0},
        'per_category': 'none',
      });

      expect(read.overall, PercentMarkupRate.zero);
      expect(read.perCategory, isEmpty);
    });
  });
}
