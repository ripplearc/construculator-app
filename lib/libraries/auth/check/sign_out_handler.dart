import 'package:construculator/libraries/auth/check/interfaces/sign_in_screen_navigator.dart';
import 'package:construculator/libraries/auth/check/sign_in_check.dart';
import 'package:construculator/libraries/auth/check/sign_out_intent.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/storage/interfaces/owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/local_data_delete_service.dart';
import 'package:construculator/libraries/storage/models/owner_record.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// Handles an auth event that carries no session, inside a queue item.
///
/// It stops syncing. When a session is active it then shows the sign-in
/// screen, waiting for the router up to a timeout, and ends the session, so no
/// open screen holds an object that is removed. A router that is too slow or
/// fails does not skip the end of the session. Last it acts by what ended the
/// session. A logout ([supabase.SignOutReason.userInitiated]), a sign-out that
/// left a delete flag, and a sign-out with no owner record run the shared
/// delete routine. Any other end of the session, such as an expired or
/// unreadable one, keeps every row and unsent edit on the phone and saves the
/// sign-out date, unless one is saved already. A later sign-in of another user
/// deletes the kept data first, so it never uploads under the wrong session.
/// Before anything else, a sign-out that names a reason or an intent clears the
/// Sentry breadcrumbs and the Sentry and analytics identity, including one the
/// app started with the handled intent. A failed clear is logged and does not
/// stop the rest. A session that ended by any reason other than a logout then
/// adds one breadcrumb that names the reason and holds no user data. An event
/// that names no reason and finds no owner record, such as the first event of a
/// start with nobody signed in, changes nothing.
///
/// A sign-out that the app started itself carries a [SignOutIntent], and the
/// handler follows it instead of the reason: delete runs the delete routine,
/// keep keeps the data, and handled does nothing because the item that started
/// the sign-out did the work. A delete flag still means delete, and with no
/// owner record there is nothing to keep, so the data is deleted.
class SignOutHandler {
  final SignInCheck _signInCheck;
  final OwnerRecordStorageService _ownerRecords;
  final LocalDataDeleteService _deleteService;
  final Future<void> Function() _clearIdentity;
  final SignInScreenNavigator _signInScreen;
  final Clock _clock;
  final Duration _routerTimeout;
  final _logger = AppLogger().tag('SignOutHandler');

  /// A handler that stops syncing and ends the session through [signInCheck]
  /// and shows the sign-in screen through [signInScreen], waiting at most
  /// [routerTimeout] for it. [clearIdentity] clears the Sentry breadcrumbs and
  /// the Sentry and analytics identity.
  SignOutHandler({
    required this._signInCheck,
    required this._ownerRecords,
    required this._deleteService,
    required this._clearIdentity,
    required this._signInScreen,
    required this._clock,
    required this._routerTimeout,
  });

  /// Handles a sign-out whose cause Supabase reports as [reason], or null when
  /// it reports none, and that the app started with [intent], or null when it
  /// did not. Throws [OwnerRecordUnreadableException] when the owner record
  /// cannot be read. Syncing is already stopped by then, and nothing is
  /// deleted or saved. The identity is already cleared only when the sign-out
  /// names a reason or an intent. A router that fails to show the sign-in
  /// screen is logged and does not stop the rest.
  Future<void> run(
    QueueRun run,
    supabase.SignOutReason? reason, {
    SignOutIntent? intent,
  }) async {
    final namesSignOut = reason != null || intent != null;
    if (namesSignOut) await _clearIdentityOrWarn(run);
    if (intent == SignOutIntent.handled) return;
    await run.step(_signInCheck.stopSyncing);
    final record = await _readOwnerRecord(run);
    if (record == null && !namesSignOut) return;
    if (!namesSignOut) await _clearIdentityOrWarn(run);
    if (intent == null && reason != supabase.SignOutReason.userInitiated) {
      _logger.info('The session ended (${reason?.name ?? 'no reason'})');
    }
    if (_signInCheck.isSessionActive) {
      await _showSignInScreen();
      _signInCheck.endSession();
    }
    if (record == null || _shouldDelete(reason, intent, record)) {
      await run.step(_deleteService.deleteLocalData);
      return;
    }
    if (record.signOutDate != null) return;
    await run.step(
      () => _ownerRecords.write(
        OwnerRecord(userId: record.userId, signOutDate: _clock.now()),
      ),
    );
  }

  Future<void> _clearIdentityOrWarn(QueueRun run) async {
    try {
      await run.step(_clearIdentity);
    } on QueueTimeoutException {
      rethrow;
    } on Object catch (error) {
      _logger.warning(
        'The Sentry and analytics identity was not cleared',
        error.runtimeType,
      );
    }
  }

  Future<void> _showSignInScreen() async {
    try {
      await _signInScreen.show().timeout(_routerTimeout);
    } on Object catch (error) {
      _logger.warning(
        'The sign-in screen did not show, it was too slow or the router failed',
        error.runtimeType,
      );
    }
  }

  Future<OwnerRecord?> _readOwnerRecord(QueueRun run) async =>
      switch (await run.step(_ownerRecords.read)) {
        OwnerRecordFound(:final record) => record,
        OwnerRecordAbsent() => null,
        OwnerRecordUnknown() => throw const OwnerRecordUnreadableException(),
      };

  bool _shouldDelete(
    supabase.SignOutReason? reason,
    SignOutIntent? intent,
    OwnerRecord record,
  ) =>
      record.pendingDelete != null ||
      (intent == null
          ? reason == supabase.SignOutReason.userInitiated
          : intent == SignOutIntent.delete);
}
