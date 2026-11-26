import 'dart:convert';

import 'package:construculator/libraries/secure_storage/testing/fake_secure_storage_wrapper.dart';
import 'package:construculator/libraries/supabase/data/saved_session_read.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../helpers/supabase_wrapper_impl_harness.dart';

void main() {
  group('SupabaseWrapperImpl login session storage', () {
    late FakeSecureStorageWrapper secure;

    Future<List<Object?>> tokensInPreferences() async {
      final preferences = await SharedPreferences.getInstance();
      return [
        for (final key in preferences.getKeys())
          if ('$key ${preferences.get(key)}'.contains(testAccessToken) ||
              '$key ${preferences.get(key)}'.contains(testRefreshToken) ||
              key == testSessionKey)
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
      final wrapper = buildWrapper(secure, authServer());
      await wrapper.initialize();

      await wrapper.signInWithPassword(
        email: 'user@example.com',
        password: 'pw',
      );
      await secure.untilWritten(testSessionKey);

      final storedSession = secure.peek(testSessionKey);
      expect(storedSession, contains(testAccessToken));
      expect(storedSession, contains(testRefreshToken));
      expect(await tokensInPreferences(), isEmpty);
    });

    test('a user signed in before the update stays signed in', () async {
      SharedPreferences.setMockInitialValues({
        testSessionKey: jsonEncode(sessionJson()),
      });
      final wrapper = buildWrapper(secure, authServer());

      await wrapper.initialize();

      expect(
        wrapper.currentSession,
        isA<supabase.Session>()
            .having(
              (session) => session.accessToken,
              'accessToken',
              testAccessToken,
            )
            .having(
              (session) => session.refreshToken,
              'refreshToken',
              testRefreshToken,
            ),
      );
      expect(
        wrapper.currentUser,
        isA<supabase.User>().having((user) => user.id, 'id', testUserId),
      );
      expect(secure.peek(testSessionKey), contains(testRefreshToken));
      expect(await tokensInPreferences(), isEmpty);
    });

    test('a user stays signed in when the app is relaunched', () async {
      final firstLaunch = buildWrapper(secure, authServer());
      await firstLaunch.initialize();
      await firstLaunch.signInWithPassword(
        email: 'user@example.com',
        password: 'pw',
      );
      await secure.untilWritten(testSessionKey);
      await supabase.Supabase.instance.dispose();

      final secondLaunch = buildWrapper(secure, authServer());
      await secondLaunch.initialize();

      expect(
        secondLaunch.currentUser,
        isA<supabase.User>().having((user) => user.id, 'id', testUserId),
      );
    });

    test(
      'a reinstall does not restore the previous user from the Keychain',
      () async {
        secure.seed(testSessionKey, jsonEncode(sessionJson()));
        final wrapper = buildWrapper(secure, authServer());

        await wrapper.initialize();

        expect(wrapper.currentSession, isNull);
        expect(secure.storedKeys, isEmpty);
      },
    );

    test(
      'a reinstall whose Keychain cannot be emptied starts signed out',
      () async {
        secure.seed(testSessionKey, jsonEncode(sessionJson()));
        secure.shouldThrowOnDelete = true;
        final wrapper = buildWrapper(secure, authServer());

        await wrapper.initialize();

        expect(wrapper.currentSession, isNull);
        expect(wrapper.currentUser, isNull);
      },
    );

    test(
      'the next launch empties the Keychain after a failed attempt',
      () async {
        secure.seed(testSessionKey, jsonEncode(sessionJson()));
        secure.shouldThrowOnDelete = true;
        await buildWrapper(secure, authServer()).initialize();
        await supabase.Supabase.instance.dispose();
        secure.shouldThrowOnDelete = false;

        final wrapper = buildWrapper(secure, authServer());
        await wrapper.initialize();

        expect(wrapper.currentSession, isNull);
        expect(secure.storedKeys, isEmpty);
      },
    );

    test(
      'a user who signs in after a failed attempt replaces the old session',
      () async {
        secure.seed(
          testSessionKey,
          jsonEncode(sessionJson(accessToken: 'old')),
        );
        secure.shouldThrowOnDelete = true;
        final wrapper = buildWrapper(secure, authServer());
        await wrapper.initialize();

        await wrapper.signInWithPassword(
          email: 'user@example.com',
          password: 'pw',
        );
        await secure.untilWritten(testSessionKey);

        expect(secure.peek(testSessionKey), contains(testAccessToken));
        expect(secure.peek(testSessionKey), isNot(contains('old')));
      },
    );

    test(
      'an update keeps other secure storage items, so the earlier session key is checked',
      () async {
        SharedPreferences.setMockInitialValues({
          testSessionKey: jsonEncode(sessionJson()),
        });
        secure.seed('another-item', 'kept');
        final wrapper = buildWrapper(secure, authServer());

        await wrapper.initialize();

        expect(secure.peek('another-item'), 'kept');
      },
    );

    test('signing out removes the session from secure storage', () async {
      final wrapper = buildWrapper(secure, authServer());
      await wrapper.initialize();
      await wrapper.signInWithPassword(
        email: 'user@example.com',
        password: 'pw',
      );
      await secure.untilWritten(testSessionKey);

      await wrapper.signOut();
      await secure.untilRemoved(testSessionKey);

      expect(secure.storedKeys, isEmpty);
      expect(await tokensInPreferences(), isEmpty);
    });

    test(
      'a secure store that cannot be read starts the app signed out',
      () async {
        secure.seed(testSessionKey, jsonEncode(sessionJson()));
        secure.shouldThrowOnRead = true;
        final wrapper = buildWrapper(secure, authServer());

        await wrapper.initialize();

        expect(wrapper.currentSession, isNull);
      },
    );

    group('reading the saved session', () {
      test(
        'says nothing is saved when a reinstall could not empty the Keychain',
        () async {
          secure.seed(testSessionKey, jsonEncode(sessionJson()));
          secure.shouldThrowOnDelete = true;
          final wrapper = buildWrapper(secure, authServer());
          await wrapper.initialize();

          expect(await wrapper.readSavedSession(), isA<SavedSessionAbsent>());
        },
      );

      test('returns the session saved by a sign-in', () async {
        final wrapper = buildWrapper(secure, authServer());
        await wrapper.initialize();
        await wrapper.signInWithPassword(
          email: 'user@example.com',
          password: 'pw',
        );
        await secure.untilWritten(testSessionKey);

        final read = await wrapper.readSavedSession();

        expect(read, isA<SavedSessionFound>());
        expect((read as SavedSessionFound).value, contains(testAccessToken));
      });

      test('says nothing is saved after a sign-out', () async {
        final wrapper = buildWrapper(secure, authServer());
        await wrapper.initialize();
        await wrapper.signInWithPassword(
          email: 'user@example.com',
          password: 'pw',
        );
        await secure.untilWritten(testSessionKey);
        await wrapper.signOut();
        await secure.untilRemoved(testSessionKey);

        expect(await wrapper.readSavedSession(), isA<SavedSessionAbsent>());
      });

      test(
        'says it cannot tell when the secure store cannot be read',
        () async {
          final wrapper = buildWrapper(secure, authServer());
          await wrapper.initialize();
          secure.seed(testSessionKey, '{"access_token":"x"}');
          secure.shouldThrowOnRead = true;

          expect(await wrapper.readSavedSession(), isA<SavedSessionUnknown>());
        },
      );
    });

    group('removing the saved session', () {
      test('empties secure storage without a sign-out', () async {
        final wrapper = buildWrapper(secure, authServer());
        secure.seed(testSessionKey, '{broken');
        await wrapper.initialize();

        await wrapper.removeSavedSession();

        expect(secure.storedKeys, isEmpty);
        expect(await wrapper.readSavedSession(), isA<SavedSessionAbsent>());
      });
    });
  });
}
