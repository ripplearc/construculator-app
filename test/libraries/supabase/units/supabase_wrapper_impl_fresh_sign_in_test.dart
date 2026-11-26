import 'dart:async';
import 'dart:convert';

import 'package:construculator/libraries/secure_storage/testing/fake_secure_storage_wrapper.dart';
import 'package:construculator/libraries/supabase/supabase_wrapper_impl.dart';
import 'package:flutter/services.dart';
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

    test('Supabase does not listen to links itself', () async {
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            // ignore: no_direct_instantiation, reason: the platform channel app_links listens on
            const MethodChannel('com.llfbandit.app_links/events'),
            (call) async {
              calls.add(call.method);
              return null;
            },
          );
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              // ignore: no_direct_instantiation, reason: the platform channel app_links listens on
              const MethodChannel('com.llfbandit.app_links/events'),
              null,
            ),
      );

      await initializedWrapper();

      expect(calls, isNot(contains('listen')));
    });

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

    group('setSession', () {
      Future<http.Response?> answerUserRequest(http.Request request) async =>
          request.url.path.endsWith('/user')
          ? jsonResponse(200, sessionJson()['user'])
          : null;

      test('with a valid access token makes its sign-in event fresh', () async {
        final wrapper = await initializedWrapperWith(
          authServer(respond: answerUserRequest),
        );
        final event = nextSignInEvent(wrapper);

        await wrapper.setSession(
          testRefreshToken,
          accessToken: validAccessToken(),
        );

        expect(await wrapper.claimFreshSignIn(await event), isNotNull);
      });

      test(
        'with only a refresh token is not a sign-in and keeps no mark',
        () async {
          final wrapper = await initializedWrapper();
          final renewal = wrapper.onAuthStateChange.firstWhere(
            (state) => state.event == supabase.AuthChangeEvent.tokenRefreshed,
          );

          await wrapper.setSession(testRefreshToken);

          expect(await wrapper.claimFreshSignIn(await renewal), isNull);
          expect(
            await wrapper.claimFreshSignIn(
              _stateOf(supabase.AuthChangeEvent.signedIn),
            ),
            isNull,
          );
        },
      );

      test('with an expired access token renews and keeps no mark', () async {
        final wrapper = await initializedWrapperWith(
          authServer(respond: answerUserRequest),
        );

        await wrapper.setSession(
          testRefreshToken,
          accessToken: expiredAccessToken(),
        );

        expect(
          await wrapper.claimFreshSignIn(
            _stateOf(supabase.AuthChangeEvent.signedIn),
          ),
          isNull,
        );
      });

      test('that fails leaves no mark', () async {
        final wrapper = await initializedWrapper();

        await expectLater(
          wrapper.setSession(''),
          throwsA(isA<supabase.AuthException>()),
        );

        expect(
          await wrapper.claimFreshSignIn(
            _stateOf(supabase.AuthChangeEvent.signedIn),
          ),
          isNull,
        );
      });
    });

    group('exchangeCodeForSession', () {
      Future<void> requestLinkBy(
        SupabaseWrapperImpl wrapper,
        String kind,
      ) async => switch (kind) {
        'magic link' => wrapper.signInWithOtp(email: 'user@example.com'),
        'password recovery link' => wrapper.resetPasswordForEmail(
          'user@example.com',
        ),
        _ => wrapper.signUp(email: 'user@example.com', password: 'pw'),
      };

      Future<http.Response?> answerSignUpWithoutSession(
        http.Request request,
      ) async => request.url.path.endsWith('/signup')
          ? jsonResponse(200, sessionJson()['user'])
          : null;

      for (final link in {
        'magic link': supabase.AuthChangeEvent.signedIn,
        'sign-up confirmation link': supabase.AuthChangeEvent.signedIn,
        'password recovery link': supabase.AuthChangeEvent.passwordRecovery,
      }.entries) {
        test('a ${link.key} makes its event fresh', () async {
          final wrapper = await initializedWrapperWith(
            authServer(respond: answerSignUpWithoutSession),
          );
          await requestLinkBy(wrapper, link.key);
          final event = wrapper.onAuthStateChange.firstWhere(
            (state) => state.event == link.value,
          );

          await wrapper.exchangeCodeForSession('auth-code');

          expect(await wrapper.claimFreshSignIn(await event), isNotNull);
        });
      }

      test('a link requested on another device is refused', () async {
        final wrapper = await initializedWrapper();

        await expectLater(
          wrapper.exchangeCodeForSession('auth-code'),
          throwsA(isA<supabase.AuthException>()),
        );

        expect(wrapper.currentSession, isNull);
        expect(
          await wrapper.claimFreshSignIn(
            _stateOf(supabase.AuthChangeEvent.signedIn),
          ),
          isNull,
        );
      });

      test('a code the server refuses leaves no mark', () async {
        final wrapper = await initializedWrapperWith(
          authServer(
            respond: (request) async =>
                request.url.queryParameters['grant_type'] == 'pkce'
                ? jsonResponse(400, {
                    'error_code': 'flow_state_not_found',
                    'msg': 'invalid flow state',
                  })
                : null,
          ),
        );
        await wrapper.signInWithOtp(email: 'user@example.com');

        await expectLater(
          wrapper.exchangeCodeForSession('auth-code'),
          throwsA(isA<supabase.AuthException>()),
        );

        expect(
          await wrapper.claimFreshSignIn(
            _stateOf(supabase.AuthChangeEvent.signedIn),
          ),
          isNull,
        );
      });
    });

    test('signInWithIdToken makes its sign-in event fresh', () async {
      final wrapper = await initializedWrapper();
      final event = nextSignInEvent(wrapper);

      await wrapper.signInWithIdToken(
        provider: supabase.OAuthProvider.google,
        idToken: 'id-token',
      );

      expect(await wrapper.claimFreshSignIn(await event), isNotNull);
    });

    group('signInWithOAuth', () {
      void answerBrowserLaunch({required bool opens}) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              // ignore: no_direct_instantiation, reason: the platform channel url_launcher talks to
              const MethodChannel('plugins.flutter.io/url_launcher'),
              (call) async => opens,
            );
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(
                // ignore: no_direct_instantiation, reason: the platform channel url_launcher talks to
                const MethodChannel('plugins.flutter.io/url_launcher'),
                null,
              ),
        );
      }

      test('opening the browser sets no mark', () async {
        answerBrowserLaunch(opens: true);
        final wrapper = await initializedWrapper();

        final opened = await wrapper.signInWithOAuth(
          supabase.OAuthProvider.google,
        );

        expect(opened, isTrue);
        expect(
          await wrapper.claimFreshSignIn(
            _stateOf(supabase.AuthChangeEvent.signedIn),
          ),
          isNull,
        );
      });

      test(
        'the sign-in that returns by link is fresh and leaves no mark',
        () async {
          answerBrowserLaunch(opens: true);
          final wrapper = await initializedWrapper();
          await wrapper.signInWithOAuth(supabase.OAuthProvider.google);
          final event = nextSignInEvent(wrapper);

          await wrapper.exchangeCodeForSession('auth-code');
          final claim = await wrapper.claimFreshSignIn(await event);
          claim!.markHandled();

          expect(
            await wrapper.claimFreshSignIn(
              supabase.AuthState(
                supabase.AuthChangeEvent.signedIn,
                supabase.Session.fromJson(
                  sessionJson(accessToken: 'another-token'),
                ),
              ),
            ),
            isNull,
          );
        },
      );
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
