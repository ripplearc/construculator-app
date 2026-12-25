import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/models/delete_counts.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:construculator/libraries/storage/models/sign_out_counts.dart';

/// Keeps the three counts of owner changes, sign-outs with no owner record and
/// deleted unsent edits in the device space.
///
/// The counts only show the team how often two accounts share one phone, so a
/// count that cannot be written is logged and skipped, never thrown.
class SignOutCountsService {
  static final _logger = AppLogger().tag('SignOutCountsService');

  final DeviceSpaceStorageService _deviceSpace;

  /// A service over [_deviceSpace].
  SignOutCountsService({required this._deviceSpace});

  /// Saves [count] as the unsent edits a delete is about to remove, and returns
  /// the number that delete removes: the larger of [count] and a number saved
  /// by a run that did not finish. The saved number stays, also over a restart,
  /// until [add] is called.
  ///
  /// Never throws. It returns [count] when the device space cannot be read or
  /// written.
  Future<int> holdUnsentEdits(int count) async {
    try {
      final held = await _read(DeviceSetting.heldUnsentEditsCount);
      if (held >= count) return held;
      await _deviceSpace.saveSetting<int>(
        DeviceSetting.heldUnsentEditsCount,
        count,
      );
    } catch (error, stackTrace) {
      _logger.warning(
        'Could not hold the unsent edits count',
        error.runtimeType.toString(),
        stackTrace,
      );
    }
    return count;
  }

  /// Adds [counts] to the stored counts and drops the number
  /// [holdUnsentEdits] saved. Each count is written on its own, so one that
  /// fails does not stop the others. Never throws.
  Future<void> add(DeleteCounts counts) async {
    await _dropHeldUnsentEdits();
    await _addTo(DeviceSetting.ownerChangeCount, counts.isOwnerChange ? 1 : 0);
    await _addTo(
      DeviceSetting.noOwnerRecordSignOutCount,
      counts.isNoOwnerRecordSignOut ? 1 : 0,
    );
    await _addTo(
      DeviceSetting.unsentEditsDeletedCount,
      counts.unsentEditsDeleted,
    );
  }

  /// The stored counts, with zero for a count nothing was added to.
  ///
  /// Throws when the device space cannot be read.
  Future<SignOutCounts> read() async => SignOutCounts(
    ownerChanges: await _read(DeviceSetting.ownerChangeCount),
    noOwnerRecordSignOuts: await _read(DeviceSetting.noOwnerRecordSignOutCount),
    unsentEditsDeleted: await _read(DeviceSetting.unsentEditsDeletedCount),
  );

  Future<int> _read(DeviceSetting setting) async =>
      await _deviceSpace.getSetting<int>(setting) ?? 0;

  Future<void> _dropHeldUnsentEdits() async {
    try {
      await _deviceSpace.removeSetting(DeviceSetting.heldUnsentEditsCount);
    } catch (error, stackTrace) {
      _logger.warning(
        'Could not drop the held unsent edits count',
        error.runtimeType.toString(),
        stackTrace,
      );
    }
  }

  Future<void> _addTo(DeviceSetting setting, int amount) async {
    if (amount <= 0) return;
    try {
      await _deviceSpace.saveSetting<int>(
        setting,
        await _read(setting) + amount,
      );
    } catch (error, stackTrace) {
      _logger.warning(
        'Could not add to ${setting.name}',
        error.runtimeType.toString(),
        stackTrace,
      );
    }
  }
}
