import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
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
}
