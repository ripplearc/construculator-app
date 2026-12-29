// coverage:ignore-file
import 'dart:async';

import 'package:construculator/libraries/powersync/interfaces/synced_data_service.dart';
import 'package:flutter/services.dart';

/// [SyncedDataService] for tests that records its calls and can be made to
/// fail.
class FakeSyncedDataService implements SyncedDataService {
  /// Number of times [deleteSyncedDataAndUnsentEdits] has been called.
  int deleteCallCount = 0;

  /// When set, [deleteSyncedDataAndUnsentEdits] waits for it before it deletes
  /// or fails.
  Completer<void>? deleteGate;

  /// When true, [deleteSyncedDataAndUnsentEdits] throws.
  bool shouldThrowOnDelete = false;

  /// Called at the end of every successful delete, so a test can change the
  /// world between two steps of the code under test.
  void Function()? afterDelete;

  @override
  Future<void> deleteSyncedDataAndUnsentEdits() async {
    deleteCallCount++;
    await deleteGate?.future;
    if (shouldThrowOnDelete) throw PlatformException(code: 'delete_failed');
    afterDelete?.call();
  }
}
