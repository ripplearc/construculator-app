import 'package:construculator/features/preview/domain/entities/preview_content_entity.dart';
import 'package:equatable/equatable.dart';

/// The phone's own copy of the version of an estimate that was last sent.
///
/// Comparing against it needs no signal, so the Preview page can say whether
/// the estimate changed since the send while the phone is offline.
class SentEstimateSnapshot extends Equatable {
  /// How many days after the send the estimate stays valid.
  static const int validForDays = 30;

  /// The estimate number the server gave this send, for example 1042.
  final int referenceNumber;

  /// The moment of the send, as the server recorded it.
  final DateTime sentAt;

  /// The name of the one person a link was sent to, or null after a PDF send
  /// or a send to two or more people.
  final String? linkRecipientName;

  /// What the document looked like when it was sent.
  final PreviewContent content;

  /// Creates a snapshot of a send.
  const SentEstimateSnapshot({
    required this.referenceNumber,
    required this.sentAt,
    required this.content,
    this.linkRecipientName,
  });

  /// The last day the sent estimate is valid, in the phone's time zone.
  DateTime get validUntil {
    final sentOn = sentAt.toLocal();
    return DateTime(sentOn.year, sentOn.month, sentOn.day + validForDays);
  }

  /// Whether [current] differs from what was sent.
  bool isChangedBy(PreviewContent current) => content != current;

  @override
  List<Object?> get props => [
    referenceNumber,
    sentAt,
    linkRecipientName,
    content,
  ];
}
