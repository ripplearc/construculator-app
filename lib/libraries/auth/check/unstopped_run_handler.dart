import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/retry_attempts.dart';

/// What the app does when the queue finds that an action which timed out is
/// still running.
///
/// Nothing may use the database while that action can still write to it, so
/// the app asks for a restart. The hung run is also counted on the phone, so
/// the retry screen still offers Erase after the restart.
class UnstoppedRunHandler {
  final CheckFinishedState _state;
  final RetryAttempts _attempts;
  bool _isCounted = false;

  /// A handler that asks [state] for a restart and counts the run in
  /// [attempts].
  UnstoppedRunHandler({required this._state, required this._attempts});

  /// Asks for a restart at once, and completes when the hung run is counted.
  ///
  /// The queue calls it for every item it drops while the action is still
  /// running, and the run is counted only the first time.
  Future<void> handle() {
    _state.requireRestart();
    // ignore: no_direct_instantiation, reason: an already finished future, not a service
    if (_isCounted) return Future<void>.value();
    _isCounted = true;
    return _attempts.recordHungRun();
  }
}
