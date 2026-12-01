// coverage:ignore-file

import 'package:powersync/powersync.dart';

/// Owns the PowerSync sync lifecycle and ties it to authentication.
///
/// The local database is opened during app bootstrap and is usable offline at
/// all times. Syncing with the backend, however, requires an authenticated
/// session, so the sign-in check [connect]s it once the user's data is known
/// to belong to them. The sign-out handler stops it after a sign-out and then
/// clears the synced data or keeps it, by what ended the session.
///
/// Implementations do not listen to authentication changes: the caller decides
/// when to connect and disconnect.
abstract class PowerSyncManager {
  /// The opened local PowerSync database.
  ///
  /// Use this to read and write data; PowerSync records local mutations whether
  /// or not a sync connection is currently active.
  PowerSyncDatabase get database;

  /// Starts syncing with the backend using the configured connector.
  ///
  /// Safe to call when already connected — implementations guard against
  /// establishing duplicate connections. Throws when it did not connect.
  Future<void> connect();

  /// Starts syncing like [connect], but keeps the rows and unsent edits that
  /// [disconnectKeepingData] left. The caller must be sure they belong to the
  /// user who connects: the manager does not check whose rows it keeps. A
  /// clear that failed earlier, or that [disconnectMarkingRowsForClear]
  /// asked for, still runs first.
  Future<void> connectKeepingData();

  /// Stops syncing and keeps the synced rows and the unsent edits. Does nothing
  /// when not connected. The next [connect] clears them first; only
  /// [connectKeepingData] keeps them.
  Future<void> disconnectKeepingData();

  /// Stops syncing and leaves the synced rows and the unsent edits on the
  /// phone, marked for a clear: the next [connect] and the next
  /// [connectKeepingData] both clear them first. Use it when the rows may
  /// belong to another user. Does nothing when no rows are left.
  Future<void> disconnectMarkingRowsForClear();

  /// Stops syncing and clears all synced data from the local database.
  ///
  /// Call this on sign-out so the next user does not inherit the previous
  /// user's synced rows.
  Future<void> disconnectAndClear();

  /// Stops syncing and deletes the synced data and the unsent edits, whatever
  /// the connection state is, and leaves the local-only tables alone.
  ///
  /// Unlike [disconnectAndClear], it does not skip the delete when the manager
  /// is not connected, and it throws when the delete fails. A later [connect]
  /// retries a failed delete first.
  Future<void> disconnectAndClearOrThrow();
}
