import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/data/models/auth_user.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier_controller.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_notifier.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../../utils/auth_manager_test_module.dart';

void main() {
  late FakeAuthNotifier authNotifier;
  late FakeAuthRepository authRepository;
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

    test('returns a failure when the lookup throws', () async {
      signIn();
      authRepository.shouldThrowOnGetUserProfile = true;

      final result = await authManager.getCurrentProfileId();

      expect(result.isSuccess, false);
      expect(result.errorType, AuthErrorType.serverError);
    });
  });
}
