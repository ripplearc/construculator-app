import 'package:construculator/libraries/calculation/domain/entities/calculation_session.dart';
import 'package:construculator/libraries/calculator_engine/tape.dart';
import 'package:equatable/equatable.dart';

/// One past session as the history stage shows it: the session row and
/// the tape it banked, restored under the preferences in force, so a card
/// draws the chips as typed and the result as it reads now (UX Design Doc
/// Section 1.6, "Session card. The chips of a past tape and its result,
/// dated Today or by day"; rule 4.14).
class HistoryEntry extends Equatable {
  /// The session row: id, result text and when it was banked.
  final CalculationSession session;

  /// The tape the session banked, every chip, operator and bracket as typed.
  final Tape tape;

  /// Whether the session was banked on the day the entry was read, so its
  /// card is dated "Today" rather than by day.
  final bool isToday;

  /// Creates the entry of [session] over its restored [tape].
  const HistoryEntry({
    required this.session,
    required this.tape,
    required this.isToday,
  });

  @override
  List<Object?> get props => [session, tape, isToday];
}
