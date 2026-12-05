import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/presentation/helpers/cost_line_meta_formatter.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_line_card_frame.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The line the phone closed the app on before it was added or saved, shown
/// first in its section with a dashed border, because it is not a cost yet.
///
/// It has no amount: a grey note says it was not added, or not saved for a
/// change to a saved line. Under the title it repeats what was typed and asks
/// the user to tap to finish it.
class UnfinishedCostLineRow extends StatelessWidget {
  /// Key of the whole row.
  static const rowKey = Key('unfinished_cost_line');

  /// Key of the grey note where a saved line shows its amount.
  static const noteKey = Key('unfinished_cost_line_note');

  /// Key of the text under the title.
  static const metaKey = Key('unfinished_cost_line_meta');

  /// The unfinished line to show.
  final UnfinishedCostLine line;

  /// Called when the user taps the row, or null while it cannot be opened.
  final VoidCallback? onTap;

  const UnfinishedCostLineRow({super.key, required this.line, this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colorTheme = context.colorTheme;
    final textTheme = context.textTheme;
    final isChange = line.isChangeToSavedLine;
    final meta = CostLineMetaFormatter.formatUnfinished(line, l10n);
    return CostLineCardFrame(
      key: rowKey,
      isHighlighted: false,
      isDashed: true,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: CoreSpacing.space3,
            children: [
              Expanded(
                child: Text(
                  isChange
                      ? l10n.unfinishedChangeTitle
                      : l10n.unfinishedLineTitle,
                  style: textTheme.titleMediumSemiBold.copyWith(
                    color: colorTheme.textHeadline,
                  ),
                ),
              ),
              Text(
                isChange
                    ? l10n.unfinishedChangeNotSaved
                    : l10n.unfinishedLineNotAdded,
                key: noteKey,
                style: textTheme.bodyMediumRegular.copyWith(
                  color: colorTheme.textBody,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: CoreSpacing.space1),
            child: Text.rich(
              key: metaKey,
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
        ],
      ),
    );
  }
}
