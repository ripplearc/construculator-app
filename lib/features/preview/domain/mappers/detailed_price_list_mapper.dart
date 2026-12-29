import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_charge_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
import 'package:construculator/features/preview/domain/mappers/summary_price_list_mapper.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';

/// Builds the Detailed price list from a [MarkupCharge]: the Summary rows,
/// each with its lines.
///
/// With the markup in the prices, each line shows its cost plus its markup and
/// the unit price that goes with it. With the markup as its own line, each
/// line shows its cost, and the Subtotal, the markup and the Total follow, as
/// at the Summary level.
///
/// A delivery fee prints on the Labor or Equipment line it points to through
/// `deliveryOfLineId`, when that line is in the same category and is not a fee
/// itself. The first fee of a line folds in. Every other fee prints as a line
/// of its own, so no amount is left out of the lines.
class DetailedPriceListMapper {
  final SummaryPriceListMapper _summaryPriceList;

  /// Creates a mapper.
  const DetailedPriceListMapper(this._summaryPriceList);

  /// Maps [charge] and the [lines] it was worked out from.
  ///
  /// [charge] must be worked out from [lines], which come in the order they
  /// were created. [configuration] and [showMarkup] are read as
  /// [SummaryPriceListMapper] reads them.
  PreviewPriceList map({
    required MarkupCharge charge,
    required List<MarkupLine> lines,
    required MarkupConfiguration configuration,
    required bool showMarkup,
  }) {
    final summary = _summaryPriceList.map(
      charge: charge,
      configuration: configuration,
      showMarkup: showMarkup,
    );
    final markupIsOwnLine = summary.markup != null;
    final chargesByCategory = {
      for (final category in charge.categories) category.category: category,
    };
    return PreviewPriceList(
      rows: [
        for (final row in summary.rows)
          PreviewPriceRow(
            category: row.category,
            amountCents: row.amountCents,
            lines: _priceLines(
              lines: [
                for (final line in lines)
                  if (line.category == row.category) line,
              ],
              amounts: chargesByCategory[row.category]?.lines ?? const [],
              markupIsOwnLine: markupIsOwnLine,
            ),
          ),
      ],
      subtotalCents: summary.subtotalCents,
      markup: summary.markup,
      totalCents: summary.totalCents,
    );
  }

  List<PreviewPriceLine> _priceLines({
    required List<MarkupLine> lines,
    required List<MarkupLineAmount> amounts,
    required bool markupIsOwnLine,
  }) {
    assert(
      lines.length == amounts.length,
      'The charge must be worked out from the same lines.',
    );
    final feeIndexByOwner = _feeIndexByOwner(lines);
    final foldedFees = feeIndexByOwner.values.toSet();
    return [
      for (var i = 0; i < lines.length; i++)
        if (!foldedFees.contains(i))
          _priceLine(
            line: lines[i],
            amount: amounts[i],
            feeAmount: _amountAt(amounts, feeIndexByOwner[i]),
            markupIsOwnLine: markupIsOwnLine,
          ),
    ];
  }

  MarkupLineAmount? _amountAt(List<MarkupLineAmount> amounts, int? index) =>
      index == null ? null : amounts[index];

  Map<int, int> _feeIndexByOwner(List<MarkupLine> lines) {
    final feeIndexByOwner = <int, int>{};
    for (var i = 0; i < lines.length; i++) {
      final ownerIndex = _ownerIndex(lines, i);
      if (ownerIndex != null) feeIndexByOwner.putIfAbsent(ownerIndex, () => i);
    }
    return feeIndexByOwner;
  }

  int? _ownerIndex(List<MarkupLine> lines, int feeIndex) {
    final ownerId = lines[feeIndex].deliveryOfLineId;
    if (ownerId == null) return null;
    final ownerIndex = lines.indexWhere((line) => line.id == ownerId);
    if (ownerIndex == -1) return null;
    final owner = lines[ownerIndex];
    final canCarryAFee =
        owner.deliveryOfLineId == null &&
        owner.category != MarkupCategory.material;
    return canCarryAFee ? ownerIndex : null;
  }

  PreviewPriceLine _priceLine({
    required MarkupLine line,
    required MarkupLineAmount amount,
    required MarkupLineAmount? feeAmount,
    required bool markupIsOwnLine,
  }) {
    final unitPrice = _printedUnitPrice(line, amount, markupIsOwnLine);
    final shownFee = feeAmount == null ? 0 : _shown(feeAmount, markupIsOwnLine);
    return PreviewPriceLine(
      id: line.id,
      name: line.name,
      quantity: line.printedQuantity ?? line.quantity,
      quantityUnit: line.quantityUnit,
      amountCents: _shown(amount, markupIsOwnLine) + shownFee,
      unitPriceCents: unitPrice,
      rateUnit: line.rateUnit,
      deliveryFeeCents: unitPrice == null || shownFee == 0 ? null : shownFee,
    );
  }

  int _shown(MarkupLineAmount amount, bool markupIsOwnLine) =>
      markupIsOwnLine ? amount.costCents : amount.amountCents;

  int? _printedUnitPrice(
    MarkupLine line,
    MarkupLineAmount amount,
    bool markupIsOwnLine,
  ) {
    if (line.category == MarkupCategory.material) return null;
    return markupIsOwnLine ? line.unitPriceCents : amount.unitPriceCents;
  }
}
