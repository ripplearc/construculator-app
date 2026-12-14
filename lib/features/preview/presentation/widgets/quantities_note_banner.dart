import 'package:construculator/features/preview/domain/entities/quantities_note_entity.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_money_formatter.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_rate_formatter.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The light blue note that takes the place of the Markup sheet at the
/// Quantities level. It says the client gets no prices and, when the estimate
/// has a markup, that the saved markup is kept. It has no button and no close.
// TODO: [CA-1626] Replace with CoreUI's info note alert once it exists. https://ripplearc.youtrack.cloud/issue/CA-1626
class QuantitiesNoteBanner extends StatelessWidget {
  /// Key of the note.
  static const noteKey = Key('preview_quantities_note');

  /// What the note says.
  final QuantitiesNote note;

  /// The first name of the client, or null while no name is set.
  final String? recipientFirstName;

  /// Creates the note.
  const QuantitiesNoteBanner({
    super.key,
    required this.note,
    required this.recipientFirstName,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        key: noteKey,
        decoration: BoxDecoration(
          color: colors.backgroundBlueLight,
          borderRadius: BorderRadius.circular(CoreSpacing.space2),
        ),
        child: Padding(
          padding: const EdgeInsets.all(CoreSpacing.space3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: CoreIconWidget(
                  icon: CoreIcons.info,
                  size: CoreIconSize.size20,
                  color: colors.textLink,
                ),
              ),
              const SizedBox(width: CoreSpacing.space4),
              Expanded(
                child: Text(
                  _textOf(context),
                  style: context.textTheme.bodyMediumRegular.copyWith(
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

  String _textOf(BuildContext context) {
    final l10n = context.l10n;
    final locale = l10n.localeName;
    final name = recipientFirstName;
    return switch (note) {
      QuantitiesNotePercentMarkup(:final ratePercent) =>
        name == null
            ? l10n.previewQuantitiesNotePercentUnnamed(
                PreviewRateFormatter.format(ratePercent, locale),
              )
            : l10n.previewQuantitiesNotePercentNamed(
                name,
                PreviewRateFormatter.format(ratePercent, locale),
              ),
      QuantitiesNoteAmountMarkup(:final amountCents) =>
        name == null
            ? l10n.previewQuantitiesNoteAmountUnnamed(
                PreviewMoneyFormatter.format(amountCents, locale),
              )
            : l10n.previewQuantitiesNoteAmountNamed(
                name,
                PreviewMoneyFormatter.format(amountCents, locale),
              ),
      QuantitiesNotePerCategoryMarkup() =>
        name == null
            ? l10n.previewQuantitiesNotePerCategoryUnnamed
            : l10n.previewQuantitiesNotePerCategoryNamed(name),
      QuantitiesNoteNoMarkup() =>
        name == null
            ? l10n.previewQuantitiesNoteNoMarkupUnnamed
            : l10n.previewQuantitiesNoteNoMarkupNamed(name),
    };
  }
}
