import 'dart:async';

import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/sign_in_check.dart';
import 'package:construculator/libraries/auth/check/sign_out_handler.dart';
import 'package:construculator/libraries/auth/check/sign_out_intent.dart';
import 'package:construculator/libraries/auth/check/start_up_recovery.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/storage/local_data_delete_service.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_modular/flutter_modular.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// Takes every Supabase auth event, tells the check-finished state about it
/// and handles it on the queue.
///
/// An event for a user other than the connected one stops PowerSync at once,
/// before it joins the queue. An event with a session runs the [SignInCheck]. Every item ends
/// with a settle step that sets the state from what is true by then: no
/// session gives [FinishedNobodySignedIn], a session whose module is added and
/// connected gives [FinishedFor], anything else gives [Blocked].
///
/// Start-up recovery is the first item on the queue, right after the listener
/// is attached. It settles only when it fails, with [Blocked] when a session
/// is present or the owner record cannot be read, and [FinishedNobodySignedIn]
/// otherwise, unless an auth event is already waiting: then the state stays at
/// [Checking] and that event's item settles it. When recovery succeeds,
/// Supabase's first event settles. A failed
/// recovery runs again at the start of the next item, whatever the item is,
/// including a fresh sign-in. That retry never signs anyone out.
///
/// The [Blocked] rule for an unreadable owner record applies only when no auth
/// event is waiting. In the app an event is always waiting, because Supabase's
/// stream sends its last event again to a new listener before recovery ends.
/// So with no session the user sees the login screen first, and the retry that
/// runs after sign-in reads the owner record again. The state is [Blocked]
/// only if the owner is still unknown then.
///
/// An event with no session goes to the [SignOutHandler], which deletes or keeps
/// the local data by what ended the session, or by the intent that the app
/// recorded when it started the sign-out itself.
class AuthEventService implements Disposable {
  final SupabaseWrapper _wrapper;
  final AuthEventQueue _queue;
  final CheckFinishedState _state;
  final SignInCheck _signInCheck;
  final SignOutHandler _signOutHandler;
  final PendingSignOutIntent _signOutIntent;
  final StartUpRecovery _recovery;
  final _logger = AppLogger().tag('AuthEventService');

  StreamSubscription<supabase.AuthState>? _subscription;
  (supabase.AuthChangeEvent, String?, String?)? _lastEvent;
  Future<void> _lastItem = Future<void>.value();

  /// Completes when the item for the last accepted event has settled.
  @visibleForTesting
  Future<void> get idle => _lastItem;
  bool _isRecoveryPending = true;
  bool _hasAttemptedRecovery = false;
  bool _recoveryFoundOwnerRecordUnreadable = false;
  bool _isBlockedBySavedSessionWithoutSession = false;

  /// Starts listening to [wrapper] at once.
  AuthEventService({
    required this._wrapper,
    required this._queue,
    required this._state,
    required this._signInCheck,
    required this._signOutHandler,
    required this._signOutIntent,
    required this._recovery,
  }) {
    _subscription = _wrapper.onAuthStateChange.listen(
      _onEvent,
      onError: (Object error) =>
          _logger.warning('Error in auth state stream', error.runtimeType),
    );
    unawaited(
      _queue.enqueueWithoutEvent(item: _recover, settle: _settleRecovery),
    );
  }

  Future<void> _recover(QueueRun run) async {
    final isFirstAttempt = !_hasAttemptedRecovery;
    _hasAttemptedRecovery = true;
    try {
      await _recovery.run(run, isFirstAttempt: isFirstAttempt);
      _isRecoveryPending = false;
    } on OwnerRecordUnreadableException {
      _recoveryFoundOwnerRecordUnreadable = true;
      rethrow;
    }
  }

  Future<void> _settleRecovery(QueueOutcome outcome) async {
    if (outcome == QueueOutcome.completed) return;
    final signedInUserId = _wrapper.currentSession?.user.id;
    final hasNobody =
        signedInUserId == null && !_recoveryFoundOwnerRecordUnreadable;
    _recoveryFoundOwnerRecordUnreadable = false;
    _state.settle(
      result: hasNobody
          ? const FinishedNobodySignedIn()
          : Blocked(signedInUserId),
      isNewestEvent: _queue.newestEventNumber == 0,
    );
  }

