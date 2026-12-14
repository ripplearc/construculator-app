import 'package:construculator/features/preview/domain/entities/preview_send_status_entity.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_date_formatter.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The pill at the right of the top bar: Draft before the first send, then
/// "Sent" and the date of the last send. It is text, not a button.
class PreviewStatusPill extends StatelessWidget {
  /// Key of the pill of a draft.
  static const draftKey = Key('preview_status_draft_pill');

  /// Key of the pill of a sent estimate.
  static const sentKey = Key('preview_status_sent_pill');

  /// The status the pill shows.
  final PreviewSendStatus status;

  /// Creates the pill.
  const PreviewStatusPill({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sentAt = status.sentAt;
    if (sentAt == null) {
      return CoreStatusBadge(
        key: draftKey,
        label: l10n.previewStatusDraft,
        variant: CoreStatusBadgeVariant.neutral,
      );
    }
    final locale = l10n.localeName;
    final includeYear = status.sentInEarlierYear;
    return Semantics(
      key: sentKey,
      container: true,
      // The spoken date is written out in full, so the short text is skipped.
      excludeSemantics: true,
      label: l10n.previewStatusSentSemantics(
        PreviewDateFormatter.spokenSendDate(
          sentAt,
          locale,
          includeYear: includeYear,
        ),
      ),
      // TODO: [CA-1616] Replace with CoreUI's blue status badge once it exists. https://ripplearc.youtrack.cloud/issue/CA-1616
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.colorTheme.backgroundBlueLight,
          borderRadius: BorderRadius.circular(CoreSpacing.space2),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: CoreSpacing.space3,
            vertical: CoreSpacing.space1,
          ),
          child: Text(
            l10n.previewStatusSent(
              PreviewDateFormatter.shortSendDate(
                sentAt,
                locale,
                includeYear: includeYear,
              ),
            ),
            style: context.textTheme.bodySmallSemiBold.copyWith(
              color: context.colorTheme.textLink,
            ),
          ),
        ),
      ),
    );
  }
}
