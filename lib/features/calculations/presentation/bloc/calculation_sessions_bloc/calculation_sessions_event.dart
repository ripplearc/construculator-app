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

final class _CalculationSessionsUpdated extends CalculationSessionsEvent {
  final List<CalculationSession> sessions;

  const _CalculationSessionsUpdated(this.sessions);

  @override
  List<Object?> get props => [sessions];
}

final class _CalculationSessionsFailed extends CalculationSessionsEvent {
  const _CalculationSessionsFailed();
}
