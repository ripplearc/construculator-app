import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/retry_attempts.dart';
import 'package:construculator/libraries/auth/check/sign_in_check.dart';
import 'package:construculator/libraries/auth/check/start_up_recovery.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/storage/interfaces/owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/models/owner_record.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';

/// The Retry button of the retry screen.
///
/// A retry is a new queue item, so it starts only after the old run has
/// stopped. It runs start-up recovery in its retry mode, which finishes a
/// pending delete, saves a missing sign-out date and never signs out, and then
/// the sign-in check. It never signs out a session itself: only the no-record
/// branch of the sign-in check it runs may.
class BlockedRetry {
  final AuthEventQueue _queue;
  final CheckFinishedState _state;
  final OwnerRecordStorageService _ownerRecords;
  final StartUpRecovery _recovery;
  final SignInCheck _signInCheck;
  final SupabaseWrapper _wrapper;
  final RetryAttempts _attempts;
  final _logger = AppLogger().tag('BlockedRetry');

  /// A retry that runs on [queue] and settles [state].
  BlockedRetry({
    required this._queue,
    required this._state,
    required this._ownerRecords,
    required this._recovery,
    required this._signInCheck,
    required this._wrapper,
    required this._attempts,
  });

  /// Runs one retry and completes when its settle step has ended.
  ///
  /// Does nothing unless the state is [Blocked]. A retry that fails or hangs is
  /// counted by [RetryAttempts] and leaves the state [Blocked]; one that
  /// finishes the check sets the finished value.
  Future<void> retry() async {
    if (_state.value is! Blocked) return;
    await _queue.enqueueWithoutEvent(
      item: (run) async {
        if (_state.value is! Blocked) return;
        final flag = await _readFlag(run);
        await _recovery.run(run, isFirstAttempt: false);
        // TODO: [CA-1496] Take freshness from the mark the Supabase wrapper
        // sets, so a sign-in whose flag could not be written is not signed out.
        // https://ripplearc.youtrack.cloud/issue/CA-1496
        await _checkSession(run, isFreshSignIn: _isArrival(flag));
      },
      settle: _settle,
    );
  }

  /// Whether the retry screen offers Erase for the current blocked state: after
  /// two failed retries, or when a run has hung on this phone.
  ///
  /// False unless the state is [Blocked]. The saved hung-run count is checked
  /// before the owner record is read, so a hung read cannot hide the offer. An
  /// owner record that cannot be read counts as having no flag.
  Future<bool> shouldOfferErase() async {
    final blocked = _state.value;
    if (blocked is! Blocked) return false;
    if (await _attempts.hasHungRuns()) return true;
    return _attempts.shouldOfferErase(
      userId: blocked.userId,
      flag: await _currentFlag(),
    );
  }

  Future<PendingDelete?> _currentFlag() async {
    try {
      return switch (await _ownerRecords.read()) {
        OwnerRecordFound(:final record) => record.pendingDelete,
        _ => null,
      };
    } on Object catch (error, stackTrace) {
      _logger.warning(
        'Could not read the owner record flag',
        error.runtimeType,
        stackTrace,
      );
      return null;
    }
  }

  Future<PendingDelete?> _readFlag(QueueRun run) async =>
      switch (await run.step(_ownerRecords.read)) {
        OwnerRecordFound(:final record) => record.pendingDelete,
        _ => null,
      };

  bool _isArrival(PendingDelete? flag) =>
      flag?.kind == PendingDeleteKind.arrivalOfNewUser;

  Future<void> _checkSession(
    QueueRun run, {
    required bool isFreshSignIn,
  }) async {
    final userId = _wrapper.currentSession?.user.id;
    if (userId == null) return;
    await _signInCheck.run(run, userId: userId, isFreshSignIn: isFreshSignIn);
  }

  Future<void> _settle(QueueOutcome outcome) async {
    if (_state.value is! Blocked) return;
    final userId = _wrapper.currentSession?.user.id;
    final isDone =
        outcome == QueueOutcome.completed &&
        (userId == null || _signInCheck.activeModuleUserId == userId);
    if (isDone) {
      _state.settle(
        result: userId == null
            ? const FinishedNobodySignedIn()
            : FinishedFor(userId),
        isNewestEvent: true,
      );
      await _attempts.forgetHungRuns();
      return;
    }
    _state.settle(result: Blocked(userId), isNewestEvent: true);
    if (outcome == QueueOutcome.timedOut) await _attempts.recordHungRun();
    await _attempts.recordFailure(userId: userId, flag: await _currentFlag());
  }
}
