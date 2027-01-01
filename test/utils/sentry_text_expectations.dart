import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:flutter_test/flutter_test.dart';

/// An email address, as a unique violation on `users.email` would quote it.
const leakedEmail = 'leak@example.com';

/// Exception text that quotes [leakedEmail], the way Postgres words a unique
/// violation.
const textQuotingEmail = 'Key (email)=($leakedEmail) already exists';

/// A server error the fake wrapper can throw. [code] is the Postgres error
/// code, for a [SupabaseExceptionType.postgrest] error.
typedef FailureCase = ({SupabaseExceptionType type, PostgresErrorCode? code});

/// One failure for each way a repository words its log line: a Postgres error
/// for each code a repository branches on, and an error of no known kind.
const List<FailureCase> failureCasesThatAreLogged = [
  (type: SupabaseExceptionType.postgrest, code: PostgresErrorCode.noDataFound),
  (
    type: SupabaseExceptionType.postgrest,
    code: PostgresErrorCode.uniqueViolation,
  ),
  (
    type: SupabaseExceptionType.postgrest,
    code: PostgresErrorCode.connectionFailure,
  ),
  (type: SupabaseExceptionType.postgrest, code: PostgresErrorCode.unknownError),
  (type: SupabaseExceptionType.unknown, code: null),
  (type: SupabaseExceptionType.type, code: null),
  (type: SupabaseExceptionType.timeout, code: null),
  (type: SupabaseExceptionType.socket, code: null),
  (type: SupabaseExceptionType.network, code: null),
];

/// The cases of [failureCasesThatAreLogged] that normal use produces, so they
/// must not send a Sentry event.
const List<FailureCase> expectedFailureCases = [
  (type: SupabaseExceptionType.postgrest, code: PostgresErrorCode.noDataFound),
  (
    type: SupabaseExceptionType.postgrest,
    code: PostgresErrorCode.uniqueViolation,
  ),
  (
    type: SupabaseExceptionType.postgrest,
    code: PostgresErrorCode.connectionFailure,
  ),
  (type: SupabaseExceptionType.timeout, code: null),
  (type: SupabaseExceptionType.socket, code: null),
  (type: SupabaseExceptionType.network, code: null),
];

/// The text an error of [type] carries, which must not reach Sentry: the
/// quoted email, or for a [SupabaseExceptionType.type] error, which the fake
/// throws with no message, the text a `TypeError` prints.
String textThatMustNotReachSentry(SupabaseExceptionType type) =>
    type == SupabaseExceptionType.type
    ? "Instance of 'TypeError'"
    : leakedEmail;

/// Points every [AppLogger] at a new [FakeSentryWrapper] for the rest of the
/// current test, then clears it.
FakeSentryWrapper captureSentryForThisTest() {
  final sentry = FakeSentryWrapper();
  AppLogger.setSentryWrapper(sentry);
  addTearDown(() => AppLogger.setSentryWrapper(null));
  return sentry;
}

/// Everything [sentry] received, as one string: breadcrumb messages and data,
/// captured exceptions with their tags and contexts, and captured messages.
String everythingSentryReceived(FakeSentryWrapper sentry) {
  return [
    for (final crumb in sentry.breadcrumbs)
      '${crumb.message} ${crumb.category} ${crumb.data}',
    for (final call in sentry.exceptions)
      '${call.exception} ${call.tags} ${call.contexts}',
    for (final call in sentry.messages) '${call.message} ${call.tags}',
  ].join('\n');
}

/// Fails unless [sentry] received something and none of it contains [text],
/// in any letter case or URL-encoded, as it appears inside a request URL.
///
/// The first check keeps the test from passing when the code under test never
/// logged, which would also leave [text] out.
void expectNoTextReachedSentry(FakeSentryWrapper sentry, String text) {
  final received = everythingSentryReceived(sentry).toLowerCase();
  expect(received, isNotEmpty, reason: 'nothing was logged to Sentry');
  for (final variant in {text, Uri.encodeComponent(text)}) {
    expect(received, isNot(contains(variant.toLowerCase())));
  }
}

/// Fails unless [failure] left exactly the trace it should in [sentry]: a
/// warning breadcrumb and no event when normal use produces it, and otherwise
/// one event. The text of the error must not be in it.
void expectReportedOnce(FakeSentryWrapper sentry, FailureCase failure) {
  final isExpected = expectedFailureCases.contains(failure);
  expect(sentry.messages, isEmpty);
  expect(sentry.exceptions, hasLength(isExpected ? 0 : 1));
  expect(
    sentry.breadcrumbs.where((b) => b.level == SentryEventLevel.warning),
    isExpected ? isNotEmpty : isEmpty,
  );
  expectNoTextReachedSentry(sentry, textThatMustNotReachSentry(failure.type));
}

/// Fails unless [sentry] received a warning breadcrumb and no event.
void expectWarnedWithoutEvent(FakeSentryWrapper sentry) {
  expect(sentry.messages, isEmpty);
  expect(sentry.exceptions, isEmpty);
  expect(
    sentry.breadcrumbs.map((crumb) => crumb.level),
    contains(SentryEventLevel.warning),
  );
}

/// Fails when [sentry] received an event or a warning breadcrumb.
void expectNothingReported(FakeSentryWrapper sentry) {
  expect(sentry.messages, isEmpty);
  expect(sentry.exceptions, isEmpty);
  expect(
    sentry.breadcrumbs.where((b) => b.level == SentryEventLevel.warning),
    isEmpty,
  );
}
