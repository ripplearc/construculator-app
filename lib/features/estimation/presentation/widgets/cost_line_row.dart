import 'dart:async';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/presentation/helpers/cost_line_meta_formatter.dart';
import 'package:construculator/features/estimation/presentation/helpers/sample_rate_explanation.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_line_card_frame.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:construculator/libraries/formatting/display_formatter.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// One cost line on the estimate screen: its name and total on the top row
/// and a meta row under the name, inside a [CostLineCardFrame]. A line the
/// server has not received yet ends with a grey `Not synced` line.
///
/// The whole card is tappable, not a small control inside it. Material, Labor
/// and Equipment lines share this row; only the meta row differs, see
/// [CostLineMetaFormatter].
///
/// A material line on an unconfirmed sample rate also shows the Sample rate
/// tag under the meta row. Its info icon opens the explanation, see
/// [SampleRateExplanation].
class CostLineRow extends StatelessWidget {
  /// The line to show.
  final CostItem item;

  /// Whether this is the line that was just added.
  final bool isHighlighted;

  /// Whether the server has not received this line yet. When true the card
  /// ends with a grey `Not synced` line. It is a plain line, not a tag, so it
  /// never looks like the tappable `Sample rate` tag.
  final bool isNotSynced;

  /// Called when the user taps the line.
  final VoidCallback? onTap;

  const CostLineRow({
    super.key,
    required this.item,
    required this.isHighlighted,
    this.isNotSynced = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorTheme = context.colorTheme;
    final textTheme = context.textTheme;
    final nameStyle = textTheme.titleMediumSemiBold.copyWith(
      color: colorTheme.textHeadline,
    );
    final meta = CostLineMetaFormatter.format(item, context.l10n);
    return CostLineCardFrame(
      key: Key('cost_line_frame_${item.id}'),
      isHighlighted: isHighlighted,
      onTap: onTap,
      footer: switch (SampleRateExplanation.taggedLine(item)) {
        final line? => _SampleRateTag(line: line),
        null => null,
      },
      child: Column(
        key: Key('cost_line_${item.id}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: CoreSpacing.space3,
              children: [
                Expanded(
                  child: Text(
                    item.itemName,
                    style: nameStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth / 2,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      DisplayFormatter.formatCurrency(item.itemTotalCost),
                      style: nameStyle,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (meta != null)
            Padding(
              padding: const EdgeInsets.only(top: CoreSpacing.space1),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: meta.lead,
                      style: textTheme.bodySmallSemiBold.copyWith(
                        color: colorTheme.textDark,
                      ),
                    ),
                    TextSpan(
                      text: meta.tail,
                      style: textTheme.bodySmallRegular.copyWith(
                        color: colorTheme.textBody,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (isNotSynced)
            Padding(
              padding: const EdgeInsets.only(top: CoreSpacing.space3),
              child: Text(
                context.l10n.costLineNotSynced,
                key: Key('cost_line_not_synced_${item.id}'),
                style: textTheme.bodySmallRegular.copyWith(
                  color: colorTheme.textBody,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SampleRateTag extends StatelessWidget {
  final MaterialCostItem line;

  const _SampleRateTag({required this.line});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final explains = SampleRateExplanation.explains(line);
    return Padding(
      padding: const EdgeInsets.only(top: CoreSpacing.space3),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        // TODO: [CA-1586] coreui: make the whole tag the tap target, at least 48 dp high, not only the info icon. https://ripplearc.youtrack.cloud/issue/CA-1586
        child: CoreStatusBadge(
          key: Key('sample_rate_tag_${line.id}'),
          label: l10n.materialSampleRateBadge,
          showInfoIcon: explains,
          onInfoTap: explains
              ? () => unawaited(SampleRateExplanation.show(context, line))
              : null,
          infoSemanticLabel: l10n.materialSampleRateInfoLabel,
        ),
      ),
    );
  }
}
