import 'package:equatable/equatable.dart';

/// Whether the estimate was sent, and whether it changed since.
class PreviewSendStatus extends Equatable {
  /// The moment of the last send, or null for a draft.
  final DateTime? sentAt;

  /// Whether the last send was in an earlier year than today.
  final bool sentInEarlierYear;

  /// Whether the estimate differs from the version that was sent.
  final bool hasChangesSinceSend;

  /// The first name of the one person the last send went to as a link, or null
  /// after a PDF send or a send to two or more people.
  final String? linkRecipientFirstName;

  /// The status of an estimate that was never sent.
  const PreviewSendStatus.draft()
    : sentAt = null,
      sentInEarlierYear = false,
      hasChangesSinceSend = false,
      linkRecipientFirstName = null;

  /// The status of an estimate that was sent at [sentAt].
  const PreviewSendStatus.sent({
    required DateTime this.sentAt,
    required this.sentInEarlierYear,
    required this.hasChangesSinceSend,
    this.linkRecipientFirstName,
  });

  /// Whether the estimate was ever sent.
  bool get isSent => sentAt != null;

  @override
  List<Object?> get props => [
    sentAt,
    sentInEarlierYear,
    hasChangesSinceSend,
    linkRecipientFirstName,
  ];
}
