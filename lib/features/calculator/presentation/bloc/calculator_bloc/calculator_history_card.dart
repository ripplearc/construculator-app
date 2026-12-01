part of 'calculator_bloc.dart';

/// One card of the history stage (UX Design Doc Section 1.6, "Session card.
/// The chips of a past tape and its result, dated Today or by day"): the
/// stored tape's chips as the display draws them, read-only, and the result
/// the session was banked with.
class CalculatorHistoryCard extends Equatable {
  /// The session's id, which a tap on the card restores by (U3).
  final String id;

  /// Whether the card is dated "Today" rather than by [bankedAt].
  final bool isToday;

  /// When the tape was banked.
  final DateTime bankedAt;

  /// The chips of the banked tape, as typed.
  final List<CoreCalculatorChip> chips;

  /// The result as it read when the tape was banked, or `null` for a tape
  /// banked without one.
  final String? resultText;

  /// Creates the card of the session called [id].
  const CalculatorHistoryCard({
    required this.id,
    required this.isToday,
    required this.bankedAt,
    required this.chips,
    required this.resultText,
  });

  @override
  List<Object?> get props => [id, isToday, bankedAt, chips, resultText];
}
