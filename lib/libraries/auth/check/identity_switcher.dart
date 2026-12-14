import 'package:construculator/libraries/analytics/domain/entities/analytics_user_properties.dart';
import 'package:construculator/libraries/analytics/domain/repositories/analytics_repository.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';

/// Moves the Sentry and analytics identity from the user who was active to the
/// user who is signed in now.
///
/// The login already identified the arriving user before the sign-in check
/// runs its take-over, so clearing the old identity also clears the new one.
/// This identifies the signed-in user again after the clear.
///
/// Clearing the analytics identity first asks the SDK to send the events
/// already queued, and they keep the previous user's id.
class IdentitySwitcher {
  final SentryWrapper _sentryWrapper;
  final AnalyticsRepository _analyticsRepository;
  final SupabaseWrapper _wrapper;

  /// A switcher that reads the signed-in user from [_wrapper].
  IdentitySwitcher({
    required this._sentryWrapper,
    required this._analyticsRepository,
    required this._wrapper,
  });

  /// Clears the old identity, then identifies the signed-in user, if any.
  Future<void> switchToSignedInUser() async {
    await clearIdentity();
    final userId = _wrapper.currentUser?.id;
    if (userId == null) return;
    await _sentryWrapper.setUser(userId);
    // TODO: [CA-961] Gate identify() on recorded analytics consent once the
    // server-driven consent flow lands, as AuthManagerImpl does.
    // https://ripplearc.youtrack.cloud/issue/CA-961
    await _analyticsRepository.identify(
      userId: userId,
      properties: const AnalyticsUserProperties(),
    );
  }

  /// Deletes the Sentry breadcrumbs and clears the Sentry and analytics
  /// identity. Used at sign-out and when the user changes on sign-in.
  Future<void> clearIdentity() async {
    (Object, StackTrace)? firstFailure;
    for (final clear in [
      _sentryWrapper.clearBreadcrumbs,
      () => _sentryWrapper.setUser(null),
      _analyticsRepository.reset,
    ]) {
      try {
        await clear();
      } on Object catch (error, stack) {
        firstFailure ??= (error, stack);
      }
    }
    if (firstFailure != null) {
      Error.throwWithStackTrace(firstFailure.$1, firstFailure.$2);
    }
  }
}
