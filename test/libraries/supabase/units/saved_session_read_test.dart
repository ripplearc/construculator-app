import 'dart:convert';

import 'package:construculator/libraries/supabase/data/saved_session_read.dart';
import 'package:flutter_test/flutter_test.dart';

String _session({
  Object? user = const {'id': 'u1'},
  Object? accessToken = 'a1',
}) => json.encode({
  'access_token': accessToken,
  'token_type': 'bearer',
  'refresh_token': 'r1',
  'user': user,
});

void main() {
  group('SavedSessionFound.isReadableSession', () {
    test('is true for a value Supabase can load as a session', () {
      expect(SavedSessionFound(_session()).isReadableSession, isTrue);
    });

    test('is false for text that is not JSON', () {
      expect(const SavedSessionFound('{broken').isReadableSession, isFalse);
    });

    test('is false for JSON that is not an object', () {
      expect(const SavedSessionFound('[1,2]').isReadableSession, isFalse);
    });

    test('is false for a session with no access token', () {
      expect(
        SavedSessionFound(_session(accessToken: null)).isReadableSession,
        isFalse,
      );
    });

    test('is false for a session whose user is not an object', () {
      expect(
        SavedSessionFound(_session(user: 'u1')).isReadableSession,
        isFalse,
      );
    });

    test('is false for a session whose user has no id', () {
      expect(
        SavedSessionFound(_session(user: const {})).isReadableSession,
        isFalse,
      );
    });

    test('is false for a user whose factors are not a list', () {
      expect(
        SavedSessionFound(
          _session(user: const {'id': 'u1', 'factors': 5}),
        ).isReadableSession,
        isFalse,
      );
    });

    test('is false for a session with no token type', () {
      expect(
        const SavedSessionFound(
          '{"access_token":"a1","user":{"id":"u1"}}',
        ).isReadableSession,
        isFalse,
      );
    });
  });

  group('SavedSessionFound with a value Supabase also fails to load', () {
    test('is not readable when the user holds a field of the wrong type', () {
      const value =
          '{"access_token":"a","token_type":"bearer",'
          '"user":{"id":"u","identities":"abc"}}';

      expect(const SavedSessionFound(value).isReadableSession, isFalse);
    });

    test('does not print the saved tokens', () {
      expect(
        const SavedSessionFound('{"access_token":"SECRET"}').toString(),
        isNot(contains('SECRET')),
      );
    });
  });

  group('SavedSessionFound.accessToken', () {
    test('is the access token of the saved session', () {
      expect(SavedSessionFound(_session()).accessToken, 'a1');
    });

    test('is null when the value is not a readable session', () {
      expect(const SavedSessionFound('{broken').accessToken, isNull);
    });
  });

  group('SavedSessionFound.userId', () {
    test('is the id of the user in the session', () {
      expect(SavedSessionFound(_session()).userId, 'u1');
    });

    test('is null when the value is not a readable session', () {
      expect(const SavedSessionFound('{broken').userId, isNull);
    });
  });

  group('SavedSessionFound.topLevelKeyNames', () {
    test('lists the top-level keys of a JSON object, sorted', () {
      expect(SavedSessionFound(_session()).topLevelKeyNames, [
        'access_token',
        'refresh_token',
        'token_type',
        'user',
      ]);
    });

    test('lists nothing for an empty JSON object', () {
      expect(const SavedSessionFound('{}').topLevelKeyNames, isEmpty);
    });

    test('lists nothing for JSON that is not an object', () {
      expect(const SavedSessionFound('[1,2]').topLevelKeyNames, isEmpty);
    });

    test('lists nothing for text that is not JSON', () {
      expect(const SavedSessionFound('{broken').topLevelKeyNames, isEmpty);
    });

    test('does not list the keys nested inside a value', () {
      expect(
        SavedSessionFound(
          json.encode({
            'user': {'email': 'user@example.com'},
          }),
        ).topLevelKeyNames,
        ['user'],
      );
    });
  });

  group('SavedSessionFound.readErrorTypeName', () {
    test('is null for a value Supabase can load as a session', () {
      expect(SavedSessionFound(_session()).readErrorTypeName, isNull);
    });

    test('is FormatException for text that is not JSON', () {
      expect(
        const SavedSessionFound('{broken').readErrorTypeName,
        'FormatException',
      );
    });

    test('is the type of the error Supabase hits on a bad user', () {
      expect(
        SavedSessionFound(_session(user: 'u1')).readErrorTypeName,
        'FormatException',
      );
    });

    test('names the cast error for JSON that is not an object', () {
      expect(const SavedSessionFound('[1,2]').readErrorTypeName, '_TypeError');
    });

    test('is null when no error is thrown but there is no access token', () {
      expect(
        SavedSessionFound(_session(accessToken: null)).readErrorTypeName,
        isNull,
      );
    });
  });
}
