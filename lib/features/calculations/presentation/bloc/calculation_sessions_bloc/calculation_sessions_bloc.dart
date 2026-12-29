import 'dart:async';

import 'package:construculator/libraries/calculation/domain/entities/calculation_session.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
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
/// a card is "dated Today or by day"). The headings are worked out from the
/// last list again at the clock's next local midnight, and whenever
/// [CalculationSessionsDayChecked] arrives, so a tab left open across
/// midnight heads yesterday's section by its date with no change to the
/// list. Each row is handed over ready to show as a
/// [CalculationSessionRow].
///
/// A tap asks the bloc to open a session: it answers
/// [CalculationSessionsOpening] for a session the list holds, so the page
/// pushes the calculator route with the session id, and goes straight back
/// to the state it was in. No other tap opens a session until
/// [CalculationSessionOpenEnded] says that route was left, or a restart
/// frees the taps.
///
/// A search is a local query over the sessions on this phone (Full Design
/// Doc, "Detailed Design", Apps: by title or result text, no project
/// filter): the sessions whose title or result text contains the query,
/// case-insensitively, in the same sections; the watch keeps feeding the
/// filtered list, so a session banked while a query is typed shows only
/// when it matches. A query typed while the watch has failed filters the
/// last list and keeps the error.
///
/// A rename gives the session the trimmed name, and refuses an empty one
/// before the store sees it. A name the row already reads is done with no
/// write, so a session with no title keeps none; while another rename of the
/// same session is still being written, the name is written all the same, so
/// the last Save wins. It ends in
/// [CalculationSessionsRenameEnded], then the state the bloc was in, so a
/// failed watch keeps its error; the new name reaches the list through the
/// watch.
///
/// A delete removes the session and its tape from this phone (Design
/// Appendices B: a session is never uploaded, so there is no server row to
/// keep), and the watch takes the row off the list and any search. One that
/// fails answers [CalculationSessionsDeleteFailed], then the state the bloc
/// was in; a session that is already gone is what the user asked for, so it
/// answers nothing.
class CalculationSessionsBloc
    extends Bloc<CalculationSessionsEvent, CalculationSessionsState> {
  final CalculationSessionRepository _repository;
  final Clock _clock;
  StreamSubscription<List<CalculationSession>>? _subscription;
  bool _isOpening = false;
  List<CalculationSession> _lastSessions = const [];
  Timer? _dayCheck;
  String _query = '';
  final List<String> _renamesInFlight = [];

  /// Creates the bloc over the history [repository], dating the sections
  /// from [clock].
  CalculationSessionsBloc({required this._repository, required this._clock})
    : super(const CalculationSessionsLoading()) {
    on<CalculationSessionsWatchStarted>(_onWatchStarted);
    on<CalculationSessionOpened>(_onOpened);
    on<CalculationSessionOpenEnded>(_onOpenEnded);
    on<CalculationSessionsDayChecked>(_onDayChecked);
    on<CalculationSessionsSearchChanged>(_onSearchChanged);
    on<CalculationSessionRenamed>(_onRenamed);
    on<CalculationSessionDeleted>(_onDeleted);
    on<_CalculationSessionsUpdated>(_onUpdated);
    on<_CalculationSessionsFailed>(_onFailed);
  }

  Future<void> _onWatchStarted(
    CalculationSessionsWatchStarted event,
    Emitter<CalculationSessionsState> emit,
  ) async {
    emit(
      CalculationSessionsLoading(lastKnownDays: state.days, query: state.query),
    );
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
    _lastSessions = event.sessions;
    _emitList(emit);
    _checkTheDayAtNextMidnight();
  }

  void _onDayChecked(
    CalculationSessionsDayChecked event,
    Emitter<CalculationSessionsState> emit,
  ) {
    if (state is! CalculationSessionsLoaded) return;
    _emitList(emit);
    _checkTheDayAtNextMidnight();
  }

  void _onSearchChanged(
    CalculationSessionsSearchChanged event,
    Emitter<CalculationSessionsState> emit,
  ) {
    _query = event.query.trim();
    if (state.days == null) return;
    if (state is CalculationSessionsError) {
      emit(
        CalculationSessionsError(lastKnownDays: _matchingDays, query: _query),
      );
      return;
    }
    _emitList(emit);
  }

  Future<void> _onRenamed(
    CalculationSessionRenamed event,
    Emitter<CalculationSessionsState> emit,
  ) async {
    final title = event.title.trim();
    if (title.isEmpty) {
      _endRename(emit, event, CalculationSessionRenameOutcome.emptyName);
      return;
    }
    final isUnchanged =
        !_renamesInFlight.contains(event.sessionId) &&
        _lastSessions.any(
          (session) =>
              session.id == event.sessionId && _rowOf(session).name == title,
        );
    if (isUnchanged) {
      _endRename(emit, event, CalculationSessionRenameOutcome.done);
      return;
    }
    _renamesInFlight.add(event.sessionId);
    try {
      final result = await _repository.renameSession(event.sessionId, title);
      _endRename(
        emit,
        event,
        result.isRight()
            ? CalculationSessionRenameOutcome.done
            : CalculationSessionRenameOutcome.failed,
      );
    } finally {
      _renamesInFlight.remove(event.sessionId);
    }
  }

  void _endRename(
    Emitter<CalculationSessionsState> emit,
    CalculationSessionRenamed request,
    CalculationSessionRenameOutcome outcome,
  ) {
    final shown = state;
    emit(
      CalculationSessionsRenameEnded(
        shown.days ?? const [],
        request: request,
        outcome: outcome,
        query: shown.query,
      ),
    );
    emit(shown);
  }

  Future<void> _onDeleted(
    CalculationSessionDeleted event,
    Emitter<CalculationSessionsState> emit,
  ) async {
    final result = await _repository.deleteSession(event.sessionId);
    final isGone = result.fold(
      (failure) =>
          failure is CalculatorFailure &&
          failure.errorType == CalculatorErrorType.notFound,
      (_) => true,
    );
    if (isGone) return;
    final shown = state;
    emit(
      CalculationSessionsDeleteFailed(
        shown.days ?? const [],
        name: event.name,
        query: shown.query,
      ),
    );
    emit(shown);
  }

  void _emitList(Emitter<CalculationSessionsState> emit) {
    emit(CalculationSessionsLoaded(_matchingDays, query: _query));
  }

  List<CalculationSessionDay> get _matchingDays =>
      _byDay(_matching(_lastSessions));

  void _checkTheDayAtNextMidnight() {
    _dayCheck?.cancel();
    final now = _clock.now().toLocal();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _dayCheck = Timer(
      nextMidnight.difference(now),
      () => add(const CalculationSessionsDayChecked()),
    );
  }

  List<CalculationSession> _matching(List<CalculationSession> sessions) {
    if (_query.isEmpty) return sessions;
    final needle = _query.toLowerCase();
    return [
      for (final session in sessions)
        if (_contains(session.title, needle) ||
            _contains(session.resultText, needle))
          session,
    ];
  }

  static bool _contains(String? text, String needle) =>
      text?.toLowerCase().contains(needle) ?? false;

  void _onFailed(
    _CalculationSessionsFailed event,
    Emitter<CalculationSessionsState> emit,
  ) {
    emit(
      CalculationSessionsError(lastKnownDays: state.days, query: state.query),
    );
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
    emit(
      CalculationSessionsOpening(
        days,
        sessionId: event.sessionId,
        query: shown.query,
      ),
    );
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
        // TODO: [CA-1603] A tape that ended in an error reads "Not finished"
        // until the bank stores the error words.
        // https://ripplearc.youtrack.cloud/issue/CA-1603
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
    _dayCheck?.cancel();
    await _subscription?.cancel();
    return super.close();
  }
}
