import 'dart:async';

import 'package:construculator/libraries/calculation/domain/entities/calculation_session.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/models/chip.dart';
import 'package:construculator/libraries/calculator_engine/tape.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// An in-memory [CalculationSessionRepository] for BLoC and widget tests
/// that answers as the real one does: the sessions in a list ordered by
/// their last bank, newest first, every banked tape kept so it can be
/// restored, ids minted in order, and a watch that emits now, after every
/// write and after every change of who is signed in.
///
/// As the real repository, it keeps [keptSessions] of a user's sessions,
/// the one just banked among them, a search answers at most [searchLimit],
/// and only the signed-in user's sessions are listed, searched or found by
/// id: nobody signed in is `notSignedIn` and another user's session is
/// `notFound`. Set [signedIn] false or [creatorUserId] to another user to
/// sign out or in, [writeFailure] to refuse every write with it; [now]
/// stamps the writes.
class FakeCalculationSessionRepository implements CalculationSessionRepository {
  /// How many of a user's sessions are kept, as the local store keeps.
  static const int keptSessions = 50;

  /// How many sessions a search answers at most, as the local store does.
  static const int searchLimit = 20;

  /// Every user's sessions as banked, the newest last bank first.
  final List<CalculationSession> sessions = [];

  /// The tape of each session, by session id.
  final Map<String, Tape> tapes = {};

  /// The failure every write answers when set.
  Failure? writeFailure;

  /// What a write is stamped with.
  DateTime now = DateTime.utc(2026, 1, 1);

  /// How many times [bankSession] was called.
  int bankCallCount = 0;

  final _changes = StreamController<void>.broadcast();
  var _nextId = 0;
  var _signedIn = true;
  var _creatorUserId = 'user-1';

  /// Whether a user is signed in; a bank, a search, and a read, rename,
  /// restore or delete by id are refused as `notSignedIn` otherwise, and
  /// the watch lists nothing. A change reaches every open watch.
  bool get signedIn => _signedIn;

  set signedIn(bool value) {
    _signedIn = value;
    _notify();
  }

  /// The signed-in user: named on a banked session, and the one whose
  /// sessions are listed, searched and found by id. A change reaches every
  /// open watch.
  String get creatorUserId => _creatorUserId;

  set creatorUserId(String value) {
    _creatorUserId = value;
    _notify();
  }

  /// Forgets every session and tape and every counter; keeps the flags.
  void reset() {
    sessions.clear();
    tapes.clear();
    bankCallCount = 0;
    _nextId = 0;
  }

  @override
  Stream<List<CalculationSession>> watchSessions() =>
      Stream<List<CalculationSession>>.multi((controller) {
        List<CalculationSession> current() =>
            signedIn ? List.unmodifiable(_mine) : const [];
        controller.add(current());
        final subscription = _changes.stream.listen(
          (_) => controller.add(current()),
          onDone: controller.close,
        );
        controller.onCancel = subscription.cancel;
      });

  @override
  Future<Either<Failure, CalculationSession>> bankSession(
    Tape tape, {
    String? title,
  }) async {
    bankCallCount++;
    if (!signedIn) return _notSignedIn();
    if (writeFailure case final failure?) return Left(failure);
    final answer = switch (tape.chips.lastOrNull) {
      final ResultChip answer => answer,
      _ => null,
    };
    final session = CalculationSession(
      id: 'session-${++_nextId}',
      creatorUserId: creatorUserId,
      title: title,
      resultText: answer == null
          ? null
          : tape.formatter.format(answer.value, typed: answer.typed),
      result: answer?.value,
      createdAt: now,
      updatedAt: now,
      lastCalculationAt: now,
    );
    final place = sessions.indexWhere(
      (stored) => !stored.lastCalculationAt.isAfter(now),
    );
    sessions.insert(place == -1 ? sessions.length : place, session);
    tapes[session.id] = tape;
    final others = _mine.where((stored) => stored.id != session.id);
    for (final pruned in others.skip(keptSessions - 1).toList()) {
      sessions.remove(pruned);
      tapes.remove(pruned.id);
    }
    _notify();
    return Right(session);
  }

  @override
  Future<Either<Failure, CalculationSession>> getSession(String id) async {
    if (!signedIn) return _notSignedIn();
    final session = _find(id);
    return session == null ? _notFound() : Right(session);
  }

  @override
  Future<Either<Failure, Tape>> restoreTape(
    String id, {
    required CalculatorPreferences preferences,
  }) async {
    if (!signedIn) return _notSignedIn();
    final tape = _find(id) == null ? null : tapes[id];
    if (tape == null) return _notFound();
    return Right(
      Tape(
        chips: tape.chips,
        preferences: preferences,
      ).withTooLargeResultsMarked,
    );
  }

  @override
  Future<Either<Failure, void>> renameSession(String id, String title) async {
    if (!signedIn) return _notSignedIn();
    if (writeFailure case final failure?) return Left(failure);
    final session = _find(id);
    if (session == null) return _notFound();
    sessions[sessions.indexOf(session)] = session.copyWith(
      title: () => title,
      updatedAt: now,
    );
    _notify();
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> deleteSession(String id) async {
    if (!signedIn) return _notSignedIn();
    if (writeFailure case final failure?) return Left(failure);
    final session = _find(id);
    if (session == null) return _notFound();
    sessions.remove(session);
    tapes.remove(id);
    _notify();
    return const Right(null);
  }

  @override
  Future<Either<Failure, List<CalculationSession>>> search(String query) async {
    if (!signedIn) return _notSignedIn();
    final needle = query.toLowerCase();
    return Right(
      _mine
          .where(
            (session) =>
                (session.title?.toLowerCase().contains(needle) ?? false) ||
                (session.resultText?.toLowerCase().contains(needle) ?? false),
          )
          .take(searchLimit)
          .toList(),
    );
  }

  @override
  void dispose() => unawaited(_changes.close());

  Iterable<CalculationSession> get _mine =>
      sessions.where((session) => session.creatorUserId == creatorUserId);

  CalculationSession? _find(String id) =>
      _mine.where((session) => session.id == id).firstOrNull;

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  static Left<Failure, T> _notFound<T>() =>
      const Left(CalculatorFailure(errorType: CalculatorErrorType.notFound));

  static Left<Failure, T> _notSignedIn<T>() =>
      const Left(CalculatorFailure(errorType: CalculatorErrorType.notSignedIn));
}
