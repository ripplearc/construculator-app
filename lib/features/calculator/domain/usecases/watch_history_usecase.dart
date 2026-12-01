import 'package:construculator/features/calculator/domain/entities/history_entry.dart';
import 'package:construculator/libraries/calculation/domain/entities/calculation_session.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/tape.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';

/// Watches the calculator's history on this phone for the history stage
/// (UX Design Doc Section 1.6, rule 4.13): the signed-in user's sessions,
/// newest first, each with its banked tape restored under the preferences
/// in force (rule 4.14: a setting re-renders a stored value and never
/// changes it), now and after every bank, Undo, rename or delete.
///
/// A session whose tape the store cannot give back is left out of the
/// list: a card with no chips would say nothing a tap could restore.
class WatchHistoryUseCase {
  final CalculationSessionRepository _repository;
  final Clock _clock;

  /// Creates the use case over the repository that keeps the history and
  /// the clock the "Today" of a card is read by.
  WatchHistoryUseCase({required this._repository, required this._clock});

  /// The history under [preferences], newest first, now and after every
  /// change. A watch reads each tape once: a change reads only the
  /// sessions it brings or banks again, or whose tape was not given back.
  Stream<List<HistoryEntry>> call({
    required CalculatorPreferences preferences,
  }) {
    final restored = <String, ({DateTime bankedAt, Tape tape})>{};
    return _repository.watchSessions().asyncMap((sessions) async {
      final today = _clock.now();
      final tapes = await Future.wait([
        for (final session in sessions)
          _tapeOf(session, preferences: preferences, restored: restored),
      ]);
      final listed = {for (final session in sessions) session.id};
      restored.removeWhere((id, _) => !listed.contains(id));
      return [
        for (final (index, session) in sessions.indexed)
          if (tapes[index] case final tape?)
            HistoryEntry(
              session: session,
              tape: tape,
              isToday: _isSameDay(session.lastCalculationAt, today),
            ),
      ];
    });
  }

  Future<Tape?> _tapeOf(
    CalculationSession session, {
    required CalculatorPreferences preferences,
    required Map<String, ({DateTime bankedAt, Tape tape})> restored,
  }) async {
    final known = restored[session.id];
    if (known != null && known.bankedAt == session.lastCalculationAt) {
      return known.tape;
    }
    final answer = await _repository.restoreTape(
      session.id,
      preferences: preferences,
    );
    return answer.fold((_) => null, (tape) {
      restored[session.id] = (bankedAt: session.lastCalculationAt, tape: tape);
      return tape;
    });
  }

  static bool _isSameDay(DateTime banked, DateTime today) {
    final local = banked.toLocal();
    final now = today.toLocal();
    return local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
  }
}
