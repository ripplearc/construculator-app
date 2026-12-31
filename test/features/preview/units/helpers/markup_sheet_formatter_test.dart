import 'package:construculator/features/preview/domain/calculators/markup_charge_calculator.dart';
import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_message_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/mappers/applied_markup_mapper.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_sheet_bloc/markup_sheet_bloc.dart';
import 'package:construculator/features/preview/presentation/helpers/markup_sheet_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

const _lines = [
  MarkupLine(
    id: 'flooring',
    category: MarkupCategory.material,
    quantity: 410.67,
    unitPriceCents: 250,
    costCents: 102668,
  ),
  MarkupLine(
    id: 'paint',
    category: MarkupCategory.material,
    quantity: 3.3,
    unitPriceCents: 5200,
    costCents: 17160,
  ),
  MarkupLine(
    id: 'drywall',
    category: MarkupCategory.material,
    quantity: 14.575,
    unitPriceCents: 1450,
    costCents: 21134,
  ),
  MarkupLine(
    id: 'tape',
    category: MarkupCategory.material,
    quantity: 3,
    unitPriceCents: 900,
    costCents: 2700,
  ),
  MarkupLine(
    id: 'hang',
    category: MarkupCategory.labor,
    quantity: 16,
    unitPriceCents: 5200,
    costCents: 83200,
  ),
  MarkupLine(
    id: 'closet',
    category: MarkupCategory.labor,
    quantity: 10,
    unitPriceCents: 7250,
    costCents: 72500,
  ),
  MarkupLine(
    id: 'excavator',
    category: MarkupCategory.equipment,
    quantity: 4,
    unitPriceCents: 14500,
    costCents: 58000,
  ),
  MarkupLine(
    id: 'delivery',
    category: MarkupCategory.equipment,
    quantity: 1,
    unitPriceCents: 8500,
    costCents: 8500,
  ),
];

const _none = AppliedMarkup.none;
const _fifteen = AppliedMarkup(
  mode: MarkupMode.overall,
  lastOverall: PercentMarkupRate(15),
);
const _dollars = AppliedMarkup(
  mode: MarkupMode.overall,
  lastOverall: AmountMarkupRate(50000),
);
const _perCategory = AppliedMarkup(
  mode: MarkupMode.perCategory,
  lastOverall: PercentMarkupRate(15),
  perCategory: {
    MarkupCategory.material: PercentMarkupRate(20),
    MarkupCategory.labor: AmountMarkupRate(20000),
    MarkupCategory.equipment: PercentMarkupRate(10),
  },
);

MarkupSheetLoaded sheet(AppliedMarkup markup, {bool showMarkup = false}) =>
    MarkupSheetLoaded(
      estimationId: 'e',
      projectId: 'p',
      markup: markup,
      showMarkup: showMarkup,
      charge: const MarkupChargeCalculator().calculate(
        lines: _lines,
        configuration: AppliedMarkupMapper.toConfiguration(markup),
      ),
      height: MarkupSheetHeight.expanded,
    );

