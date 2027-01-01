import 'package:construculator/libraries/analytics/testing/fake_analytics_repository.dart';
import 'package:construculator/libraries/auth/auth_manager_impl.dart';
import 'package:construculator/libraries/auth/check/testing/fake_active_user_provider.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/sign_in_links/sign_in_link_parser.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_notifier.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

const _email = 'test@example.com';

void main() {
  late FakeSupabaseWrapper wrapper;

  AuthManagerImpl buildManager(String? flavor) {
    // ignore: no_direct_instantiation, reason: the manager under test is built from its fakes
    final manager = AuthManagerImpl(
      wrapper: wrapper,
      authRepository: FakeAuthRepository(clock: FakeClockImpl()),
      authNotifier: FakeAuthNotifier(),
      sentryWrapper: FakeSentryWrapper(),
      analyticsRepository: FakeAnalyticsRepository(),
      currentCompanyResolver: () => null,
      clearKeptCompanyId: () async {},
      activeUserProvider: FakeActiveUserProvider(
        userIdOf: () => wrapper.currentUser?.id,
      ),
      // ignore: no_direct_instantiation, reason: the real parser decides the link of the flavor
      signInLinkParser: SignInLinkParser(flavor: flavor),
    );
    addTearDown(manager.dispose);
    return manager;
  }

  setUp(() => wrapper = FakeSupabaseWrapper(clock: FakeClockImpl()));

  group('AuthManagerImpl asks Supabase to send the user back to', () {
    for (final MapEntry(key: flavor, value: callbackLink) in {
      'fishfood': 'construculator-fishfood://login-callback',
      'dogfood': 'construculator-dogfood://login-callback',
      'prod': 'construculator://login-callback',
      null: 'construculator://login-callback',
    }.entries) {
      group('$callbackLink in the flavor $flavor', () {
        test('from a sign-up confirmation email', () async {
          await buildManager(flavor).registerWithEmail(_email, '5i2Un@D8Y9!');

          final call = wrapper.getMethodCallsFor('signUp').single;
          expect(call['redirectTo'], callbackLink);
        });

        test('from a one-time code or magic link email', () async {
          await buildManager(flavor).sendOtp(_email, OtpReceiver.email);

          final call = wrapper.getMethodCallsFor('signInWithOtp').single;
          expect(call['redirectTo'], callbackLink);
        });

        test('from a password recovery email', () async {
          await buildManager(flavor).resetPassword(_email);

          final call = wrapper
              .getMethodCallsFor('resetPasswordForEmail')
              .single;
          expect(call['redirectTo'], callbackLink);
        });
      });
    }
  });
}
