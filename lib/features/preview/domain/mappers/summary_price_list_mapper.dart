import 'package:construculator/features/preview/domain/entities/markup_charge_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';

/// Builds the Summary price list from a [MarkupCharge].
///
/// With the markup in the prices, each row shows its category charge. With the
/// markup as its own line, each row shows its cost, then a Subtotal, the
/// markup and the Total follow. An estimate whose markup is zero has no
/// markup line to show, so it prints the prices alone either way.
class SummaryPriceListMapper {
  /// Creates a mapper.
  const SummaryPriceListMapper();

  /// Maps [charge] to the rows the Summary level prints.
  ///
  /// [configuration] only supplies the rate printed next to "Markup", and
  /// [showMarkup] is the estimate's "Show markup as its own line" switch.
  PreviewPriceList map({
    required MarkupCharge charge,
    required MarkupConfiguration configuration,
    required bool showMarkup,
  }) {
    final markupIsOwnLine = showMarkup && charge.markupCents != 0;
    return PreviewPriceList(
      rows: [
        for (final category in charge.categories)
          if (category.lines.isNotEmpty)
            PreviewPriceRow(
              category: category.category,
              amountCents: markupIsOwnLine
                  ? category.costCents
                  : category.chargeCents,
            ),
      ],
      subtotalCents: markupIsOwnLine ? charge.costCents : null,
      markup: markupIsOwnLine
          ? PreviewMarkupRow(
              ratePercent: _printedRate(configuration),
              amountCents: charge.markupCents,
            )
          : null,
      totalCents: charge.chargeCents,
    );
  }

  double? _printedRate(MarkupConfiguration configuration) {
    final isOneRateForTheJob =
        configuration.overallType == MarkupType.overall &&
        configuration.overallValue.type == MarkupValueType.percentage;
    return isOneRateForTheJob ? configuration.overallValue.value : null;
  }
}
