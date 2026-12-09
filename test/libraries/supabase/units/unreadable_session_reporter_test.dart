import 'dart:convert';

import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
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
  late FakeDeviceSpaceStorageService deviceSpace;
  late UnreadableSessionReporter reporter;

  setUp(() {
    sentry = FakeSentryWrapper();
    deviceSpace = FakeDeviceSpaceStorageService();
    reporter = UnreadableSessionReporter(
      sentryWrapper: sentry,
      deviceSpaceStorage: deviceSpace,
    );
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

    test('sends at most 20 key names', () async {
      final keys = {
        for (var i = 0; i < 25; i++) 'key_${i.toString().padLeft(2, '0')}': i,
      };

      await report(SavedSessionFound(json.encode(keys)));

      final names =
          sentry
                  .isolatedErrorMessages
                  .single
                  .contexts!['saved_session']['key_names']
              as List;
      expect(names, hasLength(UnreadableSessionReporter.maxKeyNames));
      expect(names.first, 'key_00');
      expect(names.last, 'key_19');
    });

    test('sends all key names when there are exactly 20', () async {
      final keys = {
        for (var i = 0; i < UnreadableSessionReporter.maxKeyNames; i++)
          'key_${i.toString().padLeft(2, '0')}': i,
      };

      await report(SavedSessionFound(json.encode(keys)));

      final names =
          sentry
                  .isolatedErrorMessages
                  .single
                  .contexts!['saved_session']['key_names']
              as List;
      expect(names, hasLength(20));
    });

    test('cuts a key name of 65 characters to 64', () async {
      final name = List.filled(65, 'c').join();

      await report(SavedSessionFound(json.encode({name: 1})));

      final names =
          sentry
                  .isolatedErrorMessages
                  .single
                  .contexts!['saved_session']['key_names']
              as List;
      expect(names, [List.filled(64, 'c').join()]);
    });

    test('cuts a long key name to 64 characters', () async {
      final longName = List.filled(100, 'a').join();
      final exactName = List.filled(64, 'b').join();

      await report(SavedSessionFound(json.encode({longName: 1, exactName: 2})));

      final names =
          sentry
                  .isolatedErrorMessages
                  .single
                  .contexts!['saved_session']['key_names']
              as List;
      expect(names, [List.filled(64, 'a').join(), exactName]);
    });

    test('does not throw when sending fails', () async {
      sentry.isolatedErrorMessageFailure = StateError('Sentry is down');

      await report(const SavedSessionFound('{broken'));

      expect(sentry.isolatedErrorMessages, isEmpty);
    });

    test('does not send an identical unreadable value again', () async {
      await report(const SavedSessionFound('{broken'));
      await UnreadableSessionReporter(
        sentryWrapper: sentry,
        deviceSpaceStorage: deviceSpace,
      ).reportIfUnreadable(const SavedSessionFound('{broken'), where: _where);

      expect(sentry.isolatedErrorMessages, hasLength(1));
    });

    test('sends again when the key names or error type change', () async {
      await report(const SavedSessionFound('{broken'));
      await report(SavedSessionFound(_session(accessToken: null)));
      await report(const SavedSessionFound('[1,2]'));

      expect(sentry.isolatedErrorMessages, hasLength(3));
    });

    test('sends again when only the error type changes', () async {
      await report(const SavedSessionFound('{broken'));
      await report(const SavedSessionFound('[1,2]'));

      expect(sentry.isolatedErrorMessages, hasLength(2));
    });

    test('sends again after a readable session cleared the note', () async {
      await report(const SavedSessionFound('{broken'));
      await report(SavedSessionFound(_session()));
      await report(const SavedSessionFound('{broken'));

      expect(sentry.isolatedErrorMessages, hasLength(2));
    });

    test('sends again after the saved session was absent', () async {
      await report(const SavedSessionFound('{broken'));
      await report(const SavedSessionAbsent());
      await report(const SavedSessionFound('{broken'));

      expect(sentry.isolatedErrorMessages, hasLength(2));
    });

    test('keeps the note when the read failed', () async {
      await report(const SavedSessionFound('{broken'));
      await report(const SavedSessionUnknown());
      await report(const SavedSessionFound('{broken'));

      expect(sentry.isolatedErrorMessages, hasLength(1));
    });

    test('tries again on the next launch when sending failed', () async {
      sentry.isolatedErrorMessageFailure = StateError('Sentry is down');
      await report(const SavedSessionFound('{broken'));
      sentry.isolatedErrorMessageFailure = null;
      await report(const SavedSessionFound('{broken'));

      expect(sentry.isolatedErrorMessages, hasLength(1));
    });

    test('does not note a value that Sentry did not take', () async {
      sentry.isRunning = false;
      await report(const SavedSessionFound('{broken'));
      sentry.isRunning = true;
      await report(const SavedSessionFound('{broken'));

      expect(sentry.isolatedErrorMessages, hasLength(1));
    });

    test('tells apart key lists that join to the same text', () async {
      await report(SavedSessionFound(json.encode({'a,b': 1})));
      await report(SavedSessionFound(json.encode({'a': 1, 'b': 2})));

      expect(sentry.isolatedErrorMessages, hasLength(2));
    });

    test(
      'keeps no value or key text beyond the key names and error type',
      () async {
        await report(SavedSessionFound(_session(accessToken: null)));

        expect(
          deviceSpace.valueOf(DeviceSetting.reportedUnreadableSessionShape),
          '[["access_token","refresh_token","token_type","user"],"none"]',
        );
      },
    );

    test(
      'does not throw and sends nothing when the note cannot be read',
      () async {
        deviceSpace.shouldThrowOnRead = true;

        await report(const SavedSessionFound('{broken'));

        expect(sentry.isolatedErrorMessages, isEmpty);
      },
    );

    test('does not throw when the note cannot be saved after a send', () async {
      deviceSpace.shouldThrowOnWrite = true;

      await report(const SavedSessionFound('{broken'));

      expect(sentry.isolatedErrorMessages, hasLength(1));
    });

    test('adds no breadcrumb, no exception and no plain message', () async {
      await report(const SavedSessionFound('{broken'));

      expect(sentry.breadcrumbs, isEmpty);
      expect(sentry.exceptions, isEmpty);
      expect(sentry.messages, isEmpty);
    });
  });
}
