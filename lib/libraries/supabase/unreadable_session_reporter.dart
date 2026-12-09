import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/supabase/data/saved_session_read.dart';

/// Tells the team, through one Sentry error event, that the saved login
/// session could not be read as a session.
///
/// The event carries the top-level key names of the saved value, where it
/// happened and the error type name. It carries no user, no breadcrumbs, no
/// error text, no key values, no token and no email.
class UnreadableSessionReporter {
  static const _message = 'The saved login session could not be read';

  final SentryWrapper _sentryWrapper;

  /// Creates a reporter that sends its events through [sentryWrapper].
  const UnreadableSessionReporter({required this._sentryWrapper});

  /// Sends one event when [saved] holds a value that is not a readable
  /// session, naming [where] it was found.
  ///
  /// Sends nothing when no value is saved, when the read failed (there is no
  /// value to describe) or when the value is a readable session.
  Future<void> reportIfUnreadable(
    SavedSessionRead saved, {
    required String where,
  }) async {
    if (saved is! SavedSessionFound || saved.isReadableSession) return;
    await _sentryWrapper.captureIsolatedErrorMessage(
      _message,
      contexts: {
        'saved_session': {
          'key_names': saved.topLevelKeyNames,
          'where': where,
          'error_type': saved.readErrorTypeName ?? 'none',
        },
      },
    );
  }
}
