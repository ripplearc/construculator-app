import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/mappers/overall_chips_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

List<double?> percents(AppliedMarkup markup) =>
    OverallChipsMapper.map(markup).map((chip) => chip.percent).toList();

AppliedMarkup overall(MarkupRate? rate) =>
    AppliedMarkup(mode: MarkupMode.overall, lastOverall: rate);

void main() {
  group('chips', () {
    test('a new estimate shows six chips with 0% selected', () {
      final chips = OverallChipsMapper.map(AppliedMarkup.none);

      expect(percents(AppliedMarkup.none), [0, 10, 15, 20, null, null]);
      expect(chips.map((chip) => chip.kind), [
        OverallChipKind.percent,
        OverallChipKind.percent,
        OverallChipKind.percent,
        OverallChipKind.percent,
        OverallChipKind.amount,
        OverallChipKind.otherPercent,
      ]);
      expect(chips.map((chip) => chip.isSelected), [
        true,
        false,
        false,
        false,
        false,
        false,
      ]);
    });

    test('a preset rate selects its own chip', () {
      final chips = OverallChipsMapper.map(
        overall(const PercentMarkupRate(15)),
      );

      expect(percents(overall(const PercentMarkupRate(15))), [
        0,
        10,
        15,
        20,
        null,
        null,
      ]);
      expect(chips.map((chip) => chip.isSelected), [
        false,
        false,
        true,
        false,
        false,
        false,
      ]);
    });

    test('18% takes the place of 20% and is selected', () {
      final markup = overall(const PercentMarkupRate(18));
      final chips = OverallChipsMapper.map(markup);

      expect(percents(markup), [0, 10, 15, 18, null, null]);
      expect(chips[3].isSelected, isTrue);
      expect(chips[0].isSelected, isFalse);
    });

    test('8% takes the place of 10%', () {
      expect(percents(overall(const PercentMarkupRate(8))), [
        0,
        8,
        15,
        20,
        null,
        null,
      ]);
    });

    test('12.5% is a tie and takes the place of the higher preset, 15%', () {
      expect(percents(overall(const PercentMarkupRate(12.5))), [
        0,
        10,
        12.5,
        20,
        null,
        null,
      ]);
    });

    test('17.5% is a tie and takes the place of 20%', () {
      expect(percents(overall(const PercentMarkupRate(17.5))), [
        0,
        10,
        15,
        17.5,
        null,
        null,
      ]);
    });

    test('30% takes the place of 20%', () {
      expect(percents(overall(const PercentMarkupRate(30))), [
        0,
        10,
        15,
        30,
        null,
        null,
      ]);
    });

    test('5% takes the place of 10%, never of 0%', () {
      expect(percents(overall(const PercentMarkupRate(5))), [
        0,
        5,
        15,
        20,
        null,
        null,
      ]);
    });

    test('11% takes the place of 10% and 14% of 15%', () {
      expect(percents(overall(const PercentMarkupRate(11)))[1], 11);
      expect(percents(overall(const PercentMarkupRate(14)))[2], 14);
    });

    test('a dollar amount selects the amount chip and no percent chip', () {
      final chips = OverallChipsMapper.map(
        overall(const AmountMarkupRate(50000)),
      );

      expect(percents(overall(const AmountMarkupRate(50000))), [
        0,
        10,
        15,
        20,
        null,
        null,
      ]);
      expect(chips.map((chip) => chip.isSelected), [
        false,
        false,
        false,
        false,
        true,
        false,
      ]);
    });

    test('a zero rate selects 0% and replaces nothing', () {
      final markup = overall(const PercentMarkupRate(0));

      expect(percents(markup), [0, 10, 15, 20, null, null]);
      expect(OverallChipsMapper.map(markup)[0].isSelected, isTrue);
    });

    test('the Other % chip is never selected', () {
      expect(
        OverallChipsMapper.map(
          overall(const PercentMarkupRate(18)),
        ).last.isSelected,
        isFalse,
      );
    });

    test(
      'with Per category applied and no Overall rate no chip is selected',
      () {
        const markup = AppliedMarkup(
          mode: MarkupMode.perCategory,
          perCategory: {MarkupCategory.material: PercentMarkupRate(20)},
        );

        expect(
          OverallChipsMapper.map(markup).where((chip) => chip.isSelected),
          isEmpty,
        );
      },
    );

    test('with Per category applied no chip is selected', () {
      const markup = AppliedMarkup(
        mode: MarkupMode.perCategory,
        lastOverall: PercentMarkupRate(15),
        perCategory: {MarkupCategory.material: PercentMarkupRate(20)},
      );

      expect(
        OverallChipsMapper.map(markup).where((chip) => chip.isSelected),
        isEmpty,
      );
      expect(percents(markup), [0, 10, 15, 20, null, null]);
    });
  });

  group('the kept rate', () {
    List<double?> percentsKeeping(AppliedMarkup markup, MarkupRate kept) =>
        OverallChipsMapper.map(
          markup,
          kept: kept,
        ).map((chip) => chip.percent).toList();

    test('takes the place of the nearest preset on a new estimate', () {
      final chips = OverallChipsMapper.map(
        AppliedMarkup.none,
        kept: const PercentMarkupRate(18),
      );

      expect(chips.map((chip) => chip.percent), [0, 10, 15, 18, null, null]);
      expect(chips.first.isSelected, isTrue);
      expect(chips[3].isSelected, isFalse);
    });

    test('gives way to the estimate rate that is not a preset', () {
      final chips = percentsKeeping(
        overall(const PercentMarkupRate(12)),
        const PercentMarkupRate(18),
      );

      expect(chips, [0, 12, 15, 20, null, null]);
    });

    test('never takes the place of the estimate preset rate', () {
      final chips = percentsKeeping(
        overall(const PercentMarkupRate(20)),
        const PercentMarkupRate(18),
      );

      expect(chips, [0, 10, 15, 20, null, null]);
    });

    test('shows beside an estimate preset it does not replace', () {
      final chips = percentsKeeping(
        overall(const PercentMarkupRate(10)),
        const PercentMarkupRate(18),
      );

      expect(chips, [0, 10, 15, 18, null, null]);
    });

    test('a dollar rate or 0% takes no chip and selects nothing', () {
      for (final kept in const <MarkupRate>[
        AmountMarkupRate(50000),
        PercentMarkupRate.zero,
      ]) {
        final chips = OverallChipsMapper.map(AppliedMarkup.none, kept: kept);

        expect(chips.map((chip) => chip.percent), [0, 10, 15, 20, null, null]);
        expect(chips[4].isSelected, isFalse);
      }
    });
  });
}
