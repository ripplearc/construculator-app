import 'package:construculator/libraries/auth/check/kept_data_limit_service.dart';
import 'package:construculator/libraries/auth/check/sign_out_handler.dart';
import 'package:construculator/libraries/auth/check/sign_out_intent.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/errors/expected_exception.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/storage/interfaces/owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/local_data_delete_service.dart';
import 'package:construculator/libraries/storage/models/owner_record.dart';
import 'package:construculator/libraries/supabase/data/saved_session_read.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:flutter/services.dart';

/// Thrown when the saved session cannot be read, so recovery neither deletes
/// nor saves a sign-out date.
class SavedSessionUnreadableException implements ExpectedException {
  /// An error for a read that returned [SavedSessionUnknown].
  const SavedSessionUnreadableException();

  @override
  String toString() =>
      'SavedSessionUnreadableException: the saved session could not be read';
}

/// Thrown when the saved session reads fine but Supabase sent a first event
/// with no session. That is a temporary failure: nobody is signed out.
class SavedSessionNotLoadedException implements ExpectedException {
  /// An error for a readable saved session that Supabase did not load.
  const SavedSessionNotLoadedException();

  @override
  String toString() =>
      'SavedSessionNotLoadedException: a readable saved session was not loaded';
}

/// Thrown when a saved session that cannot be read could not be removed either.
///
/// The session storage has already reported the cause.
class SavedSessionNotRemovedException implements ExpectedException {
  /// An error for a removal that failed.
  const SavedSessionNotRemovedException();

  @override
  String toString() =>
      'SavedSessionNotRemovedException: the saved session was not removed';
}

/// Finishes what a crash stopped, at every app start, before any feature reads
/// data.
///
/// After a logout there is no session, so no auth event arrives and the
/// sign-in check never runs. Recovery reads the saved session through the
/// storage object Supabase uses and acts on the owner record. It runs inside a
/// queue item, and it never sets a finished value when a session is saved:
/// Supabase's own first event does.
class StartUpRecovery {
  final OwnerRecordStorageService _ownerRecords;
  final LocalDataDeleteService _deleteService;
  final SupabaseWrapper _wrapper;
  final SignOutHandler _signOutHandler;
  final PendingSignOutIntent _signOutIntent;
  final Clock _clock;
  final KeptDataLimitService _keptDataLimit;
  final Duration _removalPollInterval;
  final _logger = AppLogger().tag('StartUpRecovery');
  bool _didSignOut = false;
  Future<StartClockReading>? _clockAtStart;

  /// Recovery that reads [wrapper] and finishes deletes with [deleteService].
  /// [clock] gives the sign-out date it saves, and [keptDataLimit] says when
  /// kept data is too old to stay.
  ///
  /// It asks [wrapper] at a fixed interval (50 ms by default) whether a
  /// refreshed token has reached the saved session before its own sign-out,
  /// and whether Supabase has removed the saved session after it.
  StartUpRecovery({
    required this._ownerRecords,
    required this._deleteService,
    required this._wrapper,
    required this._signOutHandler,
    required this._signOutIntent,
    required this._clock,
    required this._keptDataLimit,
    this._removalPollInterval = const Duration(milliseconds: 50),
  });

