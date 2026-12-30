// coverage:ignore-file
import 'dart:async';

import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:flutter/services.dart';

/// In-memory [DeviceSpaceStorageService] for tests, with switches to make a
/// read or a write fail. A value of another type than the one asked for reads
/// as null, like the real service. Unlike the real service it accepts any
/// value, so a test cannot rely on it to refuse an unstorable one.
class FakeDeviceSpaceStorageService implements DeviceSpaceStorageService {
  final Map<DeviceSetting, Object?> _settings = {};

  /// When true, [getSetting] throws.
  bool shouldThrowOnRead = false;

  /// When true, [saveSetting] throws.
  bool shouldThrowOnWrite = false;

  /// When set, [getSetting] waits for it to complete before it answers.
  Future<void>? holdReadsUntil;

  /// Completes when [getSetting] is first called, so a test can wait for a
  /// read to start before it releases [holdReadsUntil].
  Completer<void> readStarted = Completer<void>();

  /// When true, [removeSetting] throws.
  bool shouldThrowOnRemove = false;

  /// When set, [saveSetting] waits for it before it saves or fails.
  Completer<void>? saveGate;

  /// When set, [removeSetting] waits for it before it removes or fails.
  Completer<void>? removeGate;

  /// The settings whose [saveSetting] throws while they stay in this set.
  final Set<DeviceSetting> settingsThatFailToWrite = {};

  /// The value saved for [setting], or null when nothing is saved.
  Object? valueOf(DeviceSetting setting) => _settings[setting];

  /// Clears the saved settings and the failure switches.
  void reset() {
    _settings.clear();
    shouldThrowOnRead = false;
    shouldThrowOnWrite = false;
    holdReadsUntil = null;
    readStarted = Completer<void>();
    shouldThrowOnRemove = false;
    saveGate = null;
    removeGate = null;
    settingsThatFailToWrite.clear();
  }

  @override
  Future<T?> getSetting<T>(DeviceSetting setting) async {
    if (!readStarted.isCompleted) readStarted.complete();
    await holdReadsUntil;
    if (shouldThrowOnRead) throw PlatformException(code: 'read_failed');
    final value = _settings[setting];
    return value is T ? value : null;
  }

  @override
  Future<void> saveSetting<T>(DeviceSetting setting, T value) async {
    await saveGate?.future;
    if (shouldThrowOnWrite || settingsThatFailToWrite.contains(setting)) {
      throw StateError('write failed');
    }
    _settings[setting] = value;
  }

  @override
  Future<void> removeSetting(DeviceSetting setting) async {
    await removeGate?.future;
    if (shouldThrowOnRemove) throw StateError('remove failed');
    _settings.remove(setting);
  }
}
