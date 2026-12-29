import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_line_formatter.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_money_formatter.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_rate_formatter.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

const double _groupRuleWidth = 2;
const double _lineRuleWidth = 1;

/// The price list of the Summary and Detailed levels: a row for each category,
/// with its lines at the Detailed level, the Subtotal and the markup when the
/// markup is its own line, and the Total.
// TODO: [CA-1504] Make the markup row open the Markup sheet and add its Edit markup pencil. https://ripplearc.youtrack.cloud/issue/CA-1504
class DocumentPriceList extends StatelessWidget {
  /// Key of the row of [category].
  static Key categoryRowKey(MarkupCategory category) =>
      Key('preview_price_row_${category.name}');

  /// Key of the heading that opens [category] at the Detailed level.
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
    final isDetailed = priceList.rows.any((row) => row.lines.isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in priceList.rows) ...[
          if (row.lines.isEmpty)
            _PriceRow(
              key: categoryRowKey(row.category),
              label: _labelOf(context, row.category),
              amount: PreviewMoneyFormatter.format(row.amountCents, locale),
              hasRuleBelow: row != priceList.rows.last,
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
            isSubtotalGroup: true,
            greyAmount: true,
            hasRuleAbove: true,
            ruleAboveWidth: isDetailed ? _lineRuleWidth : _groupRuleWidth,
            hasRuleBelow: markup == null,
          ),
        if (markup != null)
          _PriceRow(
            key: markupKey,
            label: _markupLabel(context, markup),
            note: _categoryRatesNote(context, markup),
            amount: PreviewMoneyFormatter.format(markup.amountCents, locale),
            isSubtotalGroup: true,
          ),
        _TotalBlock(
          key: totalKey,
          hasRuleAbove: subtotal == null,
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

  String _markupLabel(BuildContext context, PreviewMarkupRow markup) {
    final l10n = context.l10n;
    if (markup.basis == PreviewMarkupBasis.perCategory) {
      return l10n.previewMarkupPerCategoryLabel;
    }
    final ratePercent = markup.ratePercent;
    if (ratePercent == null) return l10n.previewMarkupLabel;
    return l10n.previewMarkupWithRateLabel(
      PreviewRateFormatter.format(ratePercent, l10n.localeName),
    );
  }

  String? _categoryRatesNote(BuildContext context, PreviewMarkupRow markup) {
    if (markup.categoryRates.isEmpty) return null;
    final l10n = context.l10n;
    return markup.categoryRates
        .map((rate) {
          final category = _labelOf(context, rate.category);
          final percent = rate.percent;
          if (percent != null) {
            return l10n.previewMarkupCategoryPercent(
              category,
              PreviewRateFormatter.format(percent, l10n.localeName),
            );
          }
          return l10n.previewMarkupCategoryAmount(
            category,
            PreviewMoneyFormatter.format(
              rate.amountCents ?? 0,
              l10n.localeName,
            ),
          );
        })
        .join(l10n.previewMarkupCategorySeparator);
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
        child: Padding(
          key: bandKey,
          padding: const EdgeInsets.fromLTRB(
            CoreSpacing.space5,
            CoreSpacing.space5,
            CoreSpacing.space5,
            CoreSpacing.space2,
          ),
          child: _NameAndAmount(
            name: label,
            nameStyle: text.bodySmallSemiBold.copyWith(
              color: colors.textHeadline,
            ),
            amount: amount,
            amountStyle: text.bodySmallSemiBold.copyWith(
              color: colors.textBody,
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
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: CoreSpacing.space5,
          vertical: CoreSpacing.space2,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _NameAndAmount(
              name: name,
              nameStyle: text.bodyLargeRegular.copyWith(
                color: colors.textHeadline,
              ),
              amount: amount,
              amountStyle: text.bodyLargeSemiBold.copyWith(
                color: colors.textHeadline,
              ),
            ),
            Text(
              detail,
              style: text.bodyMediumRegular.copyWith(color: colors.textBody),
            ),
          ],
        ),
      ),
    );
  }
}

class _NameAndAmount extends StatelessWidget {
  final String name;
  final TextStyle nameStyle;
  final String amount;
  final TextStyle amountStyle;

  const _NameAndAmount({
    required this.name,
    required this.nameStyle,
    required this.amount,
    required this.amountStyle,
  });

