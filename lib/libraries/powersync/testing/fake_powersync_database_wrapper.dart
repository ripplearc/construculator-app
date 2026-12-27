import 'dart:async';

import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';

/// A recorded call to [FakePowerSyncDatabaseWrapper.getAll],
/// [FakePowerSyncDatabaseWrapper.watch], or
/// [FakePowerSyncDatabaseWrapper.execute].
typedef RecordedSqlCall = ({String sql, List<Object?> parameters});

/// Behaviour-shaped fake of [PowerSyncDatabaseWrapper] for feature, repository,
/// and data-source tests.
///
/// Unlike [FakePowerSyncDatabase] — which exists only for connector tests, that
/// receive a real `PowerSyncDatabase` from the PowerSync runtime — this fake
/// implements the narrow wrapper seam features actually use. It records calls
/// for assertions, lets tests script [getAll] results and [watch] emissions per
/// SQL string, and can be configured to throw.
///
/// Stubs and watch streams are matched by SQL text only — [parameters] are
/// ignored, so two calls with the same SQL and different parameters share one
/// scripted result / stream.
class FakePowerSyncDatabaseWrapper implements PowerSyncDatabaseWrapper {
  final Map<String, List<Map<String, dynamic>>> _getAllResults = {};
  final Map<String, List<List<Map<String, dynamic>>>> _getAllSequences = {};

  final Map<String, StreamController<List<Map<String, dynamic>>>>
  _watchControllers = {};

  final Map<String, List<Map<String, dynamic>>> _watchSeed = {};

  /// Every [getAll] call, in order.
  final List<RecordedSqlCall> getAllCalls = [];

  /// Every [watch] call, in order.
  final List<RecordedSqlCall> watchCalls = [];

  /// Every [execute] call, in order.
  final List<RecordedSqlCall> executeCalls = [];

  /// Count of [writeTransaction] invocations — writes within the transaction
  /// appear in [executeCalls] as usual.
  int writeTransactionCallCount = 0;

  /// Every [syncStream] activation, in order (by stream name).
  final List<String> syncStreamCalls = [];

  /// Names of streams whose returned [SyncStreamHandle] has been unsubscribed,
  /// in order — so tests can assert an activated stream is released on cancel.
  final List<String> syncStreamUnsubscribes = [];

  /// When set, every [getAll] call throws this error on every call until
  /// explicitly cleared (`getAllError = null`) or [reset] is called — it does
  /// NOT self-clear after one use.
  Object? getAllError;

  /// When set, every [execute] call throws this error on every call until
  /// explicitly cleared (`executeError = null`) or [reset] is called — it does
  /// NOT self-clear after one use.
  Object? executeError;

  /// When set, every [writeTransaction] call throws this error before [action]
  /// is invoked, on every call until explicitly cleared
  /// (`writeTransactionError = null`) or [reset] is called — it does NOT
  /// self-clear after one use.
  ///
  /// Scoped to the transactional path only, so a test can fail the transaction
  /// itself without also failing bare [execute] calls (which [executeError]
  /// would).
  Object? writeTransactionError;

  /// While set, every [SyncStreamHandle.waitForFirstSync] waits for it to
  /// complete, so a test can hold a first sync open.
  Completer<void>? firstSyncGate;

  /// Completes the first time [SyncStreamHandle.waitForFirstSync] is called,
  /// so a test can wait for the read to reach the first sync instead of for a
  /// number of event loop turns.
  var _firstSyncRequested = Completer<void>();

  /// Completes once [SyncStreamHandle.waitForFirstSync] has been called.
  Future<void> get firstSyncRequested => _firstSyncRequested.future;

  /// When set, every [syncStream] call throws this error on every call until
  /// explicitly cleared (`syncStreamError = null`) or [reset] is called — it
  /// does NOT self-clear after one use.
  Object? syncStreamError;

  /// Optional gate that delays [syncStream] completion until completed by the
  /// test. Useful for exercising cancellation races while activation is still
  /// in flight.
  Completer<void>? syncStreamActivationGate;

