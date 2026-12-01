part of 'calculation_sessions_bloc.dart';

/// What the Calculations tab asks of [CalculationSessionsBloc].
sealed class CalculationSessionsEvent extends Equatable {
  /// Lets the events below be constant.
  const CalculationSessionsEvent();

  @override
  List<Object?> get props => const [];
}

/// Starts, or restarts, the watch over the phone's sessions.
final class CalculationSessionsWatchStarted extends CalculationSessionsEvent {
  /// Starts the watch.
  const CalculationSessionsWatchStarted();
}

/// A row was tapped: push the calculator route with [sessionId].
final class CalculationSessionOpened extends CalculationSessionsEvent {
  /// The id of the session to open.
  final String sessionId;

  /// Asks to push the calculator route with [sessionId].
  const CalculationSessionOpened(this.sessionId);

  @override
  List<Object?> get props => [sessionId];
}

/// The calculator route a tap pushed was left, so a tap may push it
/// again.
final class CalculationSessionOpenEnded extends CalculationSessionsEvent {
  /// Says the opened session was left.
  const CalculationSessionOpenEnded();
}

/// The local day may have changed: head the sections of the last list
/// again, Today for the clock's day and by date for every other. The bloc
/// sends it itself at each local midnight; the page may send it when the
/// app comes back to the foreground. Ignored until a list is loaded.
final class CalculationSessionsDayChecked extends CalculationSessionsEvent {
  /// Asks for the headings of the last list again.
  const CalculationSessionsDayChecked();
}

/// The search field changed: list only the sessions whose title or result
/// text contains [query]; an empty query lists them all.
final class CalculationSessionsSearchChanged extends CalculationSessionsEvent {
  /// What was typed, as typed; the bloc trims it.
  final String query;

  /// Searches for [query].
  const CalculationSessionsSearchChanged(this.query);

  @override
  List<Object?> get props => [query];
}

/// Rename asked of the session called [sessionId]: give it [title].
final class CalculationSessionRenamed extends CalculationSessionsEvent {
  /// The id of the session to rename.
  final String sessionId;

  /// The name as typed; the bloc trims it and refuses an empty one.
  final String title;

  /// Renames [sessionId] to [title].
  const CalculationSessionRenamed(this.sessionId, this.title);

  @override
  List<Object?> get props => [sessionId, title];
}

/// A confirmed delete of the session called [sessionId].
final class CalculationSessionDeleted extends CalculationSessionsEvent {
  /// The id of the session to delete.
  final String sessionId;

  /// What its row reads, to name it when the delete fails.
  final String name;

  /// Deletes [sessionId], whose row reads [name].
  const CalculationSessionDeleted(this.sessionId, {required this.name});

  @override
  List<Object?> get props => [sessionId, name];
}

final class _CalculationSessionsUpdated extends CalculationSessionsEvent {
  final List<CalculationSession> sessions;

  const _CalculationSessionsUpdated(this.sessions);

  @override
  List<Object?> get props => [sessions];
}

final class _CalculationSessionsFailed extends CalculationSessionsEvent {
  const _CalculationSessionsFailed();
}
