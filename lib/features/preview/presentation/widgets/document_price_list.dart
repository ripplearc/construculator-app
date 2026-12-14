import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_line_formatter.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_money_formatter.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_rate_formatter.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The price list of the Summary and Detailed levels: a row for each category,
/// with its lines at the Detailed level, the Subtotal and the markup when the
/// markup is its own line, and the Total.
// TODO: [CA-1504] Make the markup row open the Markup sheet and add its Edit markup pencil. https://ripplearc.youtrack.cloud/issue/CA-1504
class DocumentPriceList extends StatelessWidget {
  /// Key of the row of [category].
  static Key categoryRowKey(MarkupCategory category) =>
      Key('preview_price_row_${category.name}');

  /// Key of the shaded band that opens [category] at the Detailed level.
  static Key categoryBandKey(MarkupCategory category) =>
      Key('preview_price_band_${category.name}');

  /// Key of the line with [lineId].
  static Key lineRowKey(String lineId) => Key('preview_price_line_$lineId');

  /// Key of the Subtotal row.
  static const subtotalKey = Key('preview_subtotal_row');

  /// Key of the markup row.
  static const markupKey = Key('preview_markup_row');

  /// Key of the Total.
  static const totalKey = Key('preview_total');

  /// The rows to print.
  final PreviewPriceList priceList;

  /// Creates the price list.
  const DocumentPriceList({super.key, required this.priceList});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = l10n.localeName;
    final subtotal = priceList.subtotalCents;
    final markup = priceList.markup;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in priceList.rows) ...[
          if (row.lines.isEmpty)
            _PriceRow(
              key: categoryRowKey(row.category),
              label: _labelOf(context, row.category),
              amount: PreviewMoneyFormatter.format(row.amountCents, locale),
            )
          else ...[
            _CategoryBand(
              key: categoryRowKey(row.category),
              bandKey: categoryBandKey(row.category),
              label: _labelOf(context, row.category),
              amount: PreviewMoneyFormatter.format(row.amountCents, locale),
            ),
            for (final line in row.lines)
              _LineRow(
                key: lineRowKey(line.id),
                name: line.name,
                amount: PreviewMoneyFormatter.format(line.amountCents, locale),
                detail: PreviewLineFormatter.format(line, l10n),
              ),
          ],
        ],
        if (subtotal != null)
          _PriceRow(
            key: subtotalKey,
            label: l10n.previewSubtotalLabel,
            amount: PreviewMoneyFormatter.format(subtotal, locale),
          ),
        if (markup != null)
          _PriceRow(
            key: markupKey,
            label: _markupLabel(context, markup.ratePercent),
            amount: PreviewMoneyFormatter.format(markup.amountCents, locale),
          ),
        _TotalBlock(
          key: totalKey,
          label: l10n.estimateTotalLabel,
          amount: PreviewMoneyFormatter.format(priceList.totalCents, locale),
        ),
      ],
    );
  }

  String _labelOf(BuildContext context, MarkupCategory category) {
    final l10n = context.l10n;
    return switch (category) {
      MarkupCategory.material => l10n.costSectionMaterials,
      MarkupCategory.labor => l10n.costSectionLabor,
      MarkupCategory.equipment => l10n.costSectionEquipment,
    };
  }

  String _markupLabel(BuildContext context, double? ratePercent) {
    final l10n = context.l10n;
    if (ratePercent == null) return l10n.previewMarkupLabel;
    return l10n.previewMarkupWithRateLabel(
      PreviewRateFormatter.format(ratePercent, l10n.localeName),
    );
  }
}

// TODO: [CA-1628] Replace with CoreUI's Document Row once it exists. https://ripplearc.youtrack.cloud/issue/CA-1628
class _CategoryBand extends StatelessWidget {
  final Key bandKey;
  final String label;
  final String amount;

  const _CategoryBand({
    super.key,
    required this.bandKey,
    required this.label,
    required this.amount,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final text = context.textTheme;
    return MergeSemantics(
      child: Semantics(
        header: true,
        child: ColoredBox(
          key: bandKey,
          color: colors.backgroundGrayLight,
          child: Padding(
            padding: const EdgeInsets.all(CoreSpacing.space4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    label,
                    style: text.bodyMediumSemiBold.copyWith(
                      color: colors.textHeadline,
                    ),
                  ),
                ),
                const SizedBox(width: CoreSpacing.space4),
                Flexible(
                  child: Text(
                    amount,
                    textAlign: TextAlign.end,
                    style: text.bodyMediumSemiBold.copyWith(
                      color: colors.textHeadline,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// TODO: [CA-1628] Replace with CoreUI's Document Row once it exists. https://ripplearc.youtrack.cloud/issue/CA-1628
class _LineRow extends StatelessWidget {
  final String name;
  final String amount;
  final String detail;

  const _LineRow({
    super.key,
    required this.name,
    required this.amount,
    required this.detail,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final text = context.textTheme;
    return MergeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.lineLight)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(CoreSpacing.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      name,
                      style: text.bodyMediumRegular.copyWith(
                        color: colors.textHeadline,
                      ),
                    ),
                  ),
                  const SizedBox(width: CoreSpacing.space4),
                  Text(
                    amount,
                    textAlign: TextAlign.end,
                    style: text.bodyMediumSemiBold.copyWith(
                      color: colors.textHeadline,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: CoreSpacing.space1),
              Text(
                detail,
                style: text.bodySmallRegular.copyWith(
                  color: colors.textGrayMid,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// TODO: [CA-1628] Replace with CoreUI's Document Row once it exists. https://ripplearc.youtrack.cloud/issue/CA-1628
class _PriceRow extends StatelessWidget {
  final String label;
  final String amount;

  const _PriceRow({super.key, required this.label, required this.amount});

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final text = context.textTheme;
    return MergeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.lineLight)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(CoreSpacing.space4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  label,
                  style: text.titleMediumRegular.copyWith(
                    color: colors.textHeadline,
                  ),
                ),
              ),
              const SizedBox(width: CoreSpacing.space4),
              Flexible(
                child: Text(
                  amount,
                  textAlign: TextAlign.end,
                  style: text.titleMediumSemiBold.copyWith(
                    color: colors.textHeadline,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// TODO: [CA-1615] Replace with CoreUI's Estimate Total Bar in its Document Preview layout once it exists. https://ripplearc.youtrack.cloud/issue/CA-1615
class _TotalBlock extends StatelessWidget {
  final String label;
  final String amount;

  const _TotalBlock({super.key, required this.label, required this.amount});

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final text = context.textTheme;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.all(CoreSpacing.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: text.bodyLargeRegular.copyWith(color: colors.textBody),
            ),
            Text(
              amount,
              style: text.headlineLargeSemiBold.copyWith(
                color: colors.textHeadline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
