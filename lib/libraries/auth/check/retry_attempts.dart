import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:construculator/libraries/storage/models/owner_record.dart';

/// Counts the retries of the retry screen that failed, and says when the
/// screen offers "Erase all data on this phone".
///
/// Failed retries are counted in memory for each user id and flag, so the
/// count restarts with the app. A retry that hangs also adds to the hung-run
/// count in the device space, which survives a restart, so Erase is still
/// offered afterwards.
class RetryAttempts {
  static const _failuresBeforeErase = 2;

  final DeviceSpaceStorageService _deviceSpace;
  final _failedRetries = <(String?, PendingDelete?), int>{};
  final _logger = AppLogger().tag('RetryAttempts');

  /// Counts hung runs in [deviceSpace].
  RetryAttempts({required this._deviceSpace});

  /// Counts a failed retry for [userId] with the flag [flag].
  ///
  /// A retry that hung is also counted with [recordHungRun].
  Future<void> recordFailure({
    required String? userId,
    required PendingDelete? flag,
  }) async {
    final key = (userId, flag);
    _failedRetries[key] = (_failedRetries[key] ?? 0) + 1;
  }

  /// Forgets the failed retries of [userId] with the flag [flag], after a
  /// retry finished the check.
  void forgetFailures({
    required String? userId,
    required PendingDelete? flag,
  }) => _failedRetries.remove((userId, flag));

  /// Adds one hung run to the count on the phone, for a run the queue found
  /// still running. A failure to save the count is logged and never thrown.
  Future<void> recordHungRun() async {
    try {
      final hungRuns = await _hungRunCount();
      await _deviceSpace.saveSetting(DeviceSetting.hungRunCount, hungRuns + 1);
    } catch (error, stackTrace) {
      _logger.warning(
        'Could not save the hung-run count',
        error.runtimeType,
        stackTrace,
      );
    }
  }

  /// Forgets the hung runs saved on the phone, after a retry finished the
  /// check. A failure to remove the count is logged and never thrown.
  Future<void> forgetHungRuns() async {
    try {
      await _deviceSpace.removeSetting(DeviceSetting.hungRunCount);
    } catch (error, stackTrace) {
      _logger.warning(
        'Could not remove the hung-run count',
        error.runtimeType,
        stackTrace,
      );
    }
  }

  /// Whether any run has hung on this phone. A hung-run count that cannot be
  /// read counts as none.
  Future<bool> hasHungRuns() async {
    try {
      return await _hungRunCount() > 0;
    } catch (error, stackTrace) {
      _logger.warning(
        'Could not read the hung-run count',
        error.runtimeType,
        stackTrace,
      );
      return false;
    }
  }

  /// Whether the retry screen offers Erase for [userId] with the flag [flag]:
  /// after two failed retries, or when any run has hung on this phone.
  Future<bool> shouldOfferErase({
    required String? userId,
    required PendingDelete? flag,
  }) async {
    final failures = _failedRetries[(userId, flag)] ?? 0;
    if (failures >= _failuresBeforeErase) return true;
    return hasHungRuns();
  }

  Future<int> _hungRunCount() async =>
      await _deviceSpace.getSetting<int>(DeviceSetting.hungRunCount) ?? 0;
}
