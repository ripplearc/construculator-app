import 'package:construculator/features/preview/domain/entities/preview_content_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_send_status_entity.dart';
import 'package:construculator/features/preview/domain/entities/printed_name_extension.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';

/// Works out the [PreviewSendStatus] of an estimate from its last send.
class PreviewSendStatusMapper {
  /// Creates a mapper.
  const PreviewSendStatusMapper();

  /// Compares [content] with [sent], the last send, as of [now].
  ///
  /// A draft has no [sent].
  PreviewSendStatus map({
    required SentEstimateSnapshot? sent,
    required PreviewContent content,
    required DateTime now,
  }) {
    if (sent == null) return const PreviewSendStatus.draft();
    return PreviewSendStatus.sent(
      sentAt: sent.sentAt,
      sentInEarlierYear: sent.sentAt.toLocal().year < now.toLocal().year,
      hasChangesSinceSend: sent.isChangedBy(content),
      linkRecipientFirstName: sent.linkRecipientName.firstWord,
    );
  }
}
