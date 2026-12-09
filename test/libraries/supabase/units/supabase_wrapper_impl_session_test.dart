import 'dart:async';
import 'dart:convert';

import 'package:construculator/libraries/config/testing/fake_env_loader.dart';
import 'package:construculator/libraries/secure_storage/testing/fake_secure_storage_wrapper.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:construculator/libraries/supabase/data/saved_session_read.dart';
import 'package:construculator/libraries/supabase/supabase_wrapper_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

const _sessionKey = 'sb-testproject-auth-token';
const _accessToken = 'access-token-1';
const _refreshToken = 'refresh-token-1';
const _userId = 'user-1';

Map<String, dynamic> _sessionJson({
  String accessToken = _accessToken,
  String refreshToken = _refreshToken,
}) => {
  'access_token': accessToken,
  'token_type': 'bearer',
  'expires_in': 3600,
  'expires_at': 4102444800,
  'refresh_token': refreshToken,
  'user': {
    'id': _userId,
    'aud': 'authenticated',
    'email': 'user@example.com',
    'app_metadata': <String, dynamic>{},
    'user_metadata': <String, dynamic>{},
    'created_at': '2026-01-01T00:00:00Z',
  },
};

http.Response _response(int status, [Object? body]) =>
    // ignore: no_direct_instantiation, reason: http.Response is the fake auth server's reply type
    http.Response(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

// ignore: no_direct_instantiation, reason: MockClient is package:http's own fake network for tests
MockClient _authServer() => MockClient((request) async {
  if (request.url.path.endsWith('/logout')) return _response(204);
  return _response(200, _sessionJson());
});

SupabaseWrapperImpl buildWrapper(
  FakeSecureStorageWrapper secure,
  http.Client httpClient, [
  FakeSentryWrapper? sentry,
  FakeDeviceSpaceStorageService? deviceSpace,
]) {
  final env = FakeEnvLoader()
    ..setEnvVar('SUPABASE_URL', 'https://testproject.supabase.co')
    ..setEnvVar('SUPABASE_ANON_KEY', 'publishable-key');
  // ignore: no_direct_instantiation, reason: the wiring under test lives in this constructor and initialize()
  return SupabaseWrapperImpl(
    envLoader: env,
    secureStorage: secure,
    sentryWrapper: sentry ?? FakeSentryWrapper(),
    deviceSpaceStorage: deviceSpace,
    httpClient: httpClient,
  );
}

void main() {
  group('SupabaseWrapperImpl login session storage', () {
    late FakeSecureStorageWrapper secure;

    Future<List<Object?>> tokensInPreferences() async {
      final preferences = await SharedPreferences.getInstance();
      return [
        for (final key in preferences.getKeys())
          if ('$key ${preferences.get(key)}'.contains(_accessToken) ||
              '$key ${preferences.get(key)}'.contains(_refreshToken) ||
              key == _sessionKey)
            key,
      ];
    }

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      secure = FakeSecureStorageWrapper();
    });

    tearDown(() => supabase.Supabase.instance.dispose());

    test('a new sign-in stores no token in shared preferences', () async {
      final wrapper = buildWrapper(secure, _authServer());
      await wrapper.initialize();

      await wrapper.signInWithPassword(
        email: 'user@example.com',
        password: 'pw',
      );
      await secure.untilWritten(_sessionKey);

      final storedSession = secure.peek(_sessionKey);
      expect(storedSession, contains(_accessToken));
      expect(storedSession, contains(_refreshToken));
      expect(await tokensInPreferences(), isEmpty);
    });

    test('a user signed in before the update stays signed in', () async {
      SharedPreferences.setMockInitialValues({
        _sessionKey: jsonEncode(_sessionJson()),
      });
      final wrapper = buildWrapper(secure, _authServer());

      await wrapper.initialize();

      expect(
        wrapper.currentSession,
        isA<supabase.Session>()
            .having(
              (session) => session.accessToken,
              'accessToken',
              _accessToken,
            )
            .having(
              (session) => session.refreshToken,
              'refreshToken',
              _refreshToken,
            ),
      );
      expect(
        wrapper.currentUser,
        isA<supabase.User>().having((user) => user.id, 'id', _userId),
      );
      expect(secure.peek(_sessionKey), contains(_refreshToken));
      expect(await tokensInPreferences(), isEmpty);
    });

    test('a user stays signed in when the app is relaunched', () async {
      final firstLaunch = buildWrapper(secure, _authServer());
      await firstLaunch.initialize();
      await firstLaunch.signInWithPassword(
        email: 'user@example.com',
        password: 'pw',
      );
      await secure.untilWritten(_sessionKey);
      await supabase.Supabase.instance.dispose();

      final secondLaunch = buildWrapper(secure, _authServer());
      await secondLaunch.initialize();

      expect(
        secondLaunch.currentUser,
        isA<supabase.User>().having((user) => user.id, 'id', _userId),
      );
    });

    test(
      'a reinstall does not restore the previous user from the Keychain',
      () async {
        secure.seed(_sessionKey, jsonEncode(_sessionJson()));
        final wrapper = buildWrapper(secure, _authServer());

        await wrapper.initialize();

        expect(wrapper.currentSession, isNull);
        expect(secure.storedKeys, isEmpty);
      },
    );

    test(
      'a reinstall whose Keychain cannot be emptied starts signed out',
      () async {
        secure.seed(_sessionKey, jsonEncode(_sessionJson()));
        secure.shouldThrowOnDelete = true;
        final wrapper = buildWrapper(secure, _authServer());

        await wrapper.initialize();

        expect(wrapper.currentSession, isNull);
        expect(wrapper.currentUser, isNull);
      },
    );

    test(
      'the next launch empties the Keychain after a failed attempt',
      () async {
        secure.seed(_sessionKey, jsonEncode(_sessionJson()));
        secure.shouldThrowOnDelete = true;
        await buildWrapper(secure, _authServer()).initialize();
        await supabase.Supabase.instance.dispose();
        secure.shouldThrowOnDelete = false;

        final wrapper = buildWrapper(secure, _authServer());
        await wrapper.initialize();

        expect(wrapper.currentSession, isNull);
        expect(secure.storedKeys, isEmpty);
      },
    );

    test(
      'a user who signs in after a failed attempt replaces the old session',
      () async {
        secure.seed(_sessionKey, jsonEncode(_sessionJson(accessToken: 'old')));
        secure.shouldThrowOnDelete = true;
        final wrapper = buildWrapper(secure, _authServer());
        await wrapper.initialize();

        await wrapper.signInWithPassword(
          email: 'user@example.com',
          password: 'pw',
        );
        await secure.untilWritten(_sessionKey);

        expect(secure.peek(_sessionKey), contains(_accessToken));
        expect(secure.peek(_sessionKey), isNot(contains('old')));
      },
    );

    test(
      'an update keeps other secure storage items, so the earlier session key is checked',
      () async {
        SharedPreferences.setMockInitialValues({
          _sessionKey: jsonEncode(_sessionJson()),
        });
        secure.seed('another-item', 'kept');
        final wrapper = buildWrapper(secure, _authServer());

        await wrapper.initialize();

        expect(secure.peek('another-item'), 'kept');
      },
    );

    test('signing out removes the session from secure storage', () async {
      final wrapper = buildWrapper(secure, _authServer());
      await wrapper.initialize();
      await wrapper.signInWithPassword(
        email: 'user@example.com',
        password: 'pw',
      );
      await secure.untilWritten(_sessionKey);

      await wrapper.signOut();
      await secure.untilRemoved(_sessionKey);

      expect(secure.storedKeys, isEmpty);
      expect(await tokensInPreferences(), isEmpty);
    });

    test(
      'a secure store that cannot be read starts the app signed out',
      () async {
        secure.seed(_sessionKey, jsonEncode(_sessionJson()));
        secure.shouldThrowOnRead = true;
        final wrapper = buildWrapper(secure, _authServer());

        await wrapper.initialize();

        expect(wrapper.currentSession, isNull);
      },
    );

    group('reading the saved session', () {
      test(
        'says nothing is saved when a reinstall could not empty the Keychain',
        () async {
          secure.seed(_sessionKey, jsonEncode(_sessionJson()));
          secure.shouldThrowOnDelete = true;
          final wrapper = buildWrapper(secure, _authServer());
          await wrapper.initialize();

          expect(await wrapper.readSavedSession(), isA<SavedSessionAbsent>());
        },
      );

      test('returns the session saved by a sign-in', () async {
        final wrapper = buildWrapper(secure, _authServer());
        await wrapper.initialize();
        await wrapper.signInWithPassword(
          email: 'user@example.com',
          password: 'pw',
        );
        await secure.untilWritten(_sessionKey);

        final read = await wrapper.readSavedSession();

        expect(read, isA<SavedSessionFound>());
        expect((read as SavedSessionFound).value, contains(_accessToken));
      });

      test('says nothing is saved after a sign-out', () async {
        final wrapper = buildWrapper(secure, _authServer());
        await wrapper.initialize();
        await wrapper.signInWithPassword(
          email: 'user@example.com',
          password: 'pw',
        );
        await secure.untilWritten(_sessionKey);
        await wrapper.signOut();
        await secure.untilRemoved(_sessionKey);

        expect(await wrapper.readSavedSession(), isA<SavedSessionAbsent>());
      });

      test(
        'says it cannot tell when the secure store cannot be read',
        () async {
          final wrapper = buildWrapper(secure, _authServer());
          await wrapper.initialize();
          secure.seed(_sessionKey, '{"access_token":"x"}');
          secure.shouldThrowOnRead = true;

          expect(await wrapper.readSavedSession(), isA<SavedSessionUnknown>());
        },
      );
    });

    group('reporting an unreadable saved session', () {
      late FakeSentryWrapper sentry;
      late FakeDeviceSpaceStorageService deviceSpace;

      Future<SupabaseWrapperImpl> startWith(
        String? savedValue, {
        bool waitForReport = true,
      }) async {
        if (savedValue != null) secure.seed(_sessionKey, savedValue);
        final wrapper = buildWrapper(
          secure,
          _authServer(),
          sentry,
          deviceSpace,
        );
        await wrapper.initialize();
        if (waitForReport) await wrapper.reportSettled;
        return wrapper;
      }

      setUp(() {
        sentry = FakeSentryWrapper();
        deviceSpace = FakeDeviceSpaceStorageService();
        SharedPreferences.setMockInitialValues({'has_launched_before': true});
      });

      test('sends one event for text that is not JSON', () async {
        await startWith('{"access_token": "secret-token');

        expect(sentry.isolatedErrorMessages.map((call) => call.contexts), [
          {
            'saved_session': {
              'key_names': <String>[],
              'where': 'app start',
              'error_type': 'FormatException',
            },
          },
        ]);
      });

      test('sends one event for a session that has no access token, which '
          'Supabase removes while it starts', () async {
        final wrapper = await startWith(
          jsonEncode({
            'refresh_token': _refreshToken,
            'user': {'email': 'user@example.com'},
          }),
        );

        expect(sentry.isolatedErrorMessages.single.contexts, {
          'saved_session': {
            'key_names': ['refresh_token', 'user'],
            'where': 'app start',
            'error_type': 'none',
          },
        });
        await secure.untilRemoved(_sessionKey);

        expect(wrapper.currentSession, isNull);
        expect(await wrapper.readSavedSession(), isA<SavedSessionAbsent>());
      });

      test('finishes starting while the report is still being sent', () async {
        final sending = Completer<void>();
        sentry.isolatedErrorMessageGate = sending;

        final wrapper = await startWith(
          '{"access_token": "secret-token',
          waitForReport: false,
        );
        final stillSending = !sending.isCompleted;
        sending.complete();
        await wrapper.reportSettled;

        expect(stillSending, isTrue);
        expect(wrapper.currentSession, isNull);
        expect(sentry.isolatedErrorMessages, hasLength(1));
      });

      test('reports the same unreadable value once across launches', () async {
        await startWith('{"access_token": "secret-token');
        final secondLaunch = await startWith(null);

        expect(await secondLaunch.readSavedSession(), isA<SavedSessionFound>());
        expect(sentry.isolatedErrorMessages, hasLength(1));
      });

      test('reports again after the saved value was replaced by a readable '
          'session and went bad again', () async {
        await startWith('{"access_token": "secret-token');
        secure.seed(_sessionKey, jsonEncode(_sessionJson()));
        await startWith(null);
        secure.seed(_sessionKey, '{"access_token": "secret-token');
        await startWith(null);

        expect(sentry.isolatedErrorMessages, hasLength(2));
      });

      test('still starts when Sentry fails to send the report', () async {
        sentry.isolatedErrorMessageFailure = StateError('Sentry is down');

        final wrapper = await startWith('{"access_token": "secret-token');

        expect(sentry.isolatedErrorMessages, isEmpty);
        expect(wrapper.currentSession, isNull);
      });

      test('sends no token, email or error text', () async {
        await startWith(
          jsonEncode({
            'access_token': _accessToken,
            'user': 'user@example.com',
          }),
        );

        final sent = sentry.isolatedErrorMessages
            .map((call) => '${call.message} ${call.contexts}')
            .join();
        expect(sent, isNot(contains(_accessToken)));
        expect(sent, isNot(contains('user@example.com')));
        expect(sent, isNot(contains('Expected user')));
      });

      test('sends no breadcrumb, exception or plain message', () async {
        await startWith('{broken');

        expect(sentry.breadcrumbs, isEmpty);
        expect(sentry.exceptions, isEmpty);
        expect(sentry.messages, isEmpty);
      });

      test('sends nothing for a readable session', () async {
        final wrapper = await startWith(jsonEncode(_sessionJson()));

        expect(sentry.isolatedErrorMessages, isEmpty);
        expect(wrapper.currentUser, isNotNull);
      });

      test('sends nothing when no session is saved', () async {
        await startWith(null);

        expect(sentry.isolatedErrorMessages, isEmpty);
      });

      test('sends nothing when the secure store cannot be read', () async {
        secure.shouldThrowOnRead = true;

        await startWith('{broken');

        expect(sentry.isolatedErrorMessages, isEmpty);
      });

      test('sends nothing for the previous user\'s value after a reinstall '
          'that could not empty the Keychain', () async {
        SharedPreferences.setMockInitialValues({});
        secure.shouldThrowOnDelete = true;

        await startWith('{broken');

        expect(sentry.isolatedErrorMessages, isEmpty);
      });
    });

    group('removing the saved session', () {
      test('empties secure storage without a sign-out', () async {
        final wrapper = buildWrapper(secure, _authServer());
        secure.seed(_sessionKey, '{broken');
        await wrapper.initialize();

        await wrapper.removeSavedSession();

        expect(secure.storedKeys, isEmpty);
        expect(await wrapper.readSavedSession(), isA<SavedSessionAbsent>());
      });
    });
  });
}
