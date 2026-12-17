// coverage:ignore-file

/// Deletes the files the app itself keeps in its own storage, for the erase
/// of everything on the phone.
abstract class AppFilesEraser {
  /// Deletes the database files and every other file the app created in its
  /// own storage.
  ///
  /// It keeps the owner record, which the caller finishes in one write, and
  /// every file an SDK owns. A folder that does not exist is not an error. The
  /// first file that cannot be deleted throws.
  ///
  /// Call it only after `PowerSyncManager.disconnectAndClose` completes.
  Future<void> eraseAppFiles();
}
