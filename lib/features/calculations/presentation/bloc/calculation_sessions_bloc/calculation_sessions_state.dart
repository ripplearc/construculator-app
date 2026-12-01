part of 'calculation_sessions_bloc.dart';

/// How a day section is headed (Section 1.6: a card is "dated Today or by
/// day").
enum CalculationDayLabel {
  /// The section of the current local calendar day.
  today,

  /// A section headed by its [CalculationSessionDay.day].
  date,
}

/// One row of the list: a session as the tab reads it.
final class CalculationSessionRow extends Equatable {
  /// The id of the session the row pushes the calculator route with.
  final String sessionId;

  /// What the row reads: the session's title when it has one, otherwise
  /// the result it was banked with ("60ft²"), or the tape as typed ("12 × 5
  /// +") when it was banked without a result; `null` for a session banked
  /// without a result whose tape cannot be read, so that the row reads "Not
  /// finished" alone (term 2.19).
  final String? name;

  /// Whether the session was banked without a result, so the row is
  /// labelled "Not finished" (term 2.19).
  final bool isNotFinished;

  /// A row reading [name] for the session called [sessionId].
  const CalculationSessionRow({
    required this.sessionId,
    required this.name,
    required this.isNotFinished,
  });

  @override
  List<Object?> get props => [sessionId, name, isNotFinished];
}

/// One section of the list: the sessions last banked on [day], newest
/// first.
final class CalculationSessionDay extends Equatable {
  /// The local calendar day, at midnight.
  final DateTime day;

  /// How the section is headed.
  final CalculationDayLabel label;

  /// The rows of the day's sessions, newest first; never empty.
  final List<CalculationSessionRow> rows;

  /// A section of [rows] banked on [day], headed by [label].
  const CalculationSessionDay({
    required this.day,
    required this.label,
    required this.rows,
  });

  @override
  List<Object?> get props => [day, label, rows];
}

/// What the Calculations tab shows.
sealed class CalculationSessionsState extends Equatable {
  /// Lets the states below be constant.
  const CalculationSessionsState();

  /// The sections last shown, or `null` before the first list arrived.
  List<CalculationSessionDay>? get days;

  /// The trimmed search query the sections are filtered by; `''` lists
  /// every session, so an empty [days] under a query means nothing
  /// matches, and under none that the phone holds no session.
  String get query;

  @override
  List<Object?> get props => [days, query];
}

/// The watch is starting; [lastKnownDays] stays on screen meanwhile.
final class CalculationSessionsLoading extends CalculationSessionsState {
  /// The sections shown before the restart, or `null` on the first start.
  final List<CalculationSessionDay>? lastKnownDays;

  @override
  final String query;

  /// Loading over [lastKnownDays], filtered by [query].
  const CalculationSessionsLoading({this.lastKnownDays, this.query = ''});

  @override
  List<CalculationSessionDay>? get days => lastKnownDays;
}

/// The phone's sessions, in sections by day; empty when there are none,
/// or when none matches [query].
final class CalculationSessionsLoaded extends CalculationSessionsState {
  @override
  final List<CalculationSessionDay> days;

  @override
  final String query;

  /// The sessions matching [query] as [days].
  const CalculationSessionsLoaded(this.days, {this.query = ''});
}

/// A row was tapped: the page pushes the calculator route with
/// [sessionId]. The bloc goes straight back to the state it was in.
final class CalculationSessionsOpening extends CalculationSessionsState {
  @override
  final List<CalculationSessionDay> days;

  /// The id of the session to open.
  final String sessionId;

  @override
  final String query;

  /// Opening [sessionId] while [days] stay on screen.
  const CalculationSessionsOpening(
    this.days, {
    required this.sessionId,
    this.query = '',
  });

  @override
  List<Object?> get props => [days, sessionId, query];
}

/// What a rename came to.
enum CalculationSessionRenameOutcome {
  /// The store took the name; the watch shows it.
  done,

  /// The name was empty once trimmed; nothing was written.
  emptyName,

  /// The store refused the name, or the session was already gone.
  failed,
}

/// The rename asked by [request] ended with [outcome]: its rename sheet closes,
/// or stays open with the reason. The bloc goes straight back to the state it
/// was in.
final class CalculationSessionsRenameEnded extends CalculationSessionsState {
  @override
  final List<CalculationSessionDay> days;

  @override
  final String query;

  /// The very event this answers, so that a sheet can tell the answer to its
  /// own last Save from the answer to any other one.
  final CalculationSessionRenamed request;

  /// How the rename ended.
  final CalculationSessionRenameOutcome outcome;

  /// The rename asked by [request] ended with [outcome] while [days] stay on
  /// screen.
  const CalculationSessionsRenameEnded(
    this.days, {
    required this.request,
    required this.outcome,
    this.query = '',
  });

  @override
  List<Object?> get props => [days, query, request, outcome];
}

/// The store refused to delete the session whose row reads [name], or the
/// session was already gone. The bloc goes straight back to the state it
/// was in.
final class CalculationSessionsDeleteFailed extends CalculationSessionsState {
  @override
  final List<CalculationSessionDay> days;

  @override
  final String query;

  /// What the row of the session reads.
  final String name;

  /// The delete of [name] failed while [days] stay on screen.
  const CalculationSessionsDeleteFailed(
    this.days, {
    required this.name,
    this.query = '',
  });

  @override
  List<Object?> get props => [days, query, name];
}

/// The watch failed; [lastKnownDays] stays on screen when there was one.
final class CalculationSessionsError extends CalculationSessionsState {
  /// The sections shown before the failure, or `null`.
  final List<CalculationSessionDay>? lastKnownDays;

  @override
  final String query;

  /// An error over [lastKnownDays], filtered by [query].
  const CalculationSessionsError({this.lastKnownDays, this.query = ''});

  @override
  List<CalculationSessionDay>? get days => lastKnownDays;
}
