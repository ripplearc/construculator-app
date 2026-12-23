import 'package:construculator/features/preview/domain/entities/kept_markup_rates_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const kept = KeptMarkupRates(
    overall: PercentMarkupRate(15),
    perCategory: {MarkupCategory.material: PercentMarkupRate(20)},
  );

  group('keeping', () {
    test('replaces the Overall rate and leaves the per-category rates', () {
      final next = kept.keeping(
        const KeptMarkupRates(overall: PercentMarkupRate(18)),
      );

      expect(next.overall, const PercentMarkupRate(18));
      expect(next.perCategory, kept.perCategory);
    });

    test('keeps a dollar rate', () {
      final next = kept.keeping(
        const KeptMarkupRates(overall: AmountMarkupRate(50000)),
      );

      expect(next.overall, const AmountMarkupRate(50000));
    });

    test('does not replace the Overall rate with 0%', () {
      final next = kept.keeping(
        const KeptMarkupRates(overall: PercentMarkupRate.zero),
      );

      expect(next.overall, const PercentMarkupRate(15));
    });

    test('replaces the per-category rates and leaves the Overall rate', () {
      const applied = {
        MarkupCategory.material: PercentMarkupRate.zero,
        MarkupCategory.labor: AmountMarkupRate(20000),
      };

      final next = kept.keeping(const KeptMarkupRates(perCategory: applied));

      expect(next.overall, const PercentMarkupRate(15));
      expect(next.perCategory, applied);
    });

    test('does not replace the per-category rates with all 0%', () {
      final next = kept.keeping(
        const KeptMarkupRates(
          perCategory: {MarkupCategory.material: PercentMarkupRate.zero},
        ),
      );

      expect(next.perCategory, kept.perCategory);
    });
  });
}
