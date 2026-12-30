import 'dart:async';

/// Enum for Sentry event levels
/// This provides type-safe log levels and prevents invalid states
enum SentryEventLevel {
  /// Debug level - detailed information for diagnosing issues
  debug,

  /// Info level - general informational messages
  info,

  /// Warning level - potentially harmful situations
  warning,

  /// Error level - error events that might still allow the app to continue
  error,

  /// Fatal level - severe error events that will presumably lead the app to abort
  fatal,
}

/// Interface that wraps Sentry functionality
/// This allows for easier testing by providing a clean abstraction layer
abstract class SentryWrapper {
  /// Initialize Sentry with the provided app runner
  ///
  /// This method configures Sentry with DSN from environment variables
  /// and wraps the app runner to capture errors automatically.
  ///
  /// If SENTRY_DSN is not set or empty, the app runs without Sentry
  /// initialization and a warning on the console says that Sentry is off.
  ///
  /// [appRunner] The function that runs the Flutter app. It can be async and
  /// is awaited. A failure it throws is passed on to the caller. With a Sentry
  /// DSN configured, the SDK's global error handlers report that failure.
  Future<void> initialize(FutureOr<void> Function() appRunner);

  /// Add a breadcrumb to track user actions leading up to an error
  ///
  /// [message] The breadcrumb message
  /// [level] The severity level
  /// [category] Optional category for grouping breadcrumbs
  /// [data] Optional additional data
  Future<void> addBreadcrumb({
    required String message,
    required SentryEventLevel level,
    String? category,
    Map<String, dynamic>? data,
  });

  /// Capture an exception with optional stack trace
  ///
  /// [exception] The exception to capture
  /// [stackTrace] Optional stack trace
  /// [tags] Optional tags for categorization
  /// [contexts] Optional additional context data
  Future<void> captureException(
    Object exception, {
    StackTrace? stackTrace,
    Map<String, String>? tags,
    Map<String, dynamic>? contexts,
  });

  /// Capture a message with a specified level
  ///
  /// [message] The message to capture
  /// [level] The severity level
  /// [tags] Optional tags for categorization
  Future<void> captureMessage(
    String message, {
    required SentryEventLevel level,
    Map<String, String>? tags,
  });

  /// Capture an error-level message as an event of its own.
  ///
  /// The event takes no user, breadcrumbs, tags, extras or contexts from the
  /// Dart scope, only [contexts]. The SDK still adds its own device and app
  /// details, and the native iOS and Android layers may add their own user and
  /// breadcrumbs (not yet checked on a device, CA-1596).
  ///
  /// [message] The message to capture
  /// [contexts] Optional context data attached to the event
  ///
  /// Returns true when Sentry took the event, and false when Sentry is not
  /// running (for example when no DSN is configured) or dropped the event.
  Future<bool> captureIsolatedErrorMessage(
    String message, {
    Map<String, dynamic>? contexts,
  });

  /// Configure the Sentry user context
  ///
  /// [userId] The user ID to associate with events. If null, clears the user context.
  Future<void> setUser(String? userId);

  /// Deletes the breadcrumbs Sentry holds for the next error report, in the
  /// app scope and in the native layer.
  ///
  /// Meant for sign-out, so the next user's reports carry nothing from the
  /// previous session. No-ops if Sentry was never initialized.
  Future<void> clearBreadcrumbs();
}