  /// Optional deterministic signal, completed the next time [syncStream] is
  /// invoked. An alternative to `pumpEventQueue()` for tests that need to
  /// wait for activation without assuming how many queue drains that takes.
  Completer<void>? syncStreamInvokedSignal;

  /// Optional deterministic signal, completed the next time [watch] is
  /// invoked. Same rationale as [syncStreamInvokedSignal].
  Completer<void>? watchInvokedSignal;

  /// Optional deterministic signal, completed the next time a [syncStream]
  /// handle is unsubscribed. Same rationale as [syncStreamInvokedSignal].
  Completer<void>? syncStreamUnsubscribeSignal;

  /// What [hasUnsentEdits] returns when [unsentEditsCount] is zero. Tests set
  /// it by hand: it does not change when [execute] or [writeTransaction] run.
  bool unsentEditsQueued = false;

  /// When set, [hasUnsentEdits] throws this error on every call until
  /// explicitly cleared (`hasUnsentEditsError = null`) or [reset] is called.
  /// It does NOT self-clear after one use.
  Object? hasUnsentEditsError;

  /// What [countUnsentEdits] returns. Tests set it by hand, like
  /// [unsentEditsQueued]. A count above zero also makes [hasUnsentEdits] true,
  /// and [unsentEditsQueued] with a count of zero counts as one edit.
  int unsentEditsCount = 0;

  /// When set, [countUnsentEdits] throws this error on every call until
  /// explicitly cleared or [reset] is called.
  Object? countUnsentEditsError;

  /// Scripts [rows] as the result of [getAll] for [sql].
  void stubGetAll(String sql, List<Map<String, dynamic>> rows) {
    _getAllResults[sql] = rows;
  }

  /// Scripts [results] as the answers of successive [getAll] calls for [sql]:
  /// the first call gets the first list, the second call the second, and every
  /// later call the last one. It takes precedence over [stubGetAll] for [sql].
  void stubGetAllSequence(
    String sql,
    List<List<Map<String, dynamic>>> results,
  ) {
    _getAllSequences[sql] = [...results];
  }

  /// Emits [rows] to listeners of `watch(sql)` and records it as the current
  /// value, so later listeners replay it on subscription.
  void emitWatch(String sql, List<Map<String, dynamic>> rows) {
    _watchSeed[sql] = rows;
    final controller = _watchControllers[sql];
    if (controller != null && !controller.isClosed) {
      controller.add(rows);
    }
  }

