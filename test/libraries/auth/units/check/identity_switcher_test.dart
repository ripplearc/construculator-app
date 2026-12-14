import 'package:construculator/libraries/analytics/testing/fake_analytics_repository.dart';
import 'package:construculator/libraries/auth/check/identity_switcher.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeSentryWrapper sentry;
  late FakeAnalyticsRepository analytics;
  late FakeSupabaseWrapper wrapper;
  late IdentitySwitcher switcher;

  setUp(() {
    sentry = FakeSentryWrapper();
    analytics = FakeAnalyticsRepository();
    wrapper = FakeSupabaseWrapper(clock: FakeClockImpl());
    // ignore: no_direct_instantiation, reason: the class under test is built from its fakes
    switcher = IdentitySwitcher(
      sentryWrapper: sentry,
      analyticsRepository: analytics,
      wrapper: wrapper,
    );
  });

  group('IdentitySwitcher', () {
    test(
      'identifies the signed-in user after the old identity is cleared',
      () async {
        wrapper.setCurrentUser(FakeUser(id: 'user-b', createdAt: '2026-01-01'));

        await switcher.switchToSignedInUser();

        expect(sentry.userId, 'user-b');
        expect(analytics.callSequence, ['reset', 'identify']);
        expect(analytics.identifyCalls.single.userId, 'user-b');
      },
    );

    test(
      'clears the identity and identifies nobody when no one is signed in',
      () async {
        sentry.userId = 'user-a';

        await switcher.switchToSignedInUser();

        expect(sentry.userId, isNull);
        expect(analytics.callSequence, ['reset']);
        expect(analytics.identifyCalls, isEmpty);
      },
    );

    test(
      'clearIdentity deletes the breadcrumbs and clears both identities',
      () async {
        await sentry.addBreadcrumb(
          message: 'before sign-out',
          level: SentryEventLevel.info,
        );
        await sentry.setUser('user-a');

        await switcher.clearIdentity();

        expect(sentry.breadcrumbs, isEmpty);
        expect(sentry.userId, isNull);
        expect(analytics.resetCallCount, 1);
        expect(analytics.identifyCalls, isEmpty);
      },
    );

    test(
      'clearIdentity still clears the Sentry user and the analytics identity '
      'when deleting the breadcrumbs fails, and then rethrows that error',
      () async {
        sentry.shouldThrowOnClearBreadcrumbs = true;
        await sentry.setUser('user-a');

        await expectLater(switcher.clearIdentity(), throwsStateError);

        expect(sentry.userId, isNull);
        expect(analytics.resetCallCount, 1);
      },
    );
  });
}
