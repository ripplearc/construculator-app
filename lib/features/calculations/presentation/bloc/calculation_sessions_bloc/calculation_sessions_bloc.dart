import 'dart:async';

import 'package:construculator/libraries/calculation/domain/entities/calculation_session.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'calculation_sessions_event.dart';
part 'calculation_sessions_state.dart';

/// The Calculations tab's list: the phone's sessions, newest first, in one
/// section per local calendar day, kept live over
/// [CalculationSessionRepository.watchSessions] so a tape banked in the
/// calculator shows up without a restart (UX Design Doc Section 1.6, term
/// 2.19, rule 4.13; Full Design Doc, "Detailed Design"; requirement R14).
///
/// A section is headed Today when its day is the clock's local day and by
/// its date otherwise, a session dated after today included (Section 1.6:
/// a card is "dated Today or by day"). The headings are worked out when a
/// list arrives, so a tab left open across midnight keeps them until the
/// next change to the list or the next restart. Each row is handed over
/// ready to show as a [CalculationSessionRow].
///
/// A tap asks the bloc to open a session: it answers
/// [CalculationSessionsOpening] for a session the list holds, so the page
/// pushes the calculator route with the session id, and goes straight back
/// to the state it was in. No other tap opens a session until
/// [CalculationSessionOpenEnded] says that route was left, or a restart
/// frees the taps.
class CalculationSessionsBloc
    extends Bloc<CalculationSessionsEvent, CalculationSessionsState> {
  final CalculationSessionRepository _repository;
  final Clock _clock;
  StreamSubscription<List<CalculationSession>>? _subscription;
  bool _isOpening = false;

  /// Creates the bloc over the history [repository], dating the sections
  /// from [clock].
  CalculationSessionsBloc({required this._repository, required this._clock})
    : super(const CalculationSessionsLoading()) {
    on<CalculationSessionsWatchStarted>(_onWatchStarted);
    on<CalculationSessionOpened>(_onOpened);
    on<CalculationSessionOpenEnded>(_onOpenEnded);
    on<_CalculationSessionsUpdated>(_onUpdated);
    on<_CalculationSessionsFailed>(_onFailed);
  }

  Future<void> _onWatchStarted(
    CalculationSessionsWatchStarted event,
    Emitter<CalculationSessionsState> emit,
  ) async {
    emit(CalculationSessionsLoading(lastKnownDays: state.days));
    _isOpening = false;
    final replaced = _subscription;
    _subscription = _repository.watchSessions().listen(
      (sessions) => add(_CalculationSessionsUpdated(sessions)),
      onError: (Object _, StackTrace _) =>
          add(const _CalculationSessionsFailed()),
    );
    await replaced?.cancel();
  }

  void _onUpdated(
    _CalculationSessionsUpdated event,
    Emitter<CalculationSessionsState> emit,
  ) {
    emit(CalculationSessionsLoaded(_byDay(event.sessions)));
  }

  void _onFailed(
    _CalculationSessionsFailed event,
    Emitter<CalculationSessionsState> emit,
  ) {
    emit(CalculationSessionsError(lastKnownDays: state.days));
  }

  void _onOpened(
    CalculationSessionOpened event,
    Emitter<CalculationSessionsState> emit,
  ) {
    final shown = state;
    final days = shown.days;
    if (days == null || _isOpening) return;
    final listed = days.any(
      (day) => day.rows.any((row) => row.sessionId == event.sessionId),
    );
    if (!listed) return;
    _isOpening = true;
    emit(CalculationSessionsOpening(days, sessionId: event.sessionId));
    emit(shown);
  }

  void _onOpenEnded(
    CalculationSessionOpenEnded event,
    Emitter<CalculationSessionsState> emit,
  ) {
    _isOpening = false;
  }

  List<CalculationSessionDay> _byDay(List<CalculationSession> sessions) {
    final today = _localDayOf(_clock.now());
    final rowsByDay = <DateTime, List<CalculationSessionRow>>{};
    for (final session in sessions) {
      rowsByDay
          .putIfAbsent(_localDayOf(session.lastCalculationAt), () => [])
          .add(_rowOf(session));
    }
    return [
      for (final MapEntry(key: day, value: rows) in rowsByDay.entries)
        CalculationSessionDay(
          day: day,
          label: day == today
              ? CalculationDayLabel.today
              : CalculationDayLabel.date,
          rows: List.unmodifiable(rows),
        ),
    ];
  }

  static CalculationSessionRow _rowOf(CalculationSession session) =>
      switch (session.resultText) {
        final resultText? => CalculationSessionRow(
          sessionId: session.id,
          name: session.title ?? resultText,
          isNotFinished: false,
        ),
        null => CalculationSessionRow(
          sessionId: session.id,
          name: switch (session.title) {
            final title? => title,
            null when session.typedTape.isEmpty => null,
            null => session.typedTape,
          },
          isNotFinished: true,
        ),
      };

  static DateTime _localDayOf(DateTime at) {
    final local = at.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