  void _onEvent(supabase.AuthState event) {
    final session = event.session;
    final userId = session?.user.id;
    final key = (event.event, userId, session?.accessToken);
    if (key == _lastEvent) return;

    final intent = session == null ? _signOutIntent.take() : null;
    _stopSyncingForOtherUser(userId);
    _state.sessionEventArrived(
      userId: userId,
      sessionModuleAdded: _signInCheck.activeModuleUserId == userId,
    );
    if (_state.value is Blocked || _state.value is RestartRequired) return;
    _lastEvent = key;
    final number = _queue.numberNextEvent();
    _lastItem = _queue.enqueue(
      eventNumber: number,
      item: (run) => _handle(run, event, intent),
      settle: (outcome) => _settle(number, outcome),
    );
    unawaited(_lastItem);
  }

  void _stopSyncingForOtherUser(String? userId) {
    final connectedUserId = _signInCheck.activeModuleUserId;
    if (connectedUserId == null || userId == connectedUserId) return;
    if (userId == null) return;
    unawaited(
      _signInCheck.stopSyncing().onError<Object>(
        (error, _) => _logger.warning(
          'Could not disconnect PowerSync for a different user',
          error.runtimeType,
        ),
      ),
    );
  }

  Future<void> _handle(
    QueueRun run,
    supabase.AuthState event,
    SignOutIntent? intent,
  ) async {
    if (_isRecoveryPending) {
      try {
        await _recover(run);
      } on SavedSessionUnreadableException {
        if (_isFirstEventWithoutSession(event)) {
          _isBlockedBySavedSessionWithoutSession = true;
        }
        rethrow;
      }
    }
    final userId = event.session?.user.id;
    if (userId == null) {
      if (await _removeUnreadableSavedSessionOnFirstEvent(run, event.event)) {
        return;
      }
      final isLogout =
          event.signOutReason == supabase.SignOutReason.userInitiated;
      if (!isLogout && _wrapper.currentSession != null) return;
      await _signOutHandler.run(run, event.signOutReason, intent: intent);
      return;
    }
    await _signInCheck.run(
      run,
      userId: userId,
      // TODO: [CA-1496] Take a fresh sign-in from the mark the Supabase wrapper
      // sets, not from the event name.
      // https://ripplearc.youtrack.cloud/issue/CA-1496
      isFreshSignIn: _isFreshSignInEvent(event.event),
    );
  }

  Future<bool> _removeUnreadableSavedSessionOnFirstEvent(
    QueueRun run,
    supabase.AuthChangeEvent event,
  ) async {
    if (event != supabase.AuthChangeEvent.initialSession) return false;
    try {
      return await _recovery.removeUnreadableSavedSession(run);
    } on SavedSessionNotLoadedException {
      _isBlockedBySavedSessionWithoutSession = true;
      rethrow;
    } on SavedSessionUnreadableException {
      _isBlockedBySavedSessionWithoutSession = true;
      rethrow;
    }
  }

  bool _isFirstEventWithoutSession(supabase.AuthState event) =>
      event.session == null &&
      event.event == supabase.AuthChangeEvent.initialSession;

  bool _isFreshSignInEvent(supabase.AuthChangeEvent event) =>
      event == supabase.AuthChangeEvent.signedIn ||
      event == supabase.AuthChangeEvent.passwordRecovery;

  Future<void> _settle(int eventNumber, QueueOutcome outcome) async {
    final signedInUserId = _wrapper.currentSession?.user.id;
    final CheckState result;
    if (_isBlockedBySavedSessionWithoutSession) {
      _isBlockedBySavedSessionWithoutSession = false;
      result = Blocked(signedInUserId);
    } else if (signedInUserId == null) {
      result = const FinishedNobodySignedIn();
    } else if (outcome == QueueOutcome.completed &&
        _signInCheck.activeModuleUserId == signedInUserId) {
      result = FinishedFor(signedInUserId);
    } else {
      result = Blocked(signedInUserId);
    }
    _state.settle(result: result, isNewestEvent: _queue.isNewest(eventNumber));
  }

  @override
  void dispose() {
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) unawaited(subscription.cancel());
  }
}
