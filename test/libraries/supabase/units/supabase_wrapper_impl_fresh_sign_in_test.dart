import 'dart:async';
import 'dart:convert';

import 'package:construculator/libraries/secure_storage/testing/fake_secure_storage_wrapper.dart';
import 'package:construculator/libraries/supabase/supabase_wrapper_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../helpers/supabase_wrapper_impl_harness.dart';

supabase.AuthState _stateOf(supabase.AuthChangeEvent event) =>
    supabase.AuthState(event, supabase.Session.fromJson(sessionJson()));

void main() {
  group('SupabaseWrapperImpl fresh sign-in mark', () {
    late FakeSecureStorageWrapper secure;

    Future<SupabaseWrapperImpl> initializedWrapperWith(
      http.Client server,
    ) async {
      final wrapper = buildWrapper(secure, server);
      await wrapper.initialize();
      return wrapper;
    }

    Future<SupabaseWrapperImpl> initializedWrapper() =>
        initializedWrapperWith(authServer());

    Future<supabase.AuthState> nextSignInEvent(SupabaseWrapperImpl wrapper) =>
        wrapper.onAuthStateChange.firstWhere(
          (state) => state.event == supabase.AuthChangeEvent.signedIn,
        );

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      seedPreferences();
      secure = FakeSecureStorageWrapper();
    });

    tearDown(() => supabase.Supabase.instance.dispose());

    group('every method that creates a session sets the mark', () {
      final signIns =
          <String, Future<Object?> Function(SupabaseWrapperImpl wrapper)>{
            'signInWithPassword': (wrapper) => wrapper.signInWithPassword(
              email: 'user@example.com',
              password: 'pw',
            ),
            'signUp': (wrapper) =>
                wrapper.signUp(email: 'user@example.com', password: 'pw'),
            'verifyOTP': (wrapper) => wrapper.verifyOTP(
              email: 'user@example.com',
              token: '123456',
              type: supabase.OtpType.email,
            ),
          };

      for (final signIn in signIns.entries) {
        test('${signIn.key} makes its sign-in event fresh', () async {
          final wrapper = await initializedWrapper();
          final event = nextSignInEvent(wrapper);

          await signIn.value(wrapper);

          expect(await wrapper.claimFreshSignIn(await event), isNotNull);
        });
      }
    });

    test('an event that arrives before the call returns is fresh', () async {
      final reply = Completer<void>();
      final wrapper = await initializedWrapperWith(
        authServer(
          respond: (request) async {
            if (request.url.path.endsWith('/token')) await reply.future;
            return null;
          },
        ),
      );
      final claiming = Completer<Object?>();
      wrapper.onAuthStateChange
          .where((state) => state.event == supabase.AuthChangeEvent.signedIn)
          .listen(
            (state) => claiming.complete(wrapper.claimFreshSignIn(state)),
          );

      final signingIn = wrapper.signInWithPassword(
        email: 'user@example.com',
        password: 'pw',
      );
      reply.complete();
      await signingIn;

      expect(await claiming.future, isNotNull);
    });

    test('a sign-in that failed leaves no mark', () async {
      final wrapper = await initializedWrapperWith(
        authServer(
          respond: (request) async => request.url.path.endsWith('/token')
              ? jsonResponse(400, {
                  'error_code': 'invalid_credentials',
                  'msg': 'Invalid login credentials',
                })
              : null,
        ),
      );

      await expectLater(
        wrapper.signInWithPassword(email: 'user@example.com', password: 'bad'),
        throwsA(isA<supabase.AuthException>()),
      );

      expect(
        await wrapper.claimFreshSignIn(
          _stateOf(supabase.AuthChangeEvent.signedIn),
        ),
        isNull,
      );
    });

    test('a sign-up that creates no session leaves no mark', () async {
      final wrapper = await initializedWrapperWith(
        authServer(
          respond: (request) async => request.url.path.endsWith('/signup')
              ? jsonResponse(200, sessionJson()['user'])
              : null,
        ),
      );

      final response = await wrapper.signUp(
        email: 'user@example.com',
        password: 'pw',
      );

      expect(response.session, isNull);
      expect(
        await wrapper.claimFreshSignIn(
          _stateOf(supabase.AuthChangeEvent.signedIn),
        ),
        isNull,
      );
    });

    test(
      'a restored session is not fresh, even when a sign-in mark exists',
      () async {
        seedPreferences({testSessionKey: jsonEncode(sessionJson())});
        final wrapper = await initializedWrapper();
        final restored = await wrapper.onAuthStateChange.first;
        await wrapper.signInWithPassword(
          email: 'user@example.com',
          password: 'pw',
        );

        expect(restored.event, supabase.AuthChangeEvent.initialSession);
        expect(await wrapper.claimFreshSignIn(restored), isNull);
      },
    );

    test('a token renewal is not a fresh sign-in', () async {
      final wrapper = await initializedWrapper();
      await wrapper.signInWithPassword(
        email: 'user@example.com',
        password: 'pw',
      );
      final renewal = wrapper.onAuthStateChange.firstWhere(
        (state) => state.event == supabase.AuthChangeEvent.tokenRefreshed,
      );

      await wrapper.refreshSession();

      expect(await wrapper.claimFreshSignIn(await renewal), isNull);
    });

    test('a handled sign-in is no longer fresh', () async {
      final wrapper = await initializedWrapper();
      final event = nextSignInEvent(wrapper);
      await wrapper.signInWithPassword(
        email: 'user@example.com',
        password: 'pw',
      );
      final claim = await wrapper.claimFreshSignIn(await event);

      claim!.markHandled();

      expect(await wrapper.claimFreshSignIn(await event), isNull);
    });
  });
}
