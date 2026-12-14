import 'package:construculator/features/preview/domain/entities/preview_send_status_entity.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_date_formatter.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';

/// The line under the level switch that says whether the estimate changed
/// since it was sent. A draft has none.
class SendStatusNotice extends StatelessWidget {
  /// Key of the line.
  static const noticeKey = Key('preview_send_status_notice');

  /// The status the line describes.
  final PreviewSendStatus status;

  /// Creates the line.
  const SendStatusNotice({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final text = _textFor(context);
    if (text == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Text(
        text,
        key: noticeKey,
        style: context.textTheme.bodySmallRegular.copyWith(
          color: context.colorTheme.textBody,
        ),
      ),
    );
  }

  String? _textFor(BuildContext context) {
    final l10n = context.l10n;
    final sentAt = status.sentAt;
    if (sentAt == null) return null;
    if (!status.hasChangesSinceSend) {
      return l10n.previewNoChangesSinceSend(
        PreviewDateFormatter.shortSendDate(
          sentAt,
          l10n.localeName,
          includeYear: status.sentInEarlierYear,
        ),
      );
    }
    final name = status.linkRecipientFirstName;
    return name == null
        ? l10n.previewChangedAfterSendNoOne
        : l10n.previewChangedAfterSendNamed(name);
  }
}
