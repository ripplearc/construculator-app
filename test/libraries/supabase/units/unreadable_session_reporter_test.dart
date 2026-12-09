import 'dart:convert';

import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/supabase/data/saved_session_read.dart';
import 'package:construculator/libraries/supabase/unreadable_session_reporter.dart';
import 'package:flutter_test/flutter_test.dart';

const _message = 'The saved login session could not be read';
const _where = 'app start';

String _session({Object? accessToken = 'secret-access-token'}) => json.encode({
  'access_token': accessToken,
  'token_type': 'bearer',
  'refresh_token': 'secret-refresh-token',
  'user': {'id': 'u1', 'email': 'user@example.com'},
});

void main() {
  late FakeSentryWrapper sentry;
  late UnreadableSessionReporter reporter;

  setUp(() {
    sentry = FakeSentryWrapper();
    reporter = UnreadableSessionReporter(sentryWrapper: sentry);
  });

  Future<void> report(SavedSessionRead saved) =>
      reporter.reportIfUnreadable(saved, where: _where);

  group('UnreadableSessionReporter', () {
    test('sends one event for text that is not JSON', () async {
      await report(const SavedSessionFound('{broken'));

      expect(sentry.isolatedErrorMessages, [
        const IsolatedErrorMessageCall(
          message: _message,
          contexts: {
            'saved_session': {
              'key_names': <String>[],
              'where': _where,
              'error_type': 'FormatException',
            },
          },
        ),
      ]);
    });

    test('sends the key names of a session that has no access token', () async {
      await report(SavedSessionFound(_session(accessToken: null)));

      expect(sentry.isolatedErrorMessages.single.contexts, {
        'saved_session': {
          'key_names': ['access_token', 'refresh_token', 'token_type', 'user'],
          'where': _where,
          'error_type': 'none',
        },
      });
    });

    test('sends the key names of a session with a bad user', () async {
      await report(
        SavedSessionFound(
          json.encode({
            'access_token': 'secret-access-token',
            'user': 'user@example.com',
          }),
        ),
      );

      expect(sentry.isolatedErrorMessages.single.contexts, {
        'saved_session': {
          'key_names': ['access_token', 'user'],
          'where': _where,
          'error_type': 'FormatException',
        },
      });
    });

    test('sends no token, email or error text', () async {
      await report(SavedSessionFound(_session(accessToken: null)));
      await report(
        SavedSessionFound(
          json.encode({
            'access_token': 'secret-access-token',
            'refresh_token': 'secret-refresh-token',
            'user': 'user@example.com',
          }),
        ),
      );

      final sent = sentry.isolatedErrorMessages
          .map((call) => '${call.message} ${call.contexts}')
          .join('\n');
      expect(sent, isNot(contains('secret')));
      expect(sent, isNot(contains('user@example.com')));
      expect(sent, isNot(contains('Expected user to be an object')));
    });

    test('sends nothing for a readable session', () async {
      await report(SavedSessionFound(_session()));

      expect(sentry.isolatedErrorMessages, isEmpty);
    });

    test('sends nothing when no session is saved', () async {
      await report(const SavedSessionAbsent());

      expect(sentry.isolatedErrorMessages, isEmpty);
    });

    test('sends nothing when the read failed', () async {
      await report(const SavedSessionUnknown());

      expect(sentry.isolatedErrorMessages, isEmpty);
    });

    test('adds no breadcrumb, no exception and no plain message', () async {
      await report(const SavedSessionFound('{broken'));

      expect(sentry.breadcrumbs, isEmpty);
      expect(sentry.exceptions, isEmpty);
      expect(sentry.messages, isEmpty);
    });
  });
}
