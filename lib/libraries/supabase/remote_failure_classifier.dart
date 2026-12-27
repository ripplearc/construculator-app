import 'dart:async';
import 'dart:io';

import 'package:construculator/libraries/errors/exceptions.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// Tells the failures of a server call that normal use produces from the ones
/// that point to a bug or a broken server.
class RemoteFailureClassifier {
  const RemoteFailureClassifier._();

  static const _connectionExceptionCode = '08000';
  static const _foreignKeyViolationCode = '23503';

  static const _expectedPostgresCodes = {
    PostgresErrorCode.noDataFound,
    PostgresErrorCode.uniqueViolation,
  };

  static const _expectedAuthCodes = {
    SupabaseAuthErrorCode.invalidCredentials,
    SupabaseAuthErrorCode.emailExists,
    SupabaseAuthErrorCode.registrationFailure,
    SupabaseAuthErrorCode.samePassword,
    SupabaseAuthErrorCode.timeout,
  };

  /// Codes that say the session token is broken or gone. They share
  /// [SupabaseAuthErrorCode.invalidCredentials] with a wrong password, but the
  /// user typed nothing wrong.
  static const _sessionTokenCodes = {
    'bad_jwt',
    'no_authorization',
    'session_expired',
    'session_not_found',
    'refresh_token_not_found',
    'refresh_token_already_used',
  };

  /// Whether [error] means the server could not be reached, or did not answer
  /// in time.
  ///
  /// An auth call that never got an answer arrives as an
  /// [supabase.AuthRetryableFetchException] with no status code. One with a
  /// status code is an answer from a failing server, so it does not count. The
  /// SDK also leaves the status code out when an answer came but was not valid
  /// JSON. Only the message, the text of a [FormatException], tells that apart.
  static bool isConnectionFailure(Object error) => switch (error) {
    TimeoutException() ||
    SocketException() ||
    http.ClientException() ||
    NetworkException() => true,
    supabase.AuthRetryableFetchException(:final statusCode, :final message) =>
      statusCode == null && !message.startsWith('FormatException'),
    supabase.PostgrestException(:final code) =>
      code == _connectionExceptionCode ||
          switch (PostgresErrorCode.fromCode(code)) {
            PostgresErrorCode.connectionFailure ||
            PostgresErrorCode.unableToConnect ||
            PostgresErrorCode.connectionDoesNotExist => true,
            _ => false,
          },
    _ => false,
  };

  /// Whether [error] is part of normal use: the connection failed, the row was
  /// not found, the value already exists, the row it points to is gone, or the
  /// server refused what the user typed.
  ///
  /// A rate limit is not expected, because it can also mean the whole project
  /// ran out of its email or SMS allowance. A broken session token is not
  /// expected either.
  static bool isExpected(Object error) {
    if (isConnectionFailure(error)) return true;
    return switch (error) {
      supabase.PostgrestException(:final code) =>
        code == _foreignKeyViolationCode ||
            _expectedPostgresCodes.contains(PostgresErrorCode.fromCode(code)),
      supabase.AuthException(:final code) =>
        !_sessionTokenCodes.contains(code) &&
            _expectedAuthCodes.contains(
              SupabaseAuthErrorCode.fromCode(code ?? ''),
            ),
      _ => false,
    };
  }
}

/// Logs a failed server call at the level its cause deserves.
extension RemoteFailureLogging on AppLogger {
  /// Logs [message] as a warning when [error] is expected in normal use, and
  /// as an error, which sends a Sentry event, when it is not.
  void remoteFailure(String message, Object error, [StackTrace? stackTrace]) {
    if (RemoteFailureClassifier.isExpected(error)) {
      warning(message, error, stackTrace);
    } else {
      this.error(message, error, stackTrace);
    }
  }
}
