import 'dart:convert';

import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:construculator/libraries/supabase/data/saved_session_read.dart';

/// Tells the team, through one Sentry error event, that the saved login
/// session could not be read as a session.
///
/// The event carries the top-level key names of the saved value (at most
/// [maxKeyNames], each cut to [maxKeyNameLength] characters), where it
/// happened and the error type name. It carries no user, no breadcrumbs, no
/// error text, no key values, no token and no email.
///
/// An unreadable value is reported once per set of key names and error type.
/// Supabase can leave the same bad value saved across launches, so the key
/// names and error type of the last report are kept in the device space of
/// the storage library (never the values) and a value with the same key names
/// and error type is not sent again. Only the last report is remembered, and
/// two different values that share key names and error type count as the
/// same. The note is cleared when the saved session is readable or absent, so
/// a later bad value is reported again.
///
/// If the note cannot be read, nothing is sent and a warning is logged, so the
/// report fails closed instead of risking the same event on every start. If
/// the note cannot be saved after a send, the event was sent and the next
/// launch sends it again.
///
/// Sending is best effort: a failure to send is logged as a warning and never
/// thrown, so reporting cannot stop the app from starting. A failed send is
/// not noted. The same goes for a send that Sentry did not take (no DSN, or the
/// SDK dropped the event). The next launch tries again.
class UnreadableSessionReporter {
  /// The most key names one event carries.
  static const maxKeyNames = 20;

  /// The most characters of one key name an event carries.
  static const maxKeyNameLength = 64;

  static const _shapeSetting = DeviceSetting.reportedUnreadableSessionShape;
  static const _message = 'The saved login session could not be read';
  static final _logger = AppLogger().tag('UnreadableSessionReporter');

  final SentryWrapper _sentryWrapper;
  final DeviceSpaceStorageService _deviceSpaceStorage;

  /// Creates a reporter that sends its events through [sentryWrapper] and
  /// keeps the note of the last report in [deviceSpaceStorage].
  const UnreadableSessionReporter({
    required this._sentryWrapper,
    required this._deviceSpaceStorage,
  });

  /// Sends one event when [saved] holds a value that is not a readable
  /// session and an identical value was not reported before, naming [where]
  /// it was found.
  ///
  /// Sends nothing when the read failed (there is no value to describe) and
  /// leaves the note of the last report alone then. When no value is saved or
  /// the value is a readable session, sends nothing and clears that note.
  Future<void> reportIfUnreadable(
    SavedSessionRead saved, {
    required String where,
  }) async {
    try {
      if (saved is SavedSessionUnknown) return;
      if (saved is! SavedSessionFound || saved.isReadableSession) {
        await _deviceSpaceStorage.removeSetting(_shapeSetting);
        return;
      }
      final keyNames = saved.topLevelKeyNames
          .take(maxKeyNames)
          .map(_shortened)
          .toList();
      final errorType = saved.readErrorTypeName ?? 'none';
      final shape = jsonEncode([keyNames, errorType]);
      if (await _deviceSpaceStorage.getSetting<String>(_shapeSetting) ==
          shape) {
        return;
      }
      final wasSent = await _sentryWrapper.captureIsolatedErrorMessage(
        _message,
        contexts: {
          'saved_session': {
            'key_names': keyNames,
            'where': where,
            'error_type': errorType,
          },
        },
      );
      if (wasSent) {
        await _deviceSpaceStorage.saveSetting<String>(_shapeSetting, shape);
      }
    } catch (error, stackTrace) {
      _logger.warning(
        'Could not report the unreadable saved session',
        error,
        stackTrace,
      );
    }
  }

  static String _shortened(String keyName) => keyName.length > maxKeyNameLength
      ? keyName.substring(0, maxKeyNameLength)
      : keyName;
}
