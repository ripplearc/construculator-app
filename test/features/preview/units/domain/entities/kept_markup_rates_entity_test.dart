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

    test('replaces the rate of each category that adds something', () {
      const applied = {
        MarkupCategory.material: PercentMarkupRate(12),
        MarkupCategory.labor: AmountMarkupRate(20000),
      };

      final next = kept.keeping(const KeptMarkupRates(perCategory: applied));

      expect(next.overall, const PercentMarkupRate(15));
      expect(next.perCategory, {...kept.perCategory, ...applied});
    });

    test('keeps the categories the applied rates leave out', () {
      const account = KeptMarkupRates(
        perCategory: {
          MarkupCategory.material: PercentMarkupRate(10),
          MarkupCategory.labor: PercentMarkupRate(20),
          MarkupCategory.equipment: PercentMarkupRate(5),
        },
      );

      final next = account.keeping(
        const KeptMarkupRates(
          perCategory: {MarkupCategory.material: PercentMarkupRate(12)},
        ),
      );

      expect(next.perCategory, {
        MarkupCategory.material: const PercentMarkupRate(12),
        MarkupCategory.labor: const PercentMarkupRate(20),
        MarkupCategory.equipment: const PercentMarkupRate(5),
      });
    });

    test('keeps the rate of a category applied at 0%', () {
      const account = KeptMarkupRates(
        perCategory: {MarkupCategory.material: PercentMarkupRate(10)},
      );

      final next = account.keeping(
        const KeptMarkupRates(
          perCategory: {
            MarkupCategory.material: PercentMarkupRate.zero,
            MarkupCategory.labor: PercentMarkupRate(5),
          },
        ),
      );

      expect(next.perCategory, {
        MarkupCategory.material: const PercentMarkupRate(10),
        MarkupCategory.labor: const PercentMarkupRate(5),
      });
    });
  });
}
