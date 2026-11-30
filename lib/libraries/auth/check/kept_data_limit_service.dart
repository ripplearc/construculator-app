import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';

/// What the phone's clock allows at one app start.
class StartClockReading {
  /// The time of this start, in UTC.
  final DateTime now;

  /// Whether the clock may cause a delete at this start.
  ///
  /// False when no earlier start is known, when the clock reads earlier than
  /// the last start, when it jumped forward by more than twice the limit since
  /// the last start, and when the device space could not be read or written in
  /// time.
  final bool isTrusted;

  /// A reading for a start at [now].
  const StartClockReading({required this.now, required this.isTrusted});
}

/// The clock rules of the kept-data limit: how long kept data may stay on the
/// phone after a sign-out, and when a wrong clock must not delete it.
///
/// It keeps the date of the last app start in the device space and updates it
/// at every start. A start with no known earlier start, a clock earlier than
/// the last start, and a single forward jump of more than twice the limit never
/// cause a delete. A smaller forward jump can delete early, which the design
/// accepts.
class KeptDataLimitService {
  final DeviceSpaceStorageService _deviceSpace;
  final Clock _clock;
  final Duration _limit;
  final Duration _storageTimeout;
  final _logger = AppLogger().tag('KeptDataLimit');

  /// A service whose limit is [days] days, reading [clock] and keeping the date
  /// of the last start in [deviceSpace].
  ///
  /// A read or write of [deviceSpace] that takes longer than [storageTimeout]
  /// (5 seconds by default) counts as a failure.
  KeptDataLimitService({
    required this._deviceSpace,
    required this._clock,
    required int days,
    this._storageTimeout = const Duration(seconds: 5),
  }) : _limit = Duration(days: days);

  /// Reads the clock for this start, saves this start's time as the date of
  /// the last start and says whether the clock can be trusted.
  ///
  /// It does not throw. When the device space cannot be read or written, or
  /// does not answer in time, the reading is not trusted, so nothing is deleted
  /// on the strength of a clock that could not be checked. A device space that
  /// does not answer delays the call by at most the storage timeout.
  Future<StartClockReading> recordStartAndCheckClock() async {
    final now = _clock.now().toUtc();
    try {
      return await _recordStartAt(now).timeout(_storageTimeout);
    } on Object catch (error) {
      _logger.warning(
        'Could not check the clock against the last start',
        error.runtimeType,
      );
      return StartClockReading(now: now, isTrusted: false);
    }
  }

  /// Whether kept data signed out at [signOutDate] is more than the limit old
  /// at the start that gave [reading], and may be deleted.
  bool isExpired(DateTime signOutDate, StartClockReading reading) =>
      reading.isTrusted && reading.now.difference(signOutDate) > _limit;

  /// [signOutDate], or the time of [reading] when the sign-out date lies after
  /// it, so the sign-out date is never later than the last start.
  ///
  /// A reading that is not trusted never changes the date, because a wrong
  /// clock must not rewrite it. The start after a backward step is trusted, as
  /// that step re-based the last start.
  DateTime clampSignOutDate(DateTime signOutDate, StartClockReading reading) =>
      reading.isTrusted && signOutDate.isAfter(reading.now)
      ? reading.now
      : signOutDate;

  Future<DateTime?> _readLastOpened() async {
    final saved = await _deviceSpace.getSetting<String>(
      DeviceSetting.lastOpenedDate,
    );
    return saved == null ? null : DateTime.tryParse(saved)?.toUtc();
  }

  Future<StartClockReading> _recordStartAt(DateTime now) async {
    final lastOpened = await _readLastOpened();
    await _deviceSpace.saveSetting<String>(
      DeviceSetting.lastOpenedDate,
      now.toIso8601String(),
    );
    final isTrusted =
        lastOpened != null &&
        !now.isBefore(lastOpened) &&
        now.difference(lastOpened) <= _limit * 2;
    return StartClockReading(now: now, isTrusted: isTrusted);
  }
}
