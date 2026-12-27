import 'dart:io';

import 'package:construculator/libraries/app_links/testing/fake_app_links_wrapper.dart';
import 'package:construculator/libraries/auth/sign_in_links/sign_in_link_handler.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/sentry_text_expectations.dart';

void main() {
  group('SignInLinkHandler', () {
    late FakeAppLinksWrapper appLinks;
    late FakeSupabaseWrapper supabaseWrapper;
    late SignInLinkHandler handler;

    List<Map<String, dynamic>> exchanges() =>
        supabaseWrapper.getMethodCallsFor('exchangeCodeForSession');

    setUp(() {
      // ignore: no_direct_instantiation, reason: the fakes and handler under test are built by hand
      appLinks = FakeAppLinksWrapper();
      // ignore: no_direct_instantiation, reason: the fakes and handler under test are built by hand
      supabaseWrapper = FakeSupabaseWrapper(clock: FakeClockImpl());
      // ignore: no_direct_instantiation, reason: the fakes and handler under test are built by hand
      handler = SignInLinkHandler(
        appLinks: appLinks,
        supabaseWrapper: supabaseWrapper,
      );
      addTearDown(() async {
        handler.dispose();
        appLinks.dispose();
        supabaseWrapper.dispose();
      });
    });

    group('a link with a code', () {
      test('signs the phone in and makes the sign-in fresh', () async {
        handler.start();
        final signedIn = supabaseWrapper.onAuthStateChange.first;

        appLinks.open(Uri.parse('construculator://login-callback?code=abc123'));

        final event = await signedIn;
        expect(exchanges().single['authCode'], 'abc123');
        expect(supabaseWrapper.isAuthenticated, isTrue);
        expect(await supabaseWrapper.claimFreshSignIn(event), isNotNull);
      });

      test(
        'is handled when it opened the app before start was called',
        () async {
          appLinks.open(
            Uri.parse('construculator://login-callback?code=abc123'),
          );
          final signedIn = supabaseWrapper.onAuthStateChange.first;

          handler.start();

          await signedIn;
          expect(exchanges().single['authCode'], 'abc123');
        },
      );

      test('that Supabase refuses leaves the phone signed out', () async {
        supabaseWrapper.shouldThrowOnExchangeCode = true;

        await handler.handle(
          Uri.parse('construculator://login-callback?code=abc123'),
        );

        expect(exchanges(), hasLength(1));
        expect(supabaseWrapper.isAuthenticated, isFalse);
      });
    });

    test(
      'a failure that is not an auth error does not escape or sign in',
      () async {
        supabaseWrapper.exchangeCodeFailure = 'storage failed';

        await handler.handle(
          Uri.parse('construculator://login-callback?code=abc123'),
        );

        expect(exchanges(), hasLength(1));
        expect(supabaseWrapper.isAuthenticated, isFalse);
      },
    );

    for (final failure in [
      (error: Exception('storage failed'), events: 1),
      (error: const SocketException('no signal'), events: 0),
    ]) {
      test('a sign-in that fails with ${failure.error} sends '
          '${failure.events} Sentry events', () async {
        final sentry = captureSentryForThisTest();
        supabaseWrapper.exchangeCodeFailure = failure.error;

        await handler.handle(
          Uri.parse('construculator://login-callback?code=abc123'),
        );

        expect(sentry.exceptions, hasLength(failure.events));
      });
    }

    test(
      'a link whose query cannot be read does not escape or sign in',
      () async {
        await handler.handle(
          Uri.parse('construculator://login-callback?code=%E0%A4%A'),
        );

        expect(exchanges(), isEmpty);
        expect(supabaseWrapper.isAuthenticated, isFalse);
      },
    );

    group('a link with an access token', () {
      for (final kind in [
        'magiclink',
        'signup',
        'recovery',
        'invite',
        'email_change',
      ]) {
        test('of a $kind link is refused without signing in', () async {
          await handler.handle(
            Uri.parse(
              'construculator://login-callback#access_token=t&refresh_token=r&expires_in=3600&token_type=bearer&type=$kind',
            ),
          );

          expect(exchanges(), isEmpty);
          expect(supabaseWrapper.getMethodCalls(), isEmpty);
          expect(supabaseWrapper.isAuthenticated, isFalse);
        });
      }

      test('is refused even when it also has a code', () async {
        await handler.handle(
          Uri.parse(
            'construculator://login-callback?code=abc123#access_token=t',
          ),
        );

        expect(exchanges(), isEmpty);
        expect(supabaseWrapper.isAuthenticated, isFalse);
      });
    });

    test('a link that reports an error does not sign in', () async {
      await handler.handle(
        Uri.parse(
          'construculator://login-callback?error=access_denied&code=abc123',
        ),
      );

      expect(exchanges(), isEmpty);
    });

    test('a link that is not about signing in is left alone', () async {
      await handler.handle(Uri.parse('construculator://projects/42'));

      expect(supabaseWrapper.getMethodCalls(), isEmpty);
    });

    test('a failure of the link stream does not stop later links', () async {
      handler.start();
      final signedIn = supabaseWrapper.onAuthStateChange.first;

      appLinks.fail(StateError('plugin failed'));
      appLinks.open(Uri.parse('construculator://login-callback?code=abc123'));

      await signedIn;
      expect(exchanges().single['authCode'], 'abc123');
    });

    group('start and dispose', () {
      test('listens to links once however often it is started', () {
        handler.start();

        expect(handler.start, returnsNormally);
        expect(appLinks.hasListener, isTrue);
      });

      test('stops listening when disposed', () async {
        handler.start();

        handler.dispose();

        expect(appLinks.hasListener, isFalse);
      });
    });
  });
}