void main() {
  final l10n = AppLocalizationsEn();

  group('header', () {
    test('no markup reads None', () {
      expect(MarkupSheetFormatter.header(l10n, sheet(_none)), 'None');
    });

    test('a % rate reads the rate and the amount', () {
      expect(
        MarkupSheetFormatter.header(l10n, sheet(_fifteen, showMarkup: true)),
        '15% · +\$550.96',
      );
      expect(
        MarkupSheetFormatter.header(l10n, sheet(_fifteen)),
        '15% · \$550.96 in prices',
      );
    });

    test('a dollar amount reads the amount', () {
      expect(
        MarkupSheetFormatter.header(l10n, sheet(_dollars, showMarkup: true)),
        '+\$500.00',
      );
      expect(
        MarkupSheetFormatter.header(l10n, sheet(_dollars)),
        '\$500.00 in prices',
      );
    });

    test('Per category reads the real markup after rounding', () {
      expect(
        MarkupSheetFormatter.header(
          l10n,
          sheet(_perCategory, showMarkup: true),
        ),
        'Per category · +\$553.80',
      );
      expect(
        MarkupSheetFormatter.header(l10n, sheet(_perCategory)),
        'Per category · \$553.80 in prices',
      );
    });

    test('a rate with a decimal prints as typed', () {
      const markup = AppliedMarkup(
        mode: MarkupMode.overall,
        lastOverall: PercentMarkupRate(12.5),
      );

      expect(
        MarkupSheetFormatter.header(l10n, sheet(markup, showMarkup: true)),
        startsWith('12.5% · +'),
      );
    });
  });

  group('sentence under the switch', () {
    test('off, with a name', () {
      expect(
        MarkupSheetFormatter.sentence(
          l10n,
          sheet(_fifteen),
          clientName: 'Judy',
        ),
        'The markup is in the prices. Your cost is \$3,658.62. Judy pays \$4,209.58.',
      );
    });

    test('on, with a name', () {
      expect(
        MarkupSheetFormatter.sentence(
          l10n,
          sheet(_fifteen, showMarkup: true),
          clientName: 'Judy',
        ),
        'The markup shows as its own line. Your cost is \$3,658.62. Judy pays \$4,209.58.',
      );
    });

    test('with no name', () {
      expect(
        MarkupSheetFormatter.sentence(l10n, sheet(_fifteen)),
        'The markup is in the prices. Your cost is \$3,658.62. The total is \$4,209.58.',
      );
      expect(
        MarkupSheetFormatter.sentence(l10n, sheet(_fifteen, showMarkup: true)),
        'The markup shows as its own line. Your cost is \$3,658.62. The total is \$4,209.58.',
      );
    });

    test('at 0%, with and without a name', () {
      expect(
        MarkupSheetFormatter.sentence(l10n, sheet(_none), clientName: 'Judy'),
        'No markup. Judy pays \$3,658.62, the same as your cost.',
      );
      expect(
        MarkupSheetFormatter.sentence(l10n, sheet(_none)),
        'No markup. The total is \$3,658.62, the same as your cost.',
      );
    });

    test(
      'a dollar amount on Overall with the switch on shows the money sentence',
      () {
        expect(
          MarkupSheetFormatter.sentence(
            l10n,
            sheet(_dollars, showMarkup: true),
            clientName: 'Judy',
          ),
          'The markup shows as its own line. Your cost is \$3,658.62. Judy pays \$4,158.62.',
        );
      },
    );

    test('a dollar amount with the switch off is the money sentence', () {
      expect(
        MarkupSheetFormatter.sentence(
          l10n,
          sheet(_dollars),
          clientName: 'Judy',
        ),
        'The markup is in the prices. Your cost is \$3,658.62. Judy pays \$4,158.62.',
      );
    });
  });

  group('note under the dollar amount', () {
    test('the switch off says the markup is split', () {
      expect(
        MarkupSheetFormatter.dollarNote(l10n, showMarkup: false, cents: 50000),
        'A dollar markup is split across the line prices. The client sees no markup line.',
      );
    });

    test('the switch on names the amount', () {
      expect(
        MarkupSheetFormatter.dollarNote(l10n, showMarkup: true, cents: 50000),
        'A dollar markup is shown as its own line. Your client sees Markup \$500.00.',
      );
    });
  });

  group('rates', () {
    test('a chip drops .00 from a whole dollar amount', () {
      expect(
        MarkupSheetFormatter.chipRate(const AmountMarkupRate(20000)),
        '\$200',
      );
      expect(
        MarkupSheetFormatter.chipRate(const AmountMarkupRate(20050)),
        '\$200.50',
      );
      expect(MarkupSheetFormatter.chipRate(const PercentMarkupRate(20)), '20%');
    });

    test('a sheet value keeps both decimals', () {
      expect(
        MarkupSheetFormatter.rate(const AmountMarkupRate(20000)),
        '\$200.00',
      );
      expect(MarkupSheetFormatter.rate(const PercentMarkupRate(12.5)), '12.5%');
    });
  });

  group('message', () {
    String text(MarkupMessage message) =>
        MarkupSheetFormatter.messageText(l10n, message);
    String? link(MarkupMessage message) =>
        MarkupSheetFormatter.linkText(l10n, message);

    test('a rate added names the way back to no markup', () {
      const message = MarkupMessage(
        kind: MarkupMessageKind.rateAdded,
        rate: PercentMarkupRate(15),
        undoTo: _none,
      );

      expect(text(message), '15% markup added to the prices.');
      expect(link(message), 'Back to no markup');
    });

    test('the way back names the rate from before the tap', () {
      const message = MarkupMessage(
        kind: MarkupMessageKind.removed,
        undoTo: _fifteen,
      );

      expect(text(message), 'Markup removed.');
      expect(link(message), 'Back to 15%');
    });

    test('the way back to a dollar amount names the amount', () {
      const message = MarkupMessage(
        kind: MarkupMessageKind.removed,
        undoTo: _dollars,
      );

      expect(link(message), 'Back to \$500.00');
    });

    test('a dollar amount says where the markup went', () {
      expect(
        text(
          const MarkupMessage(
            kind: MarkupMessageKind.rateAddedOwnLine,
            rate: AmountMarkupRate(50000),
            undoTo: _none,
          ),
        ),
        '\$500.00 markup added as its own line.',
      );
      expect(
        text(
          const MarkupMessage(
            kind: MarkupMessageKind.rateSplitAcrossPrices,
            rate: AmountMarkupRate(50000),
            undoTo: _none,
          ),
        ),
        '\$500.00 markup split across the line prices.',
      );
    });

    test('per category on offers the Overall rate back', () {
      const message = MarkupMessage(
        kind: MarkupMessageKind.perCategoryOn,
        undoTo: _fifteen,
      );

      expect(text(message), 'Markup is per category.');
      expect(link(message), 'Back to 15% overall');
    });

    test('per category with no way back has no link', () {
      expect(
        link(const MarkupMessage(kind: MarkupMessageKind.perCategoryOn)),
        isNull,
      );
    });

    test('Overall on names the rate and offers Per category back', () {
      const message = MarkupMessage(
        kind: MarkupMessageKind.overallOn,
        rate: PercentMarkupRate(15),
        undoTo: _perCategory,
      );

      expect(text(message), '15% overall is on.');
      expect(link(message), 'Back to per category');
    });

    test('Overall on after a zero rate names 0%', () {
      expect(
        text(
          const MarkupMessage(
            kind: MarkupMessageKind.overallOn,
            rate: PercentMarkupRate.zero,
            undoTo: _perCategory,
          ),
        ),
        '0% overall is on.',
      );
    });

    test('a category applied names the category and offers Overall back', () {
      const message = MarkupMessage(
        kind: MarkupMessageKind.categoryApplied,
        category: MarkupCategory.material,
        rate: PercentMarkupRate(20),
        undoTo: _fifteen,
      );

      expect(text(message), 'Materials 20% applied.');
      expect(link(message), 'Back to 15% overall');
    });

    test('a category not applied offers Apply', () {
      const message = MarkupMessage(
        kind: MarkupMessageKind.categoryNotApplied,
        category: MarkupCategory.labor,
        rate: AmountMarkupRate(20000),
        pending: _perCategory,
      );

      expect(text(message), 'Labor \$200 not applied.');
      expect(link(message), 'Apply');
    });

    test('a failed save offers to try again only with something to retry', () {
      expect(
        text(const MarkupMessage(kind: MarkupMessageKind.saveFailed)),
        'The markup could not be saved.',
      );
      expect(
        link(const MarkupMessage(kind: MarkupMessageKind.saveFailed)),
        isNull,
      );
      expect(
        link(
          const MarkupMessage(
            kind: MarkupMessageKind.saveFailed,
            pending: _fifteen,
          ),
        ),
        'Try again',
      );
    });
  });
}