  @override
  Widget build(BuildContext context) {
    final nameText = Text(name, style: nameStyle);
    final amountText = Text(
      amount,
      softWrap: false,
      textAlign: TextAlign.end,
      style: amountStyle,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (_fitsBesideName(context, constraints.maxWidth)) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: nameText),
              const SizedBox(width: CoreSpacing.space4),
              amountText,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            nameText,
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: amountText,
            ),
          ],
        );
      },
    );
  }

  bool _fitsBesideName(BuildContext context, double maxWidth) {
    final amountWidth = _widthOf(context, amount, amountStyle);
    final nameRoom = maxWidth - CoreSpacing.space4 - amountWidth;
    return amountWidth <= maxWidth / 2 &&
        name
            .split(' ')
            .every((word) => _widthOf(context, word, nameStyle) <= nameRoom);
  }
}

double _widthOf(BuildContext context, String value, TextStyle style) {
  final drawnStyle = DefaultTextStyle.of(context).style
      .merge(style)
      .copyWith(
        fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
      );
  final painter = TextPainter(
    text: TextSpan(text: value, style: drawnStyle),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

// TODO: [CA-1628] Replace with CoreUI's Document Row once it exists. https://ripplearc.youtrack.cloud/issue/CA-1628
class _PriceRow extends StatelessWidget {
  final String label;
  final String amount;
  final String? note;
  final bool isSubtotalGroup;
  final bool greyAmount;
  final bool hasRuleAbove;
  final double ruleAboveWidth;
  final bool hasRuleBelow;

  const _PriceRow({
    super.key,
    required this.label,
    required this.amount,
    this.note,
    this.isSubtotalGroup = false,
    this.greyAmount = false,
    this.hasRuleAbove = false,
    this.ruleAboveWidth = _groupRuleWidth,
    this.hasRuleBelow = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final text = context.textTheme;
    final labelStyle =
        (greyAmount
                ? text.bodyMediumRegular
                : isSubtotalGroup
                ? text.bodyMediumMedium
                : text.bodyLargeMedium)
            .copyWith(color: colors.textHeadline);
    final amountStyle =
        (greyAmount ? text.bodyMediumSemiBold : text.bodyLargeSemiBold)
            .copyWith(
              color: greyAmount ? colors.textBody : colors.textHeadline,
            );
    return MergeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: hasRuleAbove
                ? BorderSide(color: colors.lineLight, width: ruleAboveWidth)
                : BorderSide.none,
            bottom: hasRuleBelow
                ? BorderSide(color: colors.lineLight)
                : BorderSide.none,
          ),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: CoreSpacing.space5,
            vertical: isSubtotalGroup
                ? CoreSpacing.space3
                : CoreSpacing.space4,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final amountText = Text(
                amount,
                softWrap: false,
                textAlign: TextAlign.end,
                style: amountStyle,
              );
              final noteText = note;
              final labelText = noteText == null
                  ? Text(label, style: labelStyle)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: labelStyle),
                        Text(
                          noteText,
                          style: text.bodySmallRegular.copyWith(
                            color: colors.textBody,
                          ),
                        ),
                      ],
                    );
              if (_fitsOnOneLine(
                context,
                constraints.maxWidth,
                labelStyle,
                amountStyle,
              )) {
                return Row(
                  children: [
                    Expanded(child: labelText),
                    const SizedBox(width: CoreSpacing.space4),
                    amountText,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  labelText,
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: amountText,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  bool _fitsOnOneLine(
    BuildContext context,
    double maxWidth,
    TextStyle labelStyle,
    TextStyle amountStyle,
  ) {
    return _widthOf(context, label, labelStyle) +
            CoreSpacing.space4 +
            _widthOf(context, amount, amountStyle) <=
        maxWidth;
  }
}

// TODO: [CA-1615] Replace with CoreUI's Estimate Total Bar in its Document Preview layout once it exists. https://ripplearc.youtrack.cloud/issue/CA-1615
class _TotalBlock extends StatelessWidget {
  final String label;
  final String amount;
  final bool hasRuleAbove;

  const _TotalBlock({
    super.key,
    required this.label,
    required this.amount,
    required this.hasRuleAbove,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final text = context.textTheme;
    return MergeSemantics(
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            top: hasRuleAbove
                ? BorderSide(color: colors.lineLight, width: _groupRuleWidth)
                : BorderSide.none,
            bottom: BorderSide(color: colors.lineLight),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            CoreSpacing.space5,
            CoreSpacing.space3,
            CoreSpacing.space5,
            CoreSpacing.space2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: text.bodyMediumRegular.copyWith(color: colors.textBody),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  amount,
                  softWrap: false,
                  style: text.headlineMediumSemiBold.copyWith(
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
