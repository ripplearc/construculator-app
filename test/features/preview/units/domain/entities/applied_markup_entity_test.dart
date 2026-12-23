import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/kept_markup_rates_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a new estimate has no markup', () {
    expect(AppliedMarkup.none.isNone, isTrue);
    expect(AppliedMarkup.none.overallRateInUse, isNull);
  });

  test('an Overall rate of 0% counts as none', () {
    const markup = AppliedMarkup(
      mode: MarkupMode.overall,
      lastOverall: PercentMarkupRate.zero,
    );
    expect(markup.isNone, isTrue);
    expect(markup.overallRateInUse, isNull);
  });

  test('an Overall rate of 15% is in use', () {
    const markup = AppliedMarkup(
      mode: MarkupMode.overall,
      lastOverall: PercentMarkupRate(15),
    );
    expect(markup.isNone, isFalse);
    expect(markup.overallRateInUse, const PercentMarkupRate(15));
  });

  test('an Overall amount of zero counts as none', () {
    const markup = AppliedMarkup(
      mode: MarkupMode.overall,
      lastOverall: AmountMarkupRate(0),
    );
    expect(markup.isNone, isTrue);
  });

  test('Per category with every row at zero is none', () {
    const markup = AppliedMarkup(
      mode: MarkupMode.perCategory,
      perCategory: {
        MarkupCategory.material: PercentMarkupRate.zero,
        MarkupCategory.labor: AmountMarkupRate(0),
      },
    );
    expect(markup.hasSavedPerCategory, isFalse);
    expect(markup.isNone, isTrue);
  });

  test('Per category with one row above zero is saved', () {
    const markup = AppliedMarkup(
      mode: MarkupMode.perCategory,
      perCategory: {
        MarkupCategory.material: PercentMarkupRate.zero,
        MarkupCategory.labor: AmountMarkupRate(20000),
      },
    );
    expect(markup.hasSavedPerCategory, isTrue);
    expect(markup.isNone, isFalse);
  });

  test('Overall mode ignores held per-category rates when judging none', () {
    const markup = AppliedMarkup(
      mode: MarkupMode.overall,
      perCategory: {MarkupCategory.material: PercentMarkupRate(20)},
    );
    expect(markup.isNone, isTrue);
    expect(markup.hasSavedPerCategory, isTrue);
  });

  test('copyWith changes only the given fields', () {
    const markup = AppliedMarkup(
      mode: MarkupMode.overall,
      lastOverall: PercentMarkupRate(15),
      perCategory: {MarkupCategory.labor: AmountMarkupRate(20000)},
    );
    final changed = markup.copyWith(mode: MarkupMode.perCategory);
    expect(changed.mode, MarkupMode.perCategory);
    expect(changed.lastOverall, markup.lastOverall);
    expect(changed.perCategory, markup.perCategory);
  });

  group('rowRateOf', () {
    test('a row starts from its saved per-category rate', () {
      const markup = AppliedMarkup(
        mode: MarkupMode.perCategory,
        lastOverall: PercentMarkupRate(10),
        perCategory: {
          MarkupCategory.material: PercentMarkupRate(20),
          MarkupCategory.labor: AmountMarkupRate(5000),
        },
      );

      expect(
        markup.rowRateOf(MarkupCategory.material),
        const PercentMarkupRate(20),
      );
      expect(
        markup.rowRateOf(MarkupCategory.labor),
        const AmountMarkupRate(5000),
      );
      expect(
        markup.rowRateOf(MarkupCategory.equipment),
        PercentMarkupRate.zero,
      );
    });

    test('with no saved per-category rate, every row starts from the Overall '
        'percentage', () {
      const markup = AppliedMarkup(
        mode: MarkupMode.overall,
        lastOverall: PercentMarkupRate(15),
      );

      for (final category in MarkupCategory.values) {
        expect(markup.rowRateOf(category), const PercentMarkupRate(15));
      }
    });

    test('a dollar Overall amount is not copied into the rows. They start at '
        '0%', () {
      const markup = AppliedMarkup(
        mode: MarkupMode.overall,
        lastOverall: AmountMarkupRate(50000),
      );

      for (final category in MarkupCategory.values) {
        expect(markup.rowRateOf(category), PercentMarkupRate.zero);
      }
    });

    test('when every per-category rate is zero, a row starts from the Overall '
        'percentage', () {
      const markup = AppliedMarkup(
        mode: MarkupMode.perCategory,
        lastOverall: PercentMarkupRate(12),
        perCategory: {
          MarkupCategory.material: PercentMarkupRate.zero,
          MarkupCategory.labor: AmountMarkupRate(0),
        },
      );

      expect(
        markup.rowRateOf(MarkupCategory.material),
        const PercentMarkupRate(12),
      );
    });
  });

  group('categoriesChangedBy', () {
    const before = AppliedMarkup(
      mode: MarkupMode.perCategory,
      lastOverall: PercentMarkupRate(10),
      perCategory: {
        MarkupCategory.material: PercentMarkupRate(20),
        MarkupCategory.labor: PercentMarkupRate(30),
        MarkupCategory.equipment: PercentMarkupRate(40),
      },
    );

    test('lists only the rows whose rate changed', () {
      final after = before.copyWith(
        perCategory: const {
          MarkupCategory.material: PercentMarkupRate(20),
          MarkupCategory.labor: PercentMarkupRate(35),
          MarkupCategory.equipment: AmountMarkupRate(4000),
        },
      );

      expect(before.categoriesChangedBy(after), [
        MarkupCategory.labor,
        MarkupCategory.equipment,
      ]);
    });

    test('ignores a category the new markup leaves out', () {
      final after = before.copyWith(
        perCategory: const {MarkupCategory.labor: PercentMarkupRate(35)},
      );

      expect(before.categoriesChangedBy(after), [MarkupCategory.labor]);
    });

    test('lists nothing when no row changed', () {
      expect(before.categoriesChangedBy(before), isEmpty);
    });
  });

  group('rates the account keeps', () {
    const kept = {MarkupCategory.material: PercentMarkupRate(20)};

    test('a row with no rate on the estimate starts from the kept rate', () {
      final rate = AppliedMarkup.none.rowRateOf(
        MarkupCategory.material,
        kept: kept,
      );

      expect(rate, const PercentMarkupRate(20));
    });

    test('a row with nothing kept starts from 0%', () {
      final rate = AppliedMarkup.none.rowRateOf(
        MarkupCategory.labor,
        kept: kept,
      );

      expect(rate, PercentMarkupRate.zero);
    });

    test('the estimate Overall percentage wins over the kept rate', () {
      const markup = AppliedMarkup(
        mode: MarkupMode.overall,
        lastOverall: PercentMarkupRate(15),
      );

      expect(
        markup.rowRateOf(MarkupCategory.material, kept: kept),
        const PercentMarkupRate(15),
      );
    });

    test('a dollar Overall amount is not copied, so the kept rate is', () {
      const markup = AppliedMarkup(
        mode: MarkupMode.overall,
        lastOverall: AmountMarkupRate(50000),
      );

      expect(
        markup.rowRateOf(MarkupCategory.material, kept: kept),
        const PercentMarkupRate(20),
      );
    });

    test('rows left at the kept rate are not changed rows', () {
      const after = AppliedMarkup(
        mode: MarkupMode.perCategory,
        perCategory: kept,
      );

      expect(
        AppliedMarkup.none.categoriesChangedBy(after, kept: kept),
        isEmpty,
      );
    });

    test('the applied rates are those of the applied tab only', () {
      const overall = AppliedMarkup(
        mode: MarkupMode.overall,
        lastOverall: PercentMarkupRate(15),
        perCategory: kept,
      );
      final perCategory = overall.copyWith(mode: MarkupMode.perCategory);

      expect(
        overall.appliedRates,
        const KeptMarkupRates(overall: PercentMarkupRate(15)),
      );
      expect(
        perCategory.appliedRates,
        const KeptMarkupRates(perCategory: kept),
      );
    });
  });
}
