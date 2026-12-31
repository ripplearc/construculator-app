import 'package:construculator/features/preview/domain/calculators/markup_charge_calculator.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
import 'package:construculator/features/preview/domain/mappers/summary_price_list_mapper.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const mapper = SummaryPriceListMapper();
  const calculator = MarkupChargeCalculator();

  const material = MarkupLine(
    id: 'material',
    category: MarkupCategory.material,
    quantity: 10,
    unitPriceCents: 10000,
    costCents: 100000,
  );
  const labor = MarkupLine(
    id: 'labor',
    category: MarkupCategory.labor,
    quantity: 2,
    unitPriceCents: 5000,
    costCents: 10000,
  );
  const equipment = MarkupLine(
    id: 'equipment',
    category: MarkupCategory.equipment,
    quantity: 1,
    unitPriceCents: 20000,
    costCents: 20000,
  );

  MarkupConfiguration percent(double value) => MarkupConfiguration(
    overallType: MarkupType.overall,
    overallValue: MarkupValue(type: MarkupValueType.percentage, value: value),
  );

  PreviewPriceList mapLines(
    List<MarkupLine> lines,
    MarkupConfiguration configuration, {
    required bool showMarkup,
  }) => mapper.map(
    charge: calculator.calculate(lines: lines, configuration: configuration),
    configuration: configuration,
    showMarkup: showMarkup,
  );

  group('markup in the prices', () {
    test('each category row carries its share of the markup', () {
      final list = mapLines(
        [material, labor, equipment],
        percent(10),
        showMarkup: false,
      );

      expect(list.rows, const [
        PreviewPriceRow(category: MarkupCategory.material, amountCents: 110000),
        PreviewPriceRow(category: MarkupCategory.labor, amountCents: 11000),
        PreviewPriceRow(category: MarkupCategory.equipment, amountCents: 22000),
      ]);
      expect(list.totalCents, 143000);
    });

    test('has no subtotal and no markup line', () {
      final list = mapLines(
        [material, labor, equipment],
        percent(10),
        showMarkup: false,
      );

      expect(list.subtotalCents, isNull);
      expect(list.markup, isNull);
    });
  });

  group('markup as its own line', () {
    test('each category row shows its cost', () {
      final list = mapLines(
        [material, labor, equipment],
        percent(10),
        showMarkup: true,
      );

      expect(list.rows, const [
        PreviewPriceRow(category: MarkupCategory.material, amountCents: 100000),
        PreviewPriceRow(category: MarkupCategory.labor, amountCents: 10000),
        PreviewPriceRow(category: MarkupCategory.equipment, amountCents: 20000),
      ]);
    });

    test('the subtotal is the cost, the markup follows and the total ends', () {
      final list = mapLines(
        [material, labor, equipment],
        percent(10),
        showMarkup: true,
      );

      expect(list.subtotalCents, 130000);
      expect(
        list.markup,
        const PreviewMarkupRow(
          ratePercent: 10,
          amountCents: 13000,
          basis: PreviewMarkupBasis.rate,
        ),
      );
      expect(list.totalCents, 143000);
    });

    test('prints no rate for a dollar amount', () {
      final list = mapLines(
        [material, labor, equipment],
        const MarkupConfiguration(
          overallType: MarkupType.overall,
          overallValue: MarkupValue(type: MarkupValueType.amount, value: 500),
        ),
        showMarkup: true,
      );

      expect(
        list.markup,
        const PreviewMarkupRow(
          ratePercent: null,
          amountCents: 50000,
          basis: PreviewMarkupBasis.amount,
        ),
      );
    });

    test(
      'a rate for the whole job has the rate basis and no category rates',
      () {
        final list = mapLines(
          [material, labor, equipment],
          percent(10),
          showMarkup: true,
        );

        expect(
          list.markup,
          isA<PreviewMarkupRow>()
              .having((row) => row.basis, 'basis', PreviewMarkupBasis.rate)
              .having((row) => row.categoryRates, 'categoryRates', isEmpty),
        );
      },
    );

    MarkupConfiguration perCategory({
      MarkupValue? material,
      MarkupValue? labor,
      MarkupValue? equipment,
    }) => MarkupConfiguration(
      overallType: MarkupType.granular,
      overallValue: const MarkupValue(
        type: MarkupValueType.percentage,
        value: 99,
      ),
      materialValue: material,
      laborValue: labor,
      equipmentValue: equipment,
    );

    MarkupValue rate(double value) =>
        MarkupValue(type: MarkupValueType.percentage, value: value);

    test('carries the rate of each category for a rate per category', () {
      final list = mapLines(
        [material, labor, equipment],
        perCategory(material: rate(10), labor: rate(20), equipment: rate(30)),
        showMarkup: true,
      );

      expect(
        list.markup,
        const PreviewMarkupRow(
          ratePercent: null,
          amountCents: 10000 + 2000 + 6000,
          basis: PreviewMarkupBasis.perCategory,
          categoryRates: [
            PreviewCategoryRate.percent(
              category: MarkupCategory.material,
              percent: 10,
            ),
            PreviewCategoryRate.percent(
              category: MarkupCategory.labor,
              percent: 20,
            ),
            PreviewCategoryRate.percent(
              category: MarkupCategory.equipment,
              percent: 30,
            ),
          ],
        ),
      );
    });

    test('a dollar rate of a category prints what the category adds', () {
      const typedCents = 10001;
      final configuration = perCategory(
        material: rate(20),
        labor: const MarkupValue(
          type: MarkupValueType.amount,
          value: typedCents / 100,
        ),
        equipment: rate(10),
      );
      final charge = calculator.calculate(
        lines: [material, labor, equipment],
        configuration: configuration,
      );
      final laborAdds = charge.categories[1].markupCents;

      final list = mapper.map(
        charge: charge,
        configuration: configuration,
        showMarkup: true,
      );

      expect(laborAdds, isNot(typedCents));
      expect(
        list.markup,
        isA<PreviewMarkupRow>()
            .having((row) => row.categoryRates, 'categoryRates', [
              const PreviewCategoryRate.percent(
                category: MarkupCategory.material,
                percent: 20,
              ),
              PreviewCategoryRate.amount(
                category: MarkupCategory.labor,
                amountCents: laborAdds,
              ),
              const PreviewCategoryRate.percent(
                category: MarkupCategory.equipment,
                percent: 10,
              ),
            ]),
      );
    });

    test('lists only the categories that have lines, in category order', () {
      final list = mapLines(
        [equipment, material],
        perCategory(material: rate(10), labor: rate(20), equipment: rate(30)),
        showMarkup: true,
      );

      expect(
        list.markup,
        isA<PreviewMarkupRow>().having(
          (row) => row.categoryRates.map((rate) => rate.category),
          'categoryRates',
          [MarkupCategory.material, MarkupCategory.equipment],
        ),
      );
    });

    test('a category with lines and no rate prints 0%', () {
      final list = mapLines(
        [material, labor],
        perCategory(material: rate(10)),
        showMarkup: true,
      );

      expect(
        list.markup,
        isA<PreviewMarkupRow>()
            .having((row) => row.categoryRates, 'categoryRates', [
              const PreviewCategoryRate.percent(
                category: MarkupCategory.material,
                percent: 10,
              ),
              const PreviewCategoryRate.percent(
                category: MarkupCategory.labor,
                percent: 0,
              ),
            ]),
      );
    });

    test('a rate per category has no single rate to print', () {
      final list = mapLines(
        [material, labor, equipment],
        perCategory(material: rate(10), labor: rate(20), equipment: rate(30)),
        showMarkup: true,
      );

      expect(
        list.markup,
        isA<PreviewMarkupRow>().having(
          (row) => row.ratePercent,
          'ratePercent',
          isNull,
        ),
      );
    });

    test('shows no subtotal and no markup line at 0%', () {
      final list = mapLines(
        [material, labor, equipment],
        percent(0),
        showMarkup: true,
      );

      expect(list.subtotalCents, isNull);
      expect(list.markup, isNull);
      expect(list.totalCents, 130000);
    });
  });

  group('categories', () {
    test('an empty category is left out', () {
      final list = mapLines(
        [material, equipment],
        percent(10),
        showMarkup: false,
      );

      expect(list.rows.map((row) => row.category), [
        MarkupCategory.material,
        MarkupCategory.equipment,
      ]);
    });

    test('an estimate with no lines has no rows and a zero total', () {
      final list = mapLines(const [], percent(10), showMarkup: true);

      expect(list.rows, isEmpty);
      expect(list.totalCents, 0);
    });
  });
}