  /// Runs recovery during [run].
  ///
  /// A logout flag with a saved session that is the current session is signed
  /// out only when [isFirstAttempt] is true. A retry never signs out, because
  /// the saved session may belong to someone who signed in since: it only
  /// finishes the delete, and finishes it after this object's own sign-out
  /// when that sign-out left the saved session behind. A saved value that is
  /// not a session counts as no session for the flag.
  ///
  /// Supabase refreshes an old token at start-up and saves the new one in a
  /// listener nobody awaits, so the saved token of the current user can be
  /// older than the current token for a moment. Before it compares the two
  /// tokens, recovery reads the saved session again until that user's saved
  /// token matches the current one. A saved session of another user is not
  /// waited for.
  ///
  /// Supabase ends the session in memory before its sign-out call reaches the
  /// server. So a sign-out error with no session left is an offline sign-out
  /// that still ended the session: recovery logs a warning and finishes the
  /// delete, and rethrows any error while a session is still current.
  ///
  /// With no flag and no saved session, recovery saves today as the sign-out
  /// date, unless a date is already saved. A saved value that is not a session
  /// counts as no session.
  ///
  /// It also checks the clock once per app run and saves the time of this
  /// start. With no flag set and no saved value of any kind, a sign-out date
  /// that lies after now is lowered to now when the clock can be trusted. Kept
  /// data whose sign-out date is more than the limit old is deleted only when
  /// the clock can be trusted at this start and no session is current.
  ///
  /// Throws when the owner record or the saved session cannot be read, or when
  /// a step fails or times out; the flag then stays set for the next attempt.
  Future<void> run(QueueRun run, {required bool isFirstAttempt}) async {
    final clockAtStart = await run.step(_readClockOnce);
    final record = await _readOwnerRecord(run);
    if (record == null) return;
    final saved = await _readSavedSession(run);
    final pendingDelete = record.pendingDelete;
    if (pendingDelete == null) {
      await _saveMissingSignOutDate(run, record, saved);
      await _enforceKeptDataLimit(run, record, saved, clockAtStart);
      return;
    }
    if (_isLogoutWithSavedSession(pendingDelete, saved)) {
      await _signOutThenDelete(
        run,
        saved as SavedSessionFound,
        isFirstAttempt: isFirstAttempt,
      );
      return;
    }
    await run.step(
      () => _deleteService.deleteLocalData(
        arrivingUserId: _arrivingUserWithSavedSession(pendingDelete, saved),
      ),
    );
  }

  /// Handles Supabase's first event when it carries no session.
  ///
  /// A saved value that cannot be read as a session is removed, and the
  /// sign-out date is saved so the kept-data limit can start. Nothing is
  /// signed out and no auth event follows, because no session exists in
  /// memory. Returns whether it removed such a value; it removes nothing when a
  /// session has been current since the read, because a fresh sign-in may have
  /// saved over the value. Throws
  /// [SavedSessionNotLoadedException] when the value reads fine, and
  /// [SavedSessionUnreadableException] when the read fails: both are temporary
  /// failures that remove and save nothing. Throws
  /// [SavedSessionNotRemovedException] when the removal fails.
  Future<bool> removeUnreadableSavedSession(QueueRun run) async {
    switch (await _readSavedSession(run)) {
      case SavedSessionFound(isReadableSession: true):
        throw const SavedSessionNotLoadedException();
      case SavedSessionFound():
        if (_wrapper.currentSession != null) return false;
        await _removeSavedSession(run);
        final record = await _readOwnerRecord(run);
        if (record != null && record.pendingDelete == null) {
          await _signOutHandler.run(run, null, intent: SignOutIntent.keep);
        }
        return true;
      case _:
        return false;
    }
  }

  Future<void> _removeSavedSession(QueueRun run) async {
    try {
      await run.step(_wrapper.removeSavedSession);
    } on PlatformException {
      throw const SavedSessionNotRemovedException();
    }
  }

  Future<OwnerRecord?> _readOwnerRecord(QueueRun run) async =>
      switch (await run.step(_ownerRecords.read)) {
        OwnerRecordFound(:final record) => record,
        OwnerRecordAbsent() => null,
        OwnerRecordUnknown() => throw const OwnerRecordUnreadableException(),
      };

  Future<SavedSessionRead> _readSavedSession(QueueRun run) async {
    final saved = await run.step(_wrapper.readSavedSession);
    if (saved is SavedSessionUnknown) {
      throw const SavedSessionUnreadableException();
    }
    return saved;
  }

  Future<void> _saveMissingSignOutDate(
    QueueRun run,
    OwnerRecord record,
    SavedSessionRead saved,
  ) async {
    if (_hasSession(saved) ||
        record.pendingDelete != null ||
        record.signOutDate != null) {
      return;
    }
    await run.step(
      () => _ownerRecords.write(
        OwnerRecord(userId: record.userId, signOutDate: _clock.now()),
      ),
    );
  }

  bool _hasSession(SavedSessionRead saved) =>
      saved is SavedSessionFound && saved.isReadableSession;

  Future<StartClockReading> _readClockOnce() =>
      _clockAtStart ??= _keptDataLimit.recordStartAndCheckClock();

