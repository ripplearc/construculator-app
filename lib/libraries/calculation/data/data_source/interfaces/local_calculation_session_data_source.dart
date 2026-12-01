// coverage:ignore-file
import 'package:construculator/libraries/calculation/data/models/calculation_session_dto.dart';
import 'package:construculator/libraries/calculation/data/models/calculation_tape_dto.dart';

/// The calculator's history on this phone: the rows of the local-only
/// `calculator_sessions` and `calculator_tapes` tables (Design Appendices
/// B and E). Every method throws what the store throws; the repository
/// turns that into a failure.
abstract class LocalCalculationSessionDataSource {
  /// The sessions [creatorUserId] banked, newest first, now and after
  /// every change.
  Stream<List<CalculationSessionDto>> watchSessions(String creatorUserId);

  /// The session called [id] that [creatorUserId] banked, or `null` when
  /// there is none or another user banked it.
  Future<CalculationSessionDto?> fetchSessionById(
    String creatorUserId,
    String id,
  );

  /// The tape of the session called [sessionId], or `null` when there is
  /// none.
  Future<CalculationTapeDto?> fetchTapeBySessionId(String sessionId);

  /// The tapes of the sessions called [sessionIds], read in one query; a
  /// session with no tape has none in the list, and no ids read nothing.
  Future<List<CalculationTapeDto>> fetchTapesBySessionIds(
    List<String> sessionIds,
  );

  /// Writes [session] and its [tape] in one transaction, then keeps
  /// [session] and prunes the oldest of the user's other sessions, so the
  /// number kept is left in all. Nothing is written when a step fails, and
  /// an id already stored is refused.
  Future<void> insertSession(
    CalculationSessionDto session,
    CalculationTapeDto tape,
  );

  /// Gives the session called [id] that [creatorUserId] banked the
  /// [title], stamped [updatedAt]; `false` when there is no such session
  /// or another user banked it.
  Future<bool> renameSession(
    String creatorUserId,
    String id,
    String title,
    DateTime updatedAt,
  );

  /// Removes the session called [id] that [creatorUserId] banked, and its
  /// tape; `false` when there is no such session or another user banked
  /// it.
  Future<bool> deleteSession(String creatorUserId, String id);

  /// The sessions of [creatorUserId] whose title or result text contains
  /// [query], newest first, at most [limit] (twenty when not given).
  Future<List<CalculationSessionDto>> searchSessions(
    String creatorUserId,
    String query, {
    int limit = 20,
  });

  /// Ends every watch handed out.
  Future<void> dispose();
}
