import 'dart:async';
import 'dart:io';

import 'package:construculator/libraries/errors/exceptions.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/supabase/remote_failure_classifier.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:stack_trace/stack_trace.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../utils/sentry_text_expectations.dart';

supabase.PostgrestException _postgrest(String? code) =>
    supabase.PostgrestException(message: 'refused', code: code);

supabase.AuthException _auth(String? code) =>
    supabase.AuthException('refused', code: code);

void main() {
  final connectionFailures = <String, Object>{
    'a timeout': TimeoutException('slow'),
    'a socket failure': const SocketException('no signal'),
    'an http client failure': http.ClientException('connection reset'),
    'a network failure of the app': NetworkException(
      Trace.current(),
      Exception('no signal'),
    ),
    'an auth call with no answer': supabase.AuthRetryableFetchException(),
    'Postgres code 08000': _postgrest('08000'),
    'Postgres code 08001': _postgrest('08001'),
    'Postgres code 08003': _postgrest('08003'),
    'Postgres code 08006': _postgrest('08006'),
  };
  final expectedAnswers = <String, Object>{
    'a row that was not found': _postgrest('PGRST116'),
    'a duplicate row': _postgrest('23505'),
    'a row that points to a missing one': _postgrest('23503'),
    'wrong credentials': _auth('invalid_credentials'),
    'a code that expired': _auth('otp_expired'),
    'an email that is taken': _auth('email_exists'),
    'a signup that is turned off': _auth('signup_disabled'),
    'a password that did not change': _auth('same_password'),
    'an auth timeout': _auth('request_timeout'),
  };
  final unexpectedFailures = <String, Object>{
    'an auth call the server failed': supabase.AuthRetryableFetchException(
      statusCode: '503',
    ),
    'an auth answer that is not JSON': supabase.AuthRetryableFetchException(
      message: const FormatException('Unexpected character').toString(),
    ),
    for (final code in [
      'bad_jwt',
      'no_authorization',
      'session_expired',
      'session_not_found',
      'refresh_token_not_found',
      'refresh_token_already_used',
    ])
      'the session token code $code': _auth(code),
    'a permission refusal': _postgrest('42501'),
    'a check violation': _postgrest('23514'),
    'a Postgres error with no code': _postgrest(null),
    'an auth rate limit': _auth('over_email_send_rate_limit'),
    'an auth error with no code': _auth(null),
    'a type error': TypeError(),
    'a format error': const FormatException('bad'),
  };

  group('RemoteFailureClassifier', () {
    for (final failure in connectionFailures.entries) {
      test('${failure.key} is an expected connection failure', () {
        expect(
          RemoteFailureClassifier.isConnectionFailure(failure.value),
          isTrue,
        );
        expect(RemoteFailureClassifier.isExpected(failure.value), isTrue);
      });
    }

    for (final failure in expectedAnswers.entries) {
      test('${failure.key} is expected, but not a connection failure', () {
        expect(
          RemoteFailureClassifier.isConnectionFailure(failure.value),
          isFalse,
        );
        expect(RemoteFailureClassifier.isExpected(failure.value), isTrue);
      });
    }

    for (final failure in unexpectedFailures.entries) {
      test('${failure.key} is not expected', () {
        expect(
          RemoteFailureClassifier.isConnectionFailure(failure.value),
          isFalse,
        );
        expect(RemoteFailureClassifier.isExpected(failure.value), isFalse);
      });
    }
  });

  group('remoteFailure', () {
    final logger = AppLogger().tag('Test');

    test('leaves a warning breadcrumb for an expected failure', () {
      final sentry = captureSentryForThisTest();

      logger.remoteFailure('Reading failed', TimeoutException('slow'));

      expect(sentry.exceptions, isEmpty);
      expect(sentry.breadcrumbs.single.level, SentryEventLevel.warning);
      expect(sentry.breadcrumbs.single.message, contains('Reading failed'));
    });

    test('sends one event with the given stack for any other failure', () {
      final sentry = captureSentryForThisTest();
      final stackTrace = StackTrace.fromString('where it failed');

      logger.remoteFailure('Reading failed', TypeError(), stackTrace);

      expect(sentry.breadcrumbs, isEmpty);
      expect(sentry.exceptions.single.stackTrace, stackTrace);
    });
  });
}
