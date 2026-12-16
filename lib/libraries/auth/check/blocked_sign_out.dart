import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/sign_out_handler.dart';
import 'package:construculator/libraries/auth/check/sign_out_intent.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// The Sign out button of the retry screen.
///
/// It logs out, then runs the sign-out handler as a queue item with the
/// delete intent, which deletes the local-only data. A delete that fails again
/// leaves the pending-delete flag set, so the next start finishes it.
///
/// Supabase ends the session before its sign-out call reaches the server, so a
/// logout that failed with no session left, for example offline, counts as
/// signed out. That logout may have stopped before it cleared the identity, so
/// it is repeated once and the repeat runs those steps. In the rare case that
/// the first logout had already reported the logout to analytics, the repeat
/// reports it again.
///
/// Afterwards the state is finished with nobody signed in, unless a session is
/// still current: then it stays [Blocked] for that user. When the queue still
/// holds a hung run, the delete item is skipped and the app asks for a restart
/// instead. The next start then finds the owner record without a delete flag.
class BlockedSignOut {
  final AuthManager _authManager;
  final AuthEventQueue _queue;
  final CheckFinishedState _state;
  final SignOutHandler _signOutHandler;
  final SupabaseWrapper _wrapper;
  final Duration _logoutTimeout;

  /// A sign-out that logs out with [authManager] and deletes through
  /// [signOutHandler] on [queue]. Each logout call gets [logoutTimeout] before
  /// it counts as failed.
  BlockedSignOut({
    required this._authManager,
    required this._queue,
    required this._state,
    required this._signOutHandler,
    required this._wrapper,
    required Duration logoutTimeout,
  }) : _logoutTimeout = logoutTimeout;

  /// Signs out and returns false when the user is still signed in after a
  /// failed logout, so the caller shows an error.
  ///
  /// Does nothing and returns false unless the state is [Blocked]. It returns
  /// true when the logout worked, or when it failed with no session left. The
  /// state can still stay [Blocked] after a true result when a session is
  /// current again once the delete ended.
  ///
  /// Do not call it while Retry or Erase runs. The logout runs outside the
  /// queue, so a running item can settle the state first, and then the
  /// delete is skipped.
  Future<bool> signOut() async {
    if (_state.value is! Blocked) return false;
    var logout = await _logoutWithTimeout();
    if (!logout.isSuccess && _wrapper.currentSession == null) {
      logout = await _logoutWithTimeout();
    }
    if (!logout.isSuccess && _wrapper.currentSession != null) return false;
    await _queue.enqueueWithoutEvent(
      item: (run) async {
        if (_state.value is! Blocked) return;
        await _signOutHandler.run(
          run,
          supabase.SignOutReason.userInitiated,
          intent: SignOutIntent.delete,
        );
      },
      settle: (_) => _settle(),
    );
    return true;
  }

  Future<AuthResult<void>> _logoutWithTimeout() =>
      _authManager.logout().timeout(
        _logoutTimeout,
        onTimeout: () => AuthResult.failure(AuthErrorType.timeout),
      );

  Future<void> _settle() async {
    if (_state.value is! Blocked) return;
    final userId = _wrapper.currentSession?.user.id;
    _state.settle(
      result: userId == null ? const FinishedNobodySignedIn() : Blocked(userId),
      isNewestEvent: true,
    );
  }
}
