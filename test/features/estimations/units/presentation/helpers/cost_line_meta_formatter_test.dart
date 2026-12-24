import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/presentation/helpers/cost_line_meta_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/cost_line_test_items.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  String? metaText(CostItem item, AppLocalizations l10n) =>
      CostLineMetaFormatter.format(item, l10n)?.text;

  group('equipment', () {
    test('writes days, the daily rate and a priced delivery fee', () {
      expect(
        metaText(equipmentLine(), l10n),
        r'4 days · $145.00/day + $85.00 delivery',
      );
    });

    test('puts no delivery on the row when there is no fee', () {
      expect(
        metaText(equipmentLine(deliveryFee: null), l10n),
        r'4 days · $145.00/day',
      );
    });

    test('says 1 day, not 1 days', () {
      expect(
        metaText(equipmentLine(duration: 1, deliveryFee: null), l10n),
        r'1 day · $145.00/day',
      );
    });

    test('says 1 day when the duration rounds to one', () {
      expect(
        metaText(equipmentLine(duration: 1.0004, deliveryFee: null), l10n),
        r'1 day · $145.00/day',
      );
    });

    test('shows days with two decimals at most, like hours', () {
      expect(
        metaText(equipmentLine(duration: 2.333, deliveryFee: null), l10n),
        r'2.33 days · $145.00/day',
      );
    });

    test('keeps a fractional number of days', () {
      expect(
        metaText(equipmentLine(duration: 2.5, deliveryFee: null), l10n),
        r'2.5 days · $145.00/day',
      );
    });

    test('shows a zero delivery fee as zero dollars', () {
      expect(
        metaText(equipmentLine(deliveryFee: const Money(amount: 0)), l10n),
        r'4 days · $145.00/day + $0.00 delivery',
      );
    });

    test('shows a job line as the amount and the fee, never a quantity', () {
      expect(
        metaText(
          equipmentLine(
            method: EquipmentPricingMethod.job,
            duration: null,
            dailyRate: null,
            jobAmount: const Money(amount: 520),
          ),
          l10n,
        ),
        r'$520.00 job + $85.00 delivery',
      );
    });

    test('shows nothing for a day line with no duration', () {
      expect(metaText(equipmentLine(duration: null), l10n), isNull);
    });
  });

  group('material', () {
    test('writes quantity, unit and the price per unit', () {
      expect(metaText(materialLine(), l10n), r'13.25 sheets · $14.50/sheet');
    });

    test('adds a thousands separator and keeps two decimals at most', () {
      expect(
        metaText(
          materialLine(quantity: 1234567.891, unit: Unit.kilograms),
          l10n,
        ),
        r'1,234,567.89 kg · $14.50/kg',
      );
    });

    test('says one sheet, not one sheets, and prices a single sheet', () {
      expect(
        metaText(materialLine(quantity: 1), l10n),
        r'1 sheet · $14.50/sheet',
      );
    });

    test('writes a measured unit as a short symbol, the same for one', () {
      expect(
        metaText(
          materialLine(
            quantity: 410.67,
            unit: Unit.squareMeters,
            unitPrice: 2.5,
          ),
          l10n,
        ),
        r'410.67 m² · $2.50/m²',
      );
      expect(
        metaText(materialLine(quantity: 1, unit: Unit.tons), l10n),
        r'1 t · $14.50/t',
      );
    });

    test('says one sheet when the quantity rounds to one', () {
      for (final quantity in [1.004, 0.999, 0.996]) {
        expect(
          metaText(materialLine(quantity: quantity), l10n),
          r'1 sheet · $14.50/sheet',
          reason: '$quantity',
        );
      }
    });

    test('drops the decimals of a whole quantity', () {
      expect(
        metaText(
          materialLine(quantity: 3, unit: Unit.liters, unitPrice: 52),
          l10n,
        ),
        r'3 L · $52.00/L',
      );
    });
  });

  group('CA-1638: written by the calculator\'s one number formatter', () {
    LaborCostItem hours(double value) =>
        laborLine(value: LaborValue(laborHours: value));
    LaborCostItem laborDays(double value) => laborLine(
      method: LaborCalculationMethodType.perDay,
      value: LaborValue(laborDays: value),
    );
    String unfinished(double quantity, AppLocalizations l10n) =>
        CostLineMetaFormatter.formatUnfinished(
          unfinishedLine(
            quantity: quantity,
            unit: Unit.sheets,
            rate: null,
            wastePercent: null,
          ),
          l10n,
        ).tail;
    String? equipmentDays(double value, AppLocalizations l10n) =>
        metaText(equipmentLine(duration: value, deliveryFee: null), l10n);

    test('a tie rounds away from zero in every quantity of a line '
        '(rule B5)', () {
      expect(
        metaText(materialLine(quantity: 1.005), l10n),
        r'1.01 sheets · $14.50/sheet',
      );
      expect(metaText(hours(1.005), l10n), '1.01 h');
      expect(metaText(laborDays(1.005), l10n), '1.01 days');
      expect(equipmentDays(1.005, l10n), r'1.01 days · $145.00/day');
      expect(unfinished(1.005, l10n), ' · 1.01 sheets. Tap to finish it.');
    });

    test('an unfinished quantity that reads 1 takes the singular', () {
      expect(unfinished(1.004, l10n), ' · 1 sheet. Tap to finish it.');
      expect(unfinished(1, l10n), ' · 1 sheet. Tap to finish it.');
    });

    test('float noise is cleaned first: 0.1 + 0.2 hours read 0.3 h, and a '
        'hair under 1.005 reads 1.01 (rule B4)', () {
      expect(metaText(hours(0.1 + 0.2), l10n), '0.3 h');
      expect(metaText(hours(1.0049999999999997), l10n), '1.01 h');
    });

    test('a quantity below a tenth shows two significant digits, up to four '
        'decimals (CA-1639, test rows 104 and 105)', () {
      expect(
        metaText(materialLine(quantity: 0.03125), l10n),
        r'0.031 sheets · $14.50/sheet',
      );
      expect(
        metaText(materialLine(quantity: 0.003125), l10n),
        r'0.0031 sheets · $14.50/sheet',
      );
      expect(metaText(hours(0.05), l10n), '0.05 h');
      expect(metaText(hours(0.03125), l10n), '0.031 h');
      expect(metaText(laborDays(0.03125), l10n), '0.031 days');
      expect(equipmentDays(0.03125, l10n), r'0.031 days · $145.00/day');
      expect(equipmentDays(0.0996, l10n), r'0.1 days · $145.00/day');
    });

    test('zero and a quantity that rounds to it read 0, never -0', () {
      for (final quantity in [0.0, 0.00004, -0.00004]) {
        expect(
          metaText(materialLine(quantity: quantity), l10n),
          r'0 sheets · $14.50/sheet',
          reason: '$quantity',
        );
      }
      expect(metaText(laborDays(0), l10n), '0 days');
      expect(equipmentDays(0, l10n), r'0 days · $145.00/day');
    });

    test('a quantity above 19,999,999.99 is still grouped, with its '
        'decimals', () {
      expect(
        metaText(materialLine(quantity: 123456789.125), l10n),
        r'123,456,789.13 sheets · $14.50/sheet',
      );
      expect(metaText(laborDays(1234.5), l10n), '1,234.5 days');
      expect(equipmentDays(1234.5, l10n), r'1,234.5 days · $145.00/day');
    });

    test('a language changes the marks and never the digits: 5.2249 under '
        'French (test row 126, rule B12)', () {
      final french = AppLocalizationsEn('fr');
      expect(unfinished(5.2249, french), ' · 5,22 sheets. Tap to finish it.');
      expect(metaText(hours(5.2249), french), '5,22 h');
      expect(metaText(laborDays(5.2249), french), '5,22 days');
      expect(equipmentDays(5.2249, french), r'5,22 days · $145.00/day');
      final german = AppLocalizationsEn('de');
      expect(metaText(hours(-1234.5), german), '-1.234,5 h');
      final swedish = AppLocalizationsEn('sv');
      expect(metaText(hours(-5.2249), swedish), '\u22125,22 h');
    });
  });

  group('lead and tail', () {
    CostLineMeta? meta(CostItem item) =>
        CostLineMetaFormatter.format(item, l10n);

    test('a material line is led by the quantity and its price follows', () {
      final material = meta(materialLine())!;

      expect(material.lead, '13.25 sheets');
      expect(material.tail, r' · $14.50/sheet');
    });

    test('a day line is led by the days and the rate and fee follow', () {
      final day = meta(equipmentLine())!;

      expect(day.lead, '4 days');
      expect(day.tail, r' · $145.00/day + $85.00 delivery');
    });

    test('a job line is led by the amount and the word job follows', () {
      final job = meta(
        equipmentLine(
          method: EquipmentPricingMethod.job,
          duration: null,
          dailyRate: null,
          jobAmount: const Money(amount: 400),
          deliveryFee: null,
        ),
      )!;

      expect(job.lead, r'$400.00');
      expect(job.tail, ' job');
    });

    test('a labor line has the hours as lead and the rate as tail', () {
      final labor = meta(laborLine(calculation: const {'laborRate': 52}))!;

      expect(labor.lead, '10 h');
      expect(labor.tail, r' · $52.00/h');
    });

    test('a labor line with no rate has no tail', () {
      final labor = meta(laborLine())!;

      expect(labor.lead, '10 h');
      expect(labor.tail, isEmpty);
    });
  });

  group('labor', () {
    test('writes hours for a per-hour line', () {
      expect(metaText(laborLine(), l10n), '10 h');
    });

    test('keeps decimal hours', () {
      expect(
        metaText(laborLine(value: const LaborValue(laborHours: 10.5)), l10n),
        '10.5 h',
      );
    });

    test('writes zero hours as 0 h', () {
      expect(
        metaText(laborLine(value: const LaborValue(laborHours: 0)), l10n),
        '0 h',
      );
    });

    test('writes days for a per-day line', () {
      expect(
        metaText(
          laborLine(
            method: LaborCalculationMethodType.perDay,
            value: const LaborValue(laborDays: 2.5),
          ),
          l10n,
        ),
        '2.5 days',
      );
    });

    test('says 1 day for a per-day line that rounds to one', () {
      expect(
        metaText(
          laborLine(
            method: LaborCalculationMethodType.perDay,
            value: const LaborValue(laborDays: 1.0004),
          ),
          l10n,
        ),
        '1 day',
      );
    });

    test('writes the rate after the hours for one person', () {
      expect(
        metaText(
          laborLine(
            value: const LaborValue(laborHours: 16),
            calculation: const {'laborRate': 52},
          ),
          l10n,
        ),
        r'16 h · $52.00/h',
      );
    });

    test('writes the crew size and the rate for a crew of three', () {
      expect(
        metaText(
          laborLine(
            value: const LaborValue(laborHours: 16),
            calculation: const {'laborRate': 52},
            crewSize: 3,
          ),
          l10n,
        ),
        r'16 h · 3 people × $52.00/h',
      );
    });

    test('treats a crew of one as one person', () {
      expect(
        metaText(
          laborLine(calculation: const {'laborRate': 52}, crewSize: 1),
          l10n,
        ),
        r'10 h · $52.00/h',
      );
    });

    test('writes a crew of two with the people count', () {
      expect(
        metaText(
          laborLine(calculation: const {'laborRate': 58}, crewSize: 2),
          l10n,
        ),
        r'10 h · 2 people × $58.00/h',
      );
    });

    test('writes the rate per day for a per-day line', () {
      expect(
        metaText(
          laborLine(
            method: LaborCalculationMethodType.perDay,
            value: const LaborValue(laborDays: 3),
            calculation: const {'laborRate': 200},
            crewSize: 2,
          ),
          l10n,
        ),
        r'3 days · 2 people × $200.00/day',
      );
      expect(
        metaText(
          laborLine(
            method: LaborCalculationMethodType.perDay,
            value: const LaborValue(laborDays: 3),
            calculation: const {'laborRate': 200},
          ),
          l10n,
        ),
        r'3 days · $200.00/day',
      );
    });

    test('keeps the hours alone when the line has no rate', () {
      expect(metaText(laborLine(crewSize: 3), l10n), '10 h');
    });

    test('shows nothing when the hours are missing', () {
      expect(metaText(laborLine(value: const LaborValue()), l10n), isNull);
    });

    test('shows nothing for a per-unit line', () {
      expect(
        metaText(laborLine(method: LaborCalculationMethodType.perUnit), l10n),
        isNull,
      );
    });
  });

  group('unfinished line', () {
    test('writes the name, then quantity, rate and waste, then the hint', () {
      final meta = CostLineMetaFormatter.formatUnfinished(
        unfinishedLine(),
        l10n,
      );

      expect(meta.lead, 'Interior paint');
      expect(
        meta.tail,
        r' · 3 gal · $52.00/gal · 10% waste. Tap to finish it.',
      );
    });

    test('says New material when no name was typed', () {
      expect(
        CostLineMetaFormatter.formatUnfinished(
          unfinishedLine(name: '  '),
          l10n,
        ).lead,
        'New material',
      );
    });

    test('leaves out every value that was not typed', () {
      expect(
        CostLineMetaFormatter.formatUnfinished(
          unfinishedLine(
            name: '',
            quantity: null,
            unit: null,
            rate: null,
            wastePercent: null,
          ),
          l10n,
        ).text,
        'New material. Tap to finish it.',
      );
    });

    test('writes the quantity and rate without a unit when none is picked', () {
      expect(
        CostLineMetaFormatter.formatUnfinished(
          unfinishedLine(unit: null, wastePercent: null),
          l10n,
        ).tail,
        r' · 3 · $52.00. Tap to finish it.',
      );
    });

    test('names the unit for the typed quantity and for one unit', () {
      expect(
        CostLineMetaFormatter.formatUnfinished(
          unfinishedLine(
            quantity: 1,
            unit: Unit.sheets,
            rate: 14.5,
            wastePercent: 0,
          ),
          l10n,
        ).tail,
        r' · 1 sheet · $14.50/sheet · 0.0% waste. Tap to finish it.',
      );
    });

    test('shows a typed quantity with two decimals at most', () {
      expect(
        CostLineMetaFormatter.formatUnfinished(
          unfinishedLine(
            quantity: 13.256,
            unit: Unit.sheets,
            rate: null,
            wastePercent: null,
          ),
          l10n,
        ).tail,
        ' · 13.26 sheets. Tap to finish it.',
      );
    });
  });
}
