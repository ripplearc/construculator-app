import 'package:construculator/libraries/auth/check/sign_in_check.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/storage/interfaces/owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/local_data_delete_service.dart';
import 'package:construculator/libraries/storage/models/owner_record.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// Handles an auth event that carries no session, inside a queue item.
///
/// It stops syncing, then acts by what ended the session. A logout
/// ([supabase.SignOutReason.userInitiated]), a sign-out that left a delete
/// flag, and a sign-out with no owner record run the shared delete routine.
/// Any other end of the session, such as an expired or unreadable one, keeps
/// every row and unsent edit on the phone and saves the sign-out date, unless
/// one is saved already. A later sign-in of another user deletes the kept data
/// first, so it never uploads under the wrong session. An event that names no
/// reason and finds no owner record, such as the first event of a start with
/// nobody signed in, changes nothing.
class SignOutHandler {
  final SignInCheck _signInCheck;
  final OwnerRecordStorageService _ownerRecords;
  final LocalDataDeleteService _deleteService;
  final Clock _clock;

  /// A handler that stops syncing through [signInCheck].
  SignOutHandler({
    required this._signInCheck,
    required this._ownerRecords,
    required this._deleteService,
    required this._clock,
  });

  /// Handles a sign-out whose cause Supabase reports as [reason], or null when
  /// it reports none. Throws [OwnerRecordUnreadableException] when the owner
  /// record cannot be read. Syncing is already stopped by then, and nothing is
  /// deleted or saved.
  Future<void> run(QueueRun run, supabase.SignOutReason? reason) async {
    await run.step(_signInCheck.stopSyncing);
    final record = await _readOwnerRecord(run);
    if (record == null && reason == null) return;
    if (record == null || _shouldDelete(reason, record)) {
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

  Future<OwnerRecord?> _readOwnerRecord(QueueRun run) async =>
      switch (await run.step(_ownerRecords.read)) {
        OwnerRecordFound(:final record) => record,
        OwnerRecordAbsent() => null,
        OwnerRecordUnknown() => throw const OwnerRecordUnreadableException(),
      };

  bool _shouldDelete(supabase.SignOutReason? reason, OwnerRecord record) =>
      reason == supabase.SignOutReason.userInitiated ||
      record.pendingDelete != null;
}
