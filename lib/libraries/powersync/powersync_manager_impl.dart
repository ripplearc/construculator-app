import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_manager.dart';
import 'package:powersync/powersync.dart';

/// Lifecycle state of the sync connection.
enum _SyncState {
  /// No sync connection, and no synced rows left in local SQLite.
  disconnected,

  /// A sync connection is established.
  connected,

  /// The connection is down after a clear that failed, so the previous user's
  /// synced rows are still in local SQLite and must be cleared before any new
  /// connection.
  clearPending,

  /// The connection was stopped on purpose and the rows and unsent edits were
  /// kept. Only the same user may connect again without a clear.
  keptRows,

  /// The database was closed on purpose. Nothing may use it until the app
  /// restarts.
  closed,
}

/// Default [PowerSyncManager]. It connects, disconnects and clears only when
/// its caller says so, and never listens to Supabase events, because a
/// connection made before the sign-in check could sync one user's rows under
/// another user's session.
class PowerSyncManagerImpl implements PowerSyncManager {
  final PowerSyncDatabase _database;
  final PowerSyncBackendConnector _connector;
  final _logger = AppLogger().tag('PowerSyncManager');

  _SyncState _state = _SyncState.disconnected;

  // Tail of the lifecycle operation chain. Every connect and clear is appended
  // to it, so two operations can never interleave and observe each other's
  // half-applied state.
  Future<void> _operations = Future.value(); // ignore: no_direct_instantiation

  PowerSyncManagerImpl({required this._database, required this._connector});

  @override
  PowerSyncDatabase get database => _database;

  // Appends the action to the lifecycle chain and returns the future for that
  // link, so callers await their own operation rather than the whole queue.
  Future<void> _serialize(Future<void> Function() action) {
    final next = _operations.then((_) => action());
    // The stored tail swallows failures so one bad operation cannot poison
    // every later link in the chain. The caller still sees the error through
    // the future returned here.
    _operations = next.catchError((_) {});
    return next;
  }

  @override
  Future<void> connect() => _serialize(() => _connect(keepRows: false));

  @override
  Future<void> connectKeepingData() =>
      _serialize(() => _connect(keepRows: true));

  @override
  Future<void> disconnectKeepingData() => _serialize(_disconnectKeepingData);

  @override
  Future<void> disconnectMarkingRowsForClear() =>
      _serialize(_disconnectMarkingRowsForClear);

  @override
  Future<void> disconnectAndClearOrThrow() => _serialize(_clearOrThrow);

  @override
  Future<void> disconnectAndClose() => _serialize(_disconnectAndClose);

  Future<void> _disconnectAndClose() async {
    _logger.info('Disconnecting PowerSync and closing the database');
    await _database.close();
    _state = _SyncState.closed;
  }

  Future<void> _connect({required bool keepRows}) async {
    if (_state == _SyncState.closed) {
      throw StateError('PowerSync is closed until the app restarts');
    }
    final mustClear =
        _state == _SyncState.clearPending ||
        (_state == _SyncState.keptRows && !keepRows);
    if (mustClear) {
      await _clearBeforeConnect();
      if (_state != _SyncState.disconnected) {
        throw StateError('PowerSync did not connect: a clear is still pending');
      }
    }
    if (_state == _SyncState.connected) {
      return;
    }
    _logger.info('Starting PowerSync sync connection');
    try {
      await _database.connect(connector: _connector);
      _state = _SyncState.connected;
    } catch (error, stackTrace) {
      _logger.warning('Failed to start PowerSync sync', error, stackTrace);
      rethrow;
    }
  }

  Future<void> _disconnectKeepingData() async {
    if (_state == _SyncState.closed) {
      throw StateError('PowerSync is closed until the app restarts');
    }
    if (_state != _SyncState.connected) {
      return;
    }
    await _database.disconnect();
    _state = _SyncState.keptRows;
  }

  Future<void> _disconnectMarkingRowsForClear() async {
    if (_state == _SyncState.connected) {
      await _database.disconnect();
    } else if (_state != _SyncState.keptRows) {
      return;
    }
    _state = _SyncState.clearPending;
  }

  Future<void> _clearBeforeConnect() async {
    try {
      await _clearOrThrow();
    } catch (error, stackTrace) {
      // The connect that asked for the clear now throws, and its caller reports
      // that. clearPending makes the next connect retry the clear.
      _logger.warning(
        'Failed to disconnect and clear PowerSync',
        error,
        stackTrace,
      );
    }
  }

  Future<void> _clearOrThrow() async {
    if (_state == _SyncState.closed) {
      throw StateError('PowerSync is closed until the app restarts');
    }
    // Local-only tables hold data PowerSync does not own (the kept company
    // id), so their owners clear them and this call must not race them.
    _logger.info('Disconnecting PowerSync and clearing local synced data');
    try {
      await _database.disconnectAndClear(clearLocal: false);
      _state = _SyncState.disconnected;
    } catch (_) {
      // Stay in clearPending so the next connect retries the clear before
      // letting a new session sync on top of the old rows.
      _state = _SyncState.clearPending;
      rethrow;
    }
  }
}
