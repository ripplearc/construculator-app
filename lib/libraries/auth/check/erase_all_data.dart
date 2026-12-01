import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/retry_attempts.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_manager.dart';
import 'package:construculator/libraries/storage/interfaces/app_files_eraser.dart';
import 'package:construculator/libraries/storage/interfaces/owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/interfaces/storage_service.dart';
import 'package:construculator/libraries/storage/models/owner_record.dart';

/// "Erase all data on this phone", the last resort of the retry screen.
///
/// It is one queue item, so it starts only after every earlier run has
/// stopped. An erase that arrives while an earlier run is still hung is dropped
/// by the queue and the app asks for a restart, after which Erase can run.
///
/// The item closes the database, deletes the database files and the app's own
/// files, and clears the user space of the storage library, and leaves the
/// device space and the files of SDKs alone. A step that fails does not stop
/// the others, because Erase is the way out of a damaged database. A step that
/// times out does: the run is no longer current, so the later steps wait for the
/// restart. Only when all of them worked does it make one write to the owner
/// record, which also repairs a record that cannot be read, and forget the hung
/// runs. A failed step is rethrown after the others ran, and the owner record
/// stays as it was. A successful erase logs an error event, because Appendix D
/// of the sign-out design (CA-1297) asks for a Sentry error event for every
/// erase.
///
/// The state ends as [RestartRequired] whenever the erase ran, because the
/// database is closed and nothing may read data before a restart.
///
/// The caller shows a confirmation that names what is lost, including unsent
/// edits, before it calls [erase].
class EraseAllData {
  final AuthEventQueue _queue;
  final CheckFinishedState _state;
  final PowerSyncManager _powerSync;
  final AppFilesEraser _appFiles;
  final StorageService _userSpace;
  final OwnerRecordStorageService _ownerRecords;
  final RetryAttempts _attempts;
  final _logger = AppLogger().tag('EraseAllData');

  /// An erase that runs on [queue] and ends [state] as [RestartRequired].
  /// [attempts] forgets the hung runs once the erase worked.
  EraseAllData({
    required this._queue,
    required this._state,
    required this._powerSync,
    required this._appFiles,
    required this._userSpace,
    required this._ownerRecords,
    required this._attempts,
  });

  /// Erases everything and completes when the state is [RestartRequired].
  ///
  /// Does nothing unless the state is [Blocked], both when it is called and
  /// when the queue item starts, so an erase queued behind another one or
  /// behind a restart request does nothing. When the blocked state came with a
  /// signed-in user, the owner record is rewritten for that user with no flag,
  /// so the user keeps the session. Otherwise it is removed.
  Future<void> erase() async {
    if (_state.value is! Blocked) return;
    var didErase = false;
    await _queue.enqueueWithoutEvent(
      item: (run) async {
        final blocked = _state.value;
        if (blocked is! Blocked) return;
        didErase = true;
        await _eraseAll(run, blocked.userId);
      },
      settle: (_) async {
        if (didErase) _state.requireRestart();
      },
    );
  }

  Future<void> _eraseAll(QueueRun run, String? arrivingUserId) async {
    Object? firstFailure;
    StackTrace? firstStackTrace;
    for (final step in [
      _powerSync.disconnectAndClose,
      _appFiles.eraseAppFiles,
      _userSpace.clearAll,
    ]) {
      try {
        await run.step(step);
      } on Object catch (error, stackTrace) {
        firstFailure ??= error;
        firstStackTrace ??= stackTrace;
      }
    }
    if (firstFailure != null && firstStackTrace != null) {
      Error.throwWithStackTrace(firstFailure, firstStackTrace);
    }
    await run.step(
      () => arrivingUserId == null
          ? _ownerRecords.remove()
          : _ownerRecords.write(OwnerRecord(userId: arrivingUserId)),
    );
    await run.step(_attempts.forgetHungRuns);
    _logger.error('Erased all data on this phone');
  }
}