  Future<void> _enforceKeptDataLimit(
    QueueRun run,
    OwnerRecord record,
    SavedSessionRead saved,
    StartClockReading clockAtStart,
  ) async {
    final signOutDate = record.signOutDate;
    if (saved is! SavedSessionAbsent || signOutDate == null) return;
    final reading = StartClockReading(
      now: _clock.now().toUtc(),
      isTrusted: clockAtStart.isTrusted,
    );
    final clamped = _keptDataLimit.clampSignOutDate(signOutDate, reading);
    if (clamped != signOutDate) {
      await run.step(
        () => _ownerRecords.write(
          OwnerRecord(userId: record.userId, signOutDate: clamped),
        ),
      );
      return;
    }
    if (!_keptDataLimit.isExpired(signOutDate, reading) ||
        _wrapper.currentSession != null) {
      return;
    }
    await run.step(_deleteService.deleteLocalData);
  }

  Future<void> _signOutThenDelete(
    QueueRun run,
    SavedSessionFound saved, {
    required bool isFirstAttempt,
  }) async {
    final currentSession = _wrapper.currentSession;
    final isLeftoverOfOwnSignOut = _didSignOut && currentSession == null;
    try {
      if (isFirstAttempt && currentSession != null) {
        // TODO: [CA-1496] Skip the sign-out once a link attempt has started,
        // because a sign-out deletes the code verifier the link needs.
        // https://ripplearc.youtrack.cloud/issue/CA-1496
        final savedToken = await run.step(
          () => _untilSavedTokenSettles(
            run,
            saved,
            currentUserId: currentSession.user.id,
            currentToken: currentSession.accessToken,
          ),
        );
        if (currentSession.accessToken != savedToken) {
          _logger.warning('Not signing out: the saved session is not current');
          return;
        }
        _signOutIntent.set(SignOutIntent.handled);
        await _signOut(run);
      } else if (!isLeftoverOfOwnSignOut) {
        _logger.warning(
          isFirstAttempt
              ? 'Not signing out: there is no current session'
              : 'Not signing out: this is a retry',
        );
        return;
      }
      await run.step(() => _untilSavedSessionRemoved(run));
    } finally {
      _signOutIntent.clear();
    }
    await _signOutHandler.run(run, null, intent: SignOutIntent.delete);
  }

  Future<void> _signOut(QueueRun run) async {
    _didSignOut = true;
    try {
      await run.step(_wrapper.signOut);
    } on QueueTimeoutException {
      rethrow;
    } on Object catch (error) {
      if (_wrapper.currentSession != null) rethrow;
      _logger.warning(
        'Sign-out call failed after the session ended',
        error.runtimeType,
      );
    }
  }

  Future<String?> _untilSavedTokenSettles(
    QueueRun run,
    SavedSessionFound saved, {
    required String currentUserId,
    required String currentToken,
  }) async {
    var latest = saved;
    while (run.isCurrent &&
        latest.userId == currentUserId &&
        latest.accessToken != currentToken) {
      await _pause();
      final read = await _wrapper.readSavedSession();
      if (read is SavedSessionUnknown) {
        throw const SavedSessionUnreadableException();
      }
      if (read is! SavedSessionFound) return null;
      latest = read;
    }
    return latest.accessToken;
  }

  Future<void> _pause() =>
      Future.delayed(_removalPollInterval); // ignore: no_direct_instantiation

  Future<void> _untilSavedSessionRemoved(QueueRun run) async {
    while (run.isCurrent) {
      final saved = await _wrapper.readSavedSession();
      if (saved is SavedSessionUnknown) {
        throw const SavedSessionUnreadableException();
      }
      if (saved is SavedSessionAbsent) return;
      await _pause();
    }
  }

  bool _isLogoutWithSavedSession(PendingDelete flag, SavedSessionRead saved) =>
      flag.kind == PendingDeleteKind.logoutOrNoOwnerRecord &&
      saved is SavedSessionFound &&
      saved.isReadableSession;

  String? _arrivingUserWithSavedSession(
    PendingDelete flag,
    SavedSessionRead saved,
  ) {
    final arrivingUserId = flag.arrivingUserId;
    if (arrivingUserId == null || saved is! SavedSessionFound) return null;
    return saved.userId == arrivingUserId ? arrivingUserId : null;
  }
}
