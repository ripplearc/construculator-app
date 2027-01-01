import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/data/models/auth_user.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier_controller.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_notifier.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/auth_manager_test_module.dart';

void main() {
  late FakeAuthNotifier authNotifier;
  late FakeAuthRepository authRepository;
  late FakeSupabaseWrapper supabaseWrapper;
  late AuthManager authManager;
  late Clock clock;
  const testEmail = 'test@example.com';

  User createTestUser() {
    return User(
      id: 'test-id',
      credentialId: 'test-cred-id',
      email: testEmail,
      firstName: 'Test',
      lastName: 'User',
      professionalRole: 'Developer',
      createdAt: clock.now(),
      updatedAt: clock.now(),
      userStatus: UserProfileStatus.active,
      userPreferences: {},
    );
  }

  setUp(() {
    Modular.init(AuthManagerTestModule());
    authNotifier = Modular.get<AuthNotifierController>() as FakeAuthNotifier;
    authRepository = Modular.get<AuthRepository>() as FakeAuthRepository;
    supabaseWrapper = Modular.get<SupabaseWrapper>() as FakeSupabaseWrapper;
    authManager = Modular.get<AuthManager>();
    clock = Modular.get<Clock>();
  });

  tearDown(() {
    AppLogger.setSentryWrapper(null);
    Modular.destroy();
  });

  group('getCurrentProfileId', () {
    const signInId = 'sign-in-id';

    void signIn() {
      authRepository.setCurrentCredentials(
        UserCredential(
          id: signInId,
          email: testEmail,
          metadata: const {},
          createdAt: clock.now(),
        ),
      );
    }

    test('returns the profile id, not the sign-in id', () async {
      signIn();
      authRepository.setUserProfile(
        createTestUser().copyWith(id: 'profile-id', credentialId: signInId),
      );

      final result = await authManager.getCurrentProfileId();

      expect(result.isSuccess, true);
      expect(result.data, 'profile-id');
      expect(authNotifier.userProfileChangedEvents, isEmpty);
    });

    test('returns the profile id of the token without a request', () async {
      signIn();
      supabaseWrapper.setInternalUserId('token-profile-id');
      authRepository.shouldThrowOnGetUserProfile = true;

      final result = await authManager.getCurrentProfileId();

      expect(result.isSuccess, true);
      expect(result.data, 'token-profile-id');
      expect(authRepository.getUserProfileCalls, isEmpty);
    });

    test('returns null and looks nothing up when signed out', () async {
      final result = await authManager.getCurrentProfileId();

      expect(result.isSuccess, true);
      expect(result.data, isNull);
      expect(authRepository.getUserProfileCalls, isEmpty);
    });

    test('returns null when the account has no profile', () async {
      signIn();

      final result = await authManager.getCurrentProfileId();

      expect(result.isSuccess, true);
      expect(result.data, isNull);
    });

    test('reports a failure to read the credentials', () async {
      final sentry = Modular.get<SentryWrapper>() as FakeSentryWrapper;
      AppLogger.setSentryWrapper(sentry);
      authRepository.shouldThrowOnGetCurrentCredentials = true;

      final result = await authManager.getCurrentProfileId();

      expect(result.errorType, AuthErrorType.serverError);
      expect(sentry.exceptions, hasLength(1));
    });

    test('returns a failure when the lookup throws', () async {
      signIn();
      authRepository.shouldThrowOnGetUserProfile = true;

      final result = await authManager.getCurrentProfileId();

      expect(result.isSuccess, false);
      expect(result.errorType, AuthErrorType.serverError);
    });
  });

  group('getCurrentProfileId over the real repository', () {
    late FakeSupabaseWrapper wrapper;
    late FakeSentryWrapper sentry;

    setUp(() {
      Modular.destroy();
      Modular.init(AuthManagerTestModule(realRepository: true));
      wrapper = Modular.get<SupabaseWrapper>() as FakeSupabaseWrapper;
      sentry = Modular.get<SentryWrapper>() as FakeSentryWrapper;
      AppLogger.setSentryWrapper(sentry);
      authManager = Modular.get<AuthManager>();
      wrapper.setCurrentUser(
        FakeUser(
          id: 'sign-in-id',
          email: testEmail,
          createdAt: DateTime.utc(2026).toIso8601String(),
        ),
      );
      wrapper.shouldThrowOnSelect = true;
    });

    for (final (exception, code, expected) in [
      (SupabaseExceptionType.timeout, null, AuthErrorType.timeout),
      (
        SupabaseExceptionType.postgrest,
        PostgresErrorCode.connectionFailure,
        AuthErrorType.timeout,
      ),
      (SupabaseExceptionType.socket, null, AuthErrorType.serverError),
    ]) {
      test('a ${exception.name} error gives ${expected.name} and is reported '
          'to Sentry only once', () async {
        wrapper.selectExceptionType = exception;
        wrapper.postgrestErrorCode = code;

        final result = await authManager.getCurrentProfileId();

        expect(result.errorType, expected);
        expect(
          sentry.exceptions
              .map((call) => call.tags!['logger_tag'])
              .where((tag) => tag != 'CurrentCompanyResolverImpl'),
          ['SupabaseRepositoryImpl'],
        );
      });
    }
  });
}