  /// Emits [error] to listeners of `watch(sql)`.
  void emitWatchError(String sql, Object error) {
    final controller = _watchControllers[sql];
    if (controller != null && !controller.isClosed) {
      controller.addError(error);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getAll(
    String sql, [
    List<Object?> parameters = const [],
  ]) async {
    getAllCalls.add((sql: sql, parameters: parameters));
    final error = getAllError;
    if (error != null) {
      throw error;
    }
    final sequence = _getAllSequences[sql];
    if (sequence != null && sequence.isNotEmpty) {
      return sequence.length > 1 ? sequence.removeAt(0) : sequence.first;
    }
    return _getAllResults[sql] ?? const [];
  }

  @override
  Stream<List<Map<String, dynamic>>> watch(
    String sql, {
    List<Object?> parameters = const [],
    Duration throttle = kDefaultWatchThrottle,
  }) {
    watchCalls.add((sql: sql, parameters: parameters));
    final invoked = watchInvokedSignal;
    if (invoked != null && !invoked.isCompleted) {
      invoked.complete();
    }
    final controller = _watchControllers.putIfAbsent(
      sql,
      () => StreamController<List<Map<String, dynamic>>>.broadcast(),
    );
    // Replay the latest seeded value on listen, then forward live emissions.
    return Stream.multi((listener) {
      final seed = _watchSeed[sql];
      if (seed != null) {
        listener.add(seed);
      }
      final subscription = controller.stream.listen(
        listener.add,
        onError: listener.addError,
        onDone: listener.close,
      );
      listener.onCancel = subscription.cancel;
    });
  }

  @override
  Future<void> execute(
    String sql, [
    List<Object?> parameters = const [],
  ]) async {
    executeCalls.add((sql: sql, parameters: parameters));
    final error = executeError;
    if (error != null) {
      throw error;
    }
  }

  /// Runs [action] inside a fake atomic transaction, recording the call in
  /// [writeTransactionCallCount].
  @override
  Future<T> writeTransaction<T>(
    Future<T> Function(WriteContext tx) action,
  ) async {
    writeTransactionCallCount++;
    final error = writeTransactionError;
    if (error != null) {
      throw error;
    }
    return action(_FakeWriteContext(this));
  }

  @override
  Future<SyncStreamHandle> syncStream(String name) async {
    syncStreamCalls.add(name);
    final invoked = syncStreamInvokedSignal;
    if (invoked != null && !invoked.isCompleted) {
      invoked.complete();
    }
    final error = syncStreamError;
    if (error != null) {
      throw error;
    }
    await syncStreamActivationGate?.future;
    return _FakeSyncStreamHandle(() {
      syncStreamUnsubscribes.add(name);
      final unsubscribed = syncStreamUnsubscribeSignal;
      if (unsubscribed != null && !unsubscribed.isCompleted) {
        unsubscribed.complete();
      }
    }, () async {
      if (!_firstSyncRequested.isCompleted) _firstSyncRequested.complete();
      await firstSyncGate?.future;
    });
  }

  @override
  Future<bool> hasUnsentEdits() async {
    final error = hasUnsentEditsError;
    if (error != null) {
      throw error;
    }
    return unsentEditsQueued || unsentEditsCount > 0;
  }

  @override
  Future<int> countUnsentEdits() async {
    final error = countUnsentEditsError ?? hasUnsentEditsError;
    if (error != null) {
      throw error;
    }
    if (unsentEditsCount == 0 && unsentEditsQueued) return 1;
    return unsentEditsCount;
  }

  /// Clears recorded calls, scripted results, errors, and watch seeds, and
  /// closes any open [watch] controllers — returning the fake to its initial
  /// state so it can be reused across tests.
  void reset() {
    _getAllResults.clear();
    _getAllSequences.clear();
    _watchSeed.clear();
    getAllCalls.clear();
    watchCalls.clear();
    executeCalls.clear();
    writeTransactionCallCount = 0;
    syncStreamCalls.clear();
    syncStreamUnsubscribes.clear();
    getAllError = null;
    executeError = null;
    writeTransactionError = null;
    syncStreamError = null;
    unsentEditsQueued = false;
    hasUnsentEditsError = null;
    unsentEditsCount = 0;
    countUnsentEditsError = null;
    syncStreamActivationGate = null;
    syncStreamInvokedSignal = null;
    watchInvokedSignal = null;
    syncStreamUnsubscribeSignal = null;
    firstSyncGate = null;
    _firstSyncRequested = Completer<void>();
    _closeWatchControllers();
  }

  /// Closes all open [watch] controllers.
  void dispose() {
    _closeWatchControllers();
  }

  void _closeWatchControllers() {
    for (final controller in _watchControllers.values) {
      controller.close();
    }
    _watchControllers.clear();
  }
}

class _FakeWriteContext implements WriteContext {
  final FakePowerSyncDatabaseWrapper _fake;

  _FakeWriteContext(this._fake);

  @override
  Future<void> execute(String sql, [List<Object?> parameters = const []]) =>
      _fake.execute(sql, parameters);
}

class _FakeSyncStreamHandle implements SyncStreamHandle {
  final void Function() _onUnsubscribe;
  final Future<void> Function() _onWaitForFirstSync;

  _FakeSyncStreamHandle(this._onUnsubscribe, this._onWaitForFirstSync);

  @override
  void unsubscribe() => _onUnsubscribe();

  @override
  Future<void> waitForFirstSync() => _onWaitForFirstSync();
}
