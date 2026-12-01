// coverage:ignore-file
import 'dart:async';

import 'package:construculator/libraries/powersync/interfaces/powersync_manager.dart';
import 'package:powersync/powersync.dart';

/// [PowerSyncManager] for tests that counts connects and can fail or wait.
class FakePowerSyncManager implements PowerSyncManager {
  /// How many times [connect] was called.
  int connectCallCount = 0;

  /// How many times [disconnectAndClearOrThrow] was called.
  int clearCallCount = 0;

  /// When true, [connect] throws.
  bool shouldThrowOnConnect = false;

  /// When set, [connect] waits for it before it returns.
  Completer<void>? connectGate;

  /// Completes when [connect] is first called.
  final connectStarted = Completer<void>();

  /// Called when [connect] starts, before it waits or fails.
  void Function()? onConnect;

  @override
  PowerSyncDatabase get database =>
      throw UnsupportedError('FakePowerSyncManager has no database');

  @override
  Future<void> connect() async {
    connectCallCount++;
    if (!connectStarted.isCompleted) connectStarted.complete();
    onConnect?.call();
    await connectGate?.future;
    if (shouldThrowOnConnect) throw StateError('connect failed');
  }

  /// How many times [connectKeepingData] was called.
  int connectKeepingDataCallCount = 0;

  @override
  Future<void> connectKeepingData() {
    connectKeepingDataCallCount++;
    return connect();
  }

  /// How many times [disconnectKeepingData] was called.
  int disconnectKeepingDataCallCount = 0;

  /// When true, [disconnectKeepingData] throws.
  bool shouldThrowOnDisconnect = false;

  @override
  Future<void> disconnectKeepingData() async {
    disconnectKeepingDataCallCount++;
    if (shouldThrowOnDisconnect) throw StateError('disconnect failed');
  }

  /// How many times [disconnectMarkingRowsForClear] was called.
  int disconnectMarkingRowsForClearCallCount = 0;

  @override
  Future<void> disconnectMarkingRowsForClear() async {
    disconnectMarkingRowsForClearCallCount++;
  }

  @override
  Future<void> disconnectAndClearOrThrow() async => clearCallCount++;

  /// How many times [disconnectAndClose] was called.
  int closeCallCount = 0;

  /// When true, [disconnectAndClose] throws.
  bool shouldThrowOnClose = false;

  /// When set, [disconnectAndClose] waits for it before it returns.
  Completer<void>? closeGate;

  @override
  Future<void> disconnectAndClose() async {
    closeCallCount++;
    await closeGate?.future;
    if (shouldThrowOnClose) throw StateError('close failed');
  }
}
