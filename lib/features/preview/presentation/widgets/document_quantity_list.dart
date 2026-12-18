import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/preview_quantity_list_entity.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_quantity_formatter.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The body of the Quantities level: a heading for each category and a row
/// for each line with its exact quantity and, where it applies, the order
/// line under it.
class DocumentQuantityList extends StatelessWidget {
  /// Key of the heading of [category].
  static Key headingKey(MarkupCategory category) =>
      Key('preview_quantity_heading_${category.name}');

  /// Key of the row at [index] of [category].
  static Key rowKey(MarkupCategory category, int index) =>
      Key('preview_quantity_row_${category.name}_$index');

  /// Key of the order line of the row at [index] of [category].
  static Key orderLineKey(MarkupCategory category, int index) =>
      Key('preview_quantity_order_${category.name}_$index');

  /// The sections to print.
  final PreviewQuantityList quantityList;

  /// Creates the list.
  const DocumentQuantityList({super.key, required this.quantityList});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final section in quantityList.sections) ...[
          _Heading(
            key: headingKey(section.category),
            label: _labelOf(context, section.category),
          ),
          for (final (index, row) in section.rows.indexed)
            _QuantityRow(
              key: rowKey(section.category, index),
              orderKey: orderLineKey(section.category, index),
              row: row,
            ),
        ],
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
}

class _Heading extends StatelessWidget {
  final String label;

  const _Heading({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          CoreSpacing.space4,
          CoreSpacing.space6,
          CoreSpacing.space4,
          CoreSpacing.space2,
        ),
        child: Text(
          label,
          style: context.textTheme.bodyMediumSemiBold.copyWith(
            color: context.colorTheme.textHeadline,
          ),
        ),
      ),
    );
  }
}

class _QuantityRow extends StatelessWidget {
  static const double _quantityColumnShare = 0.5;

  final PreviewQuantityRow row;
  final Key orderKey;

  const _QuantityRow({super.key, required this.row, required this.orderKey});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorTheme;
    final text = context.textTheme;
    final orderQuantity = row.orderQuantity;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: CoreSpacing.space4,
          vertical: CoreSpacing.space3,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  row.name,
                  style: text.bodyLargeRegular.copyWith(
                    color: colors.textHeadline,
                  ),
                ),
              ),
              const SizedBox(width: CoreSpacing.space4),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * _quantityColumnShare,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      PreviewQuantityFormatter.withUnit(
                        row.quantity,
                        row.unit,
                        l10n,
                      ),
                      textAlign: TextAlign.end,
                      style: text.bodyLargeSemiBold.copyWith(
                        color: colors.textHeadline,
                      ),
                    ),
                    if (orderQuantity != null)
                      Text(
                        l10n.previewOrderLine(
                          PreviewQuantityFormatter.orderWithUnit(
                            orderQuantity,
                            row.unit,
                            l10n,
                          ),
                        ),
                        key: orderKey,
                        textAlign: TextAlign.end,
                        style: text.bodyMediumRegular.copyWith(
                          color: colors.textHeadline,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
