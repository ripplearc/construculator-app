import 'package:construculator/libraries/analytics/testing/fake_analytics_repository.dart';
import 'package:construculator/libraries/auth/auth_manager_impl.dart';
import 'package:construculator/libraries/auth/check/testing/fake_active_user_provider.dart';
import 'package:construculator/libraries/auth/data/models/auth_user.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/repositories/supabase_repository_impl.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_notifier.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/sentry_text_expectations.dart';

void main() {
  late FakeSupabaseWrapper supabaseWrapper;
  late AuthManager authManager;

  setUp(() {
    supabaseWrapper = FakeSupabaseWrapper(clock: FakeClockImpl())
      ..setCurrentUser(FakeUser(id: 'cred-1', createdAt: '2026-01-01'));
    // ignore: no_direct_instantiation, reason: the real manager and repository run on fakes
    authManager = AuthManagerImpl(
      wrapper: supabaseWrapper,
      // ignore: no_direct_instantiation, reason: the real manager and repository run on fakes
      authRepository: SupabaseRepositoryImpl(supabaseWrapper: supabaseWrapper),
      authNotifier: FakeAuthNotifier(),
      sentryWrapper: FakeSentryWrapper(),
      analyticsRepository: FakeAnalyticsRepository(),
      currentCompanyResolver: () => null,
      clearKeptCompanyId: () async {},
      activeUserProvider: FakeActiveUserProvider(userIdOf: () => 'cred-1'),
    );
    addTearDown(() async {
      await authManager.dispose();
      supabaseWrapper.dispose();
    });
  });

  final profile = User(
    id: 'user-1',
    credentialId: 'cred-1',
    email: leakedEmail,
    firstName: 'Test',
    lastName: 'User',
    professionalRole: 'Developer',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
    userStatus: UserProfileStatus.active,
    userPreferences: const {},
  );
  final operations = <String, Future<Object?> Function()>{
    'getUserProfile': () => authManager.getUserProfile('cred-1'),
    'createUserProfile': () => authManager.createUserProfile(profile),
    'updateUserProfile': () => authManager.updateUserProfile(profile),
    'updateUserEmail': () => authManager.updateUserEmail(leakedEmail),
    'updateUserPassword': () => authManager.updateUserPassword('5i2Un@D8Y9!'),
    'getProfessionalRoles': () => authManager.getProfessionalRoles(),
  };

  for (final operation in operations.entries) {
    for (final failure in <FailureCase>[
      (type: SupabaseExceptionType.unknown, code: null),
      (type: SupabaseExceptionType.socket, code: null),
    ]) {
      test('${operation.key} reports a $failure error once', () async {
        supabaseWrapper
          ..shouldThrowOnSelect = true
          ..selectExceptionType = failure.type
          ..shouldThrowOnInsert = true
          ..insertExceptionType = failure.type
          ..shouldThrowOnUpdate = true
          ..updateExceptionType = failure.type;
        final sentry = captureSentryForThisTest();

        await operation.value();

        expectReportedOnce(sentry, failure);
        expect(
          sentry.exceptions.map((e) => e.contexts!['log']['message']),
          everyElement(isNot(contains('code:'))),
        );
      });
    }
  }

  test('a rate limit is reported, because the whole project may be out of '
      'its email allowance', () async {
    supabaseWrapper
      ..shouldThrowOnOtp = true
      ..authErrorCode = SupabaseAuthErrorCode.rateLimited;
    final sentry = captureSentryForThisTest();

    final result = await authManager.sendOtp(leakedEmail, OtpReceiver.email);

    expect(result.errorType, AuthErrorType.rateLimited);
    expect(
      sentry.exceptions.single.contexts!['log']['message'],
      endsWith('failed with error (code: over_request_rate_limit)'),
    );
  });
}
