import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/data/models/auth_state.dart';
import 'package:construculator/libraries/auth/data/models/auth_user.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier_controller.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_manager.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_notifier.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/clock_test_module.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeAuthManager authManager;
  late FakeAuthNotifier authNotifier;
  late FakeAuthRepository authRepository;
  late FakeSupabaseWrapper wrapper;
  late Clock clock;
  late User testUser;

  const testEmail = 'test@example.com';
  const testPassword = '5i2Un@D8Y9!';
  const testUserId = 'test-test';

  User createTestUser() {
    return User(
      id: testUserId,
      credentialId: 'cred-$testUserId',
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

  createTestCredentials() {
    return UserCredential(
      id: testUserId,
      email: testEmail,
      metadata: {},
      createdAt: clock.now(),
    );
  }

  setUp(() {
    Modular.init(_TestAppModule());
    authNotifier = Modular.get<AuthNotifierController>() as FakeAuthNotifier;
    authRepository = Modular.get<AuthRepository>() as FakeAuthRepository;
    authManager = Modular.get<AuthManager>() as FakeAuthManager;
    wrapper = Modular.get<SupabaseWrapper>() as FakeSupabaseWrapper;
    clock = Modular.get<Clock>();
    testUser = createTestUser();
  });

  tearDown(() {
    Modular.destroy();
  });

  group('FakeAuthManager', () {
    test(
      'getCurrentCredentials should return null and isAuthenticated should be false on initialization',
      () {
        expect(authManager.isAuthenticated(), false);
        expect(authManager.getCurrentCredentials().data, null);
        expect(authNotifier.stateChangedEvents.length, 1);
        expect(
          authNotifier.stateChangedEvents.first.status,
          AuthStatus.unauthenticated,
        );
      },
    );

    test('dispose marks the manager as disposed and reset clears it', () async {
      await authManager.dispose();
      expect(authManager.isDisposed, true);

      authManager.reset();

      expect(authManager.isDisposed, false);
    });

    group('Input Validation', () {
      group('loginWithEmail validation', () {
        test(
          'loginWithEmail should reject empty email with invalidCredentials error',
          () async {
            final result = await authManager.loginWithEmail('', testPassword);

            expect(result.isSuccess, false);
            expect(result.errorType, AuthErrorType.emailRequired);
            expect(authManager.loginAttempts.length, 1);
            expect(authManager.loginAttempts.first.email, '');
          },
        );

        test(
          'loginWithEmail should reject invalid email format with invalidCredentials error',
          () async {
            final result = await authManager.loginWithEmail(
              'invalid-email',
              testPassword,
            );

            expect(result.isSuccess, false);
            expect(result.errorType, AuthErrorType.invalidEmail);
            expect(authManager.loginAttempts.length, 1);
            expect(authManager.loginAttempts.first.email, 'invalid-email');
          },
        );

        test('loginWithEmail should succeed with valid email format', () async {
          final result = await authManager.loginWithEmail(
            'user@example.com',
            testPassword,
          );

          expect(result.isSuccess, true);
          expect(authManager.loginAttempts.length, 1);
          expect(authManager.loginAttempts.first.email, 'user@example.com');
        });
      });

      group('password validation', () {
        test(
          'loginWithEmail should reject empty password with invalidCredentials error',
          () async {
            final result = await authManager.loginWithEmail(testEmail, '');

            expect(result.isSuccess, false);
            expect(result.errorType, AuthErrorType.passwordRequired);
            expect(authManager.loginAttempts.length, 1);
            expect(authManager.loginAttempts.first.password, '');
          },
        );

        test('loginWithEmail should accept any non-empty password', () async {
          final result = await authManager.loginWithEmail(testEmail, 'a');

          expect(result.isSuccess, true);
          expect(authManager.loginAttempts.length, 1);
          expect(authManager.loginAttempts.first.password, 'a');
        });
      });

      group('OTP validation', () {
        test(
          'verifyOtp should reject empty OTP with otpRequired error',
          () async {
            final result = await authManager.verifyOtp(
              testEmail,
              '',
              OtpReceiver.email,
            );

            expect(result.isSuccess, false);
            expect(result.errorType, AuthErrorType.otpRequired);
            expect(authManager.otpVerificationAttempts.length, 1);
            expect(authManager.otpVerificationAttempts.first.otp, '');
          },
        );

        test(
          'verifyOtp should reject short OTP with invalidOtp error',
          () async {
            final result = await authManager.verifyOtp(
              testEmail,
              '12345',
              OtpReceiver.email,
            );

            expect(result.isSuccess, false);
            expect(result.errorType, AuthErrorType.invalidOtp);
            expect(authManager.otpVerificationAttempts.length, 1);
            expect(authManager.otpVerificationAttempts.first.otp, '12345');
          },
        );

        test(
          'verifyOtp should reject long OTP with invalidOtp error',
          () async {
            final result = await authManager.verifyOtp(
              testEmail,
              '1234567',
              OtpReceiver.email,
            );

            expect(result.isSuccess, false);
            expect(result.errorType, AuthErrorType.invalidOtp);
            expect(authManager.otpVerificationAttempts.length, 1);
            expect(authManager.otpVerificationAttempts.first.otp, '1234567');
          },
        );

        test(
          'verifyOtp should reject invalid email with invalidEmail error',
          () async {
            final result = await authManager.verifyOtp(
              'invalid-email',
              '1234567',
              OtpReceiver.email,
            );

            expect(result.isSuccess, false);
            expect(result.errorType, AuthErrorType.invalidEmail);
            expect(authManager.otpVerificationAttempts.length, 1);
            expect(authManager.otpVerificationAttempts.first.otp, '1234567');
          },
        );

        test(
          'verifyOtp should reject non-numeric OTP with invalidOtp error',
          () async {
            final result = await authManager.verifyOtp(
              testEmail,
              '12a456',
              OtpReceiver.email,
            );

            expect(result.isSuccess, false);
            expect(result.errorType, AuthErrorType.invalidOtp);
            expect(authManager.otpVerificationAttempts.length, 1);
            expect(authManager.otpVerificationAttempts.first.otp, '12a456');
          },
        );

        test('verifyOtp should accept valid OTP format', () async {
          final result = await authManager.verifyOtp(
            testEmail,
            '123456',
            OtpReceiver.email,
          );

          expect(result.isSuccess, true);
          expect(authManager.otpVerificationAttempts.length, 1);
          expect(authManager.otpVerificationAttempts.first.otp, '123456');
        });
      });

      group('validation across operations', () {
        test(
          'sendOtp should reject invalid email with invalidEmail error',
          () async {
            final result = await authManager.sendOtp(
              'invalid-email',
              OtpReceiver.email,
            );

            expect(result.isSuccess, false);
            expect(result.errorType, AuthErrorType.invalidEmail);
            expect(authManager.otpSendAttempts.length, 1);
            expect(authManager.otpSendAttempts.first.address, 'invalid-email');
          },
        );

        test(
          'resetPassword should reject invalid email with invalidEmail error',
          () async {
            final result = await authManager.resetPassword('invalid-email');

            expect(result.isSuccess, false);
            expect(result.errorType, AuthErrorType.invalidEmail);
            expect(authManager.passwordResetAttempts.length, 1);
            expect(authManager.passwordResetAttempts.first, 'invalid-email');
          },
        );

        test(
          'isEmailRegistered should reject invalid email with invalidEmail error',
          () async {
            final result = await authManager.isEmailRegistered('invalid-email');

            expect(result.isSuccess, false);
            expect(result.errorType, AuthErrorType.invalidEmail);
            expect(authManager.emailCheckAttempts.length, 1);
            expect(authManager.emailCheckAttempts.first, 'invalid-email');
          },
        );

        test(
          'registerWithEmail should reject invalid email with invalidEmail error',
          () async {
            final result = await authManager.registerWithEmail(
              'invalid-email',
              testPassword,
            );

            expect(result.isSuccess, false);
            expect(result.errorType, AuthErrorType.invalidEmail);
            expect(authManager.registrationAttempts.length, 1);
            expect(
              authManager.registrationAttempts.first.email,
              'invalid-email',
            );
          },
        );

        test(
          'registerWithEmail should reject empty password with passwordRequired error',
          () async {
            final result = await authManager.registerWithEmail(testEmail, '');

            expect(result.isSuccess, false);
            expect(result.errorType, AuthErrorType.passwordRequired);
            expect(authManager.registrationAttempts.length, 1);
            expect(authManager.registrationAttempts.first.password, '');
          },
        );
      });
    });

    group('setAuthResponse configuration', () {
      test(
        'setAuthResponse should properly configure authentication response behavior',
        () async {
          authManager.setAuthResponse(
            succeed: false,
            errorMessage: 'Custom error',
            errorType: AuthErrorType.invalidCredentials,
          );

          final result = await authManager.loginWithEmail(
            testEmail,
            testPassword,
          );

          expect(result.isSuccess, false);
          expect(result.errorType, AuthErrorType.invalidCredentials);

          authManager.setAuthResponse(succeed: true);

          final successResult = await authManager.loginWithEmail(
            testEmail,
            testPassword,
          );

          expect(successResult.isSuccess, true);
        },
      );
    });

    group('Authentication Operations', () {
      test(
        'loginWithEmail should update state and track attempt on success',
        () async {
          final result = await authManager.loginWithEmail(
            testEmail,
            testPassword,
          );

          expect(result.isSuccess, true);
          expect(result.data!.email, testEmail);
          expect(result.data!.id, 'test-test');
          expect(authManager.isAuthenticated(), true);
          expect(authManager.loginAttempts.length, 1);
          expect(authManager.loginAttempts.first.email, testEmail);
          expect(authManager.loginAttempts.first.password, testPassword);
          expect(authNotifier.stateChangedEvents.length, 2);
          expect(
            authNotifier.stateChangedEvents.last.status,
            AuthStatus.authenticated,
          );
        },
      );

      test(
        'loginWithEmail should return error and not update state on failure',
        () async {
          authManager.setAuthResponse(
            succeed: false,
            errorMessage: 'Invalid credentials',
            errorType: AuthErrorType.invalidCredentials,
          );

          final result = await authManager.loginWithEmail(
            testEmail,
            testPassword,
          );

          expect(result.isSuccess, false);
          expect(result.errorType, AuthErrorType.invalidCredentials);
          expect(authManager.isAuthenticated(), false);
          expect(authManager.loginAttempts.length, 1);
          expect(authNotifier.stateChangedEvents.length, 1);
          expect(
            authNotifier.stateChangedEvents.last.status,
            AuthStatus.unauthenticated,
          );
        },
      );

      test(
        'registerWithEmail should update state and track attempt on success',
        () async {
          final result = await authManager.registerWithEmail(
            testEmail,
            testPassword,
          );

          expect(result.isSuccess, true);
          expect(result.data!.email, testEmail);
          expect(result.data!.id, 'test-test');
          expect(authManager.isAuthenticated(), true);
          expect(authManager.registrationAttempts.length, 1);
          expect(authManager.registrationAttempts.first.email, testEmail);
          expect(authManager.registrationAttempts.first.password, testPassword);
          expect(authNotifier.stateChangedEvents.length, 2);
          expect(
            authNotifier.stateChangedEvents.last.status,
            AuthStatus.authenticated,
          );
        },
      );

      test(
        'registerWithEmail should return error and not update state on failure',
        () async {
          authManager.setAuthResponse(
            succeed: false,
            errorMessage: 'Registration failed',
            errorType: AuthErrorType.registrationFailure,
          );

          final result = await authManager.registerWithEmail(
            testEmail,
            testPassword,
          );

          expect(result.isSuccess, false);
          expect(result.errorType, AuthErrorType.registrationFailure);
          expect(authManager.isAuthenticated(), false);
          expect(authManager.registrationAttempts.length, 1);
          expect(authNotifier.stateChangedEvents.length, 1);
          expect(
            authNotifier.stateChangedEvents.last.status,
            AuthStatus.unauthenticated,
          );
        },
      );
    });

    group('OTP Operations', () {
      test('sendOtp should track attempt and return success', () async {
        final result = await authManager.sendOtp(testEmail, OtpReceiver.email);

        expect(result.isSuccess, true);
        expect(authManager.otpSendAttempts.length, 1);
        expect(authManager.otpSendAttempts.first.address, testEmail);
        expect(authManager.otpSendAttempts.first.receiver, OtpReceiver.email);
      });

      test('sendOtp should return error on failure', () async {
        authManager.setAuthResponse(
          succeed: false,
          errorMessage: 'Failed to send OTP',
          errorType: AuthErrorType.serverError,
        );

        final result = await authManager.sendOtp(testEmail, OtpReceiver.email);

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.serverError);
        expect(authManager.otpSendAttempts.length, 1);
      });

      test(
        'verifyOtp should update state and track attempt on success',
        () async {
          final result = await authManager.verifyOtp(
            testEmail,
            '123456',
            OtpReceiver.email,
          );

          expect(result.isSuccess, true);
          expect(result.data!.email, testEmail);
          expect(authManager.isAuthenticated(), true);
          expect(authManager.otpVerificationAttempts.length, 1);
          expect(authManager.otpVerificationAttempts.first.address, testEmail);
          expect(authManager.otpVerificationAttempts.first.otp, '123456');
          expect(authNotifier.stateChangedEvents.length, 2);
          expect(
            authNotifier.stateChangedEvents.last.status,
            AuthStatus.authenticated,
          );
        },
      );

      test(
        'verifyOtp should return error and not update state on failure',
        () async {
          authManager.setAuthResponse(
            succeed: false,
            errorMessage: 'Invalid verification code',
            errorType: AuthErrorType.invalidCredentials,
          );

          final result = await authManager.verifyOtp(
            testEmail,
            '123456',
            OtpReceiver.email,
          );

          expect(result.isSuccess, false);
          expect(result.errorType, AuthErrorType.invalidCredentials);
          expect(authManager.isAuthenticated(), false);
          expect(authManager.otpVerificationAttempts.length, 1);
          expect(authNotifier.stateChangedEvents.length, 1);
          expect(
            authNotifier.stateChangedEvents.last.status,
            AuthStatus.unauthenticated,
          );
        },
      );
    });

    group('Password Reset', () {
      test('resetPassword should track attempt and return success', () async {
        final result = await authManager.resetPassword(testEmail);

        expect(result.isSuccess, true);
        expect(result.data, true);
        expect(authManager.passwordResetAttempts.length, 1);
        expect(authManager.passwordResetAttempts.first, testEmail);
      });

      test('resetPassword should return error on failure', () async {
        authManager.setAuthResponse(
          succeed: false,
          errorMessage: 'Password reset failed',
          errorType: AuthErrorType.serverError,
        );

        final result = await authManager.resetPassword(testEmail);

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.serverError);
        expect(authManager.passwordResetAttempts.length, 1);
      });
    });

    group('Email Registration Check', () {
      test(
        'isEmailRegistered should track attempt and return success',
        () async {
          final result = await authManager.isEmailRegistered(testEmail);

          expect(result.isSuccess, true);
          expect(result.data, true);
          expect(authManager.emailCheckAttempts.length, 1);
          expect(authManager.emailCheckAttempts.first, testEmail);
        },
      );

      test('isEmailRegistered should return error on failure', () async {
        authManager.setAuthResponse(
          succeed: false,
          errorMessage: 'Email check failed',
          errorType: AuthErrorType.serverError,
        );

        final result = await authManager.isEmailRegistered(testEmail);

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.serverError);
        expect(authManager.emailCheckAttempts.length, 1);
      });
    });

    group('Logout', () {
      test('logout should clear state and track attempt on success', () async {
        await authManager.loginWithEmail(testEmail, testPassword);
        authNotifier.stateChangedEvents.clear();

        final result = await authManager.logout();

        expect(result.isSuccess, true);
        expect(authManager.isAuthenticated(), false);
        expect(authManager.logoutAttempts.length, 1);
        expect(authManager.getCurrentCredentials().data, null);
        expect(authNotifier.stateChangedEvents.length, 1);
        expect(
          authNotifier.stateChangedEvents.last.status,
          AuthStatus.unauthenticated,
        );
      });

      test(
        'logout should return error and maintain state on failure',
        () async {
          await authManager.loginWithEmail(testEmail, testPassword);
          authNotifier.stateChangedEvents.clear();

          authManager.setAuthResponse(
            succeed: false,
            errorMessage: 'Logout failed',
            errorType: AuthErrorType.serverError,
          );

          final result = await authManager.logout();

          expect(result.isSuccess, false);
          expect(result.errorType, AuthErrorType.serverError);
          expect(authManager.isAuthenticated(), true);
          expect(authManager.logoutAttempts.length, 1);
          expect(authNotifier.stateChangedEvents.isEmpty, true);
        },
      );
    });

    group('User Profile Management', () {
      setUp(() {
        authRepository.setUserProfile(testUser);
      });

      test(
        'createUserProfile should create and return profile on success',
        () async {
          final result = await authManager.createUserProfile(testUser);

          expect(result.isSuccess, true);
          expect(result.data!.credentialId, testUser.credentialId);
          expect(result.data!.email, testUser.email);
          expect(result.data!.firstName, testUser.firstName);
          expect(result.data!.lastName, testUser.lastName);
          expect(result.data!.professionalRole, testUser.professionalRole);
          expect(authRepository.createProfileCalls.length, 1);
        },
      );

      test('createUserProfile should return error on failure', () async {
        authManager.setAuthResponse(
          succeed: false,
          errorMessage: 'Failed to create profile',
          errorType: AuthErrorType.serverError,
        );

        final result = await authManager.createUserProfile(testUser);

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.serverError);
        expect(authRepository.createProfileCalls.length, 0);
        expect(authNotifier.userProfileChangedEvents.isEmpty, true);
      });

      test(
        'getUserProfile should return user profile by credentialId',
        () async {
          authRepository.setUserProfile(testUser);
          final result = await authManager.getUserProfile(
            testUser.credentialId!,
          );

          expect(result.isSuccess, true);
          expect(result.data!.id, testUser.id);
          expect(authRepository.getUserProfileCalls.length, 1);
        },
      );

      test('getUserProfile should return error on failure', () async {
        authManager.setAuthResponse(
          succeed: false,
          errorMessage: 'Failed to get profile',
          errorType: AuthErrorType.serverError,
        );

        final result = await authManager.getUserProfile(testUserId);

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.serverError);
        expect(authRepository.getUserProfileCalls.length, 0);
        expect(authNotifier.userProfileChangedEvents.isEmpty, true);
      });

      test(
        'updateUserProfile should update and return profile on success',
        () async {
          final result = await authManager.updateUserProfile(testUser);

          expect(result.isSuccess, true);
          expect(result.data!.credentialId, testUser.credentialId);
          expect(result.data!.email, testUser.email);
          expect(result.data!.firstName, testUser.firstName);
          expect(result.data!.lastName, testUser.lastName);
          expect(result.data!.professionalRole, testUser.professionalRole);
          expect(authRepository.updateProfileCalls.length, 1);
        },
      );

      test('updateUserProfile should return error on failure', () async {
        authManager.setAuthResponse(
          succeed: false,
          errorMessage: 'Failed to update profile',
          errorType: AuthErrorType.serverError,
        );

        final result = await authManager.updateUserProfile(testUser);

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.serverError);
        expect(authRepository.updateProfileCalls.length, 0);
        expect(authNotifier.userProfileChangedEvents.isEmpty, true);
      });
    });

    group('getCurrentProfileId', () {
      test('returns the id of the profile of the signed-in account', () async {
        authRepository.setCurrentCredentials(createTestCredentials());
        authManager.setCurrentCredential(createTestCredentials());
        authRepository.setUserProfile(
          createTestUser().copyWith(id: 'profile-id', credentialId: testUserId),
        );

        final result = await authManager.getCurrentProfileId();

        expect(result.data, 'profile-id');
      });

      test('returns null when signed out', () async {
        final result = await authManager.getCurrentProfileId();

        expect(result.isSuccess, true);
        expect(result.data, isNull);
      });

      test('fails with the configured error', () async {
        authManager.setAuthResponse(
          succeed: false,
          errorType: AuthErrorType.serverError,
        );

        final result = await authManager.getCurrentProfileId();

        expect(result.errorType, AuthErrorType.serverError);
      });

      test('fails when the repository lookup throws', () async {
        authManager.setCurrentCredential(createTestCredentials());
        authRepository.shouldThrowOnGetUserProfile = true;

        final result = await authManager.getCurrentProfileId();

        expect(result.errorType, AuthErrorType.serverError);
      });

      test('fails with the profile lookup error', () async {
        authManager.getUserProfileErrorType = AuthErrorType.connectionError;

        final result = await authManager.getCurrentProfileId();

        expect(result.errorType, AuthErrorType.connectionError);
      });
    });

    group('User Credentials Update', () {
      test(
        'updateUserEmail should update both email and password successfully',
        () async {
          authRepository.setCurrentCredentials(createTestCredentials());
          final initialEvent = expectLater(
            authNotifier.onAuthStateChanged,
            emits(
              predicate<AuthState>(
                (state) => state.status == AuthStatus.authenticated,
              ),
            ),
          );
          final result = await authManager.updateUserEmail('new@example.com');

          expect(result.isSuccess, true);
          expect(result.data, isNotNull);
          expect(result.data!.email, equals('new@example.com'));
          await initialEvent;
          expect(authNotifier.stateChangedEvents.length, 2);
          expect(
            authNotifier.stateChangedEvents.last.status,
            AuthStatus.authenticated,
          );
        },
      );

      test(
        'updateUserEmail should update only email when password is null',
        () async {
          authRepository.setCurrentCredentials(createTestCredentials());

          final result = await authManager.updateUserEmail('new@example.com');

          expect(result.isSuccess, true);
          expect(result.data, isNotNull);
          expect(result.data!.email, equals('new@example.com'));
        },
      );

      test(
        'updateUserPassword should update only password when email is null',
        () async {
          authRepository.setCurrentCredentials(createTestCredentials());
          final result = await authManager.updateUserPassword('newpassword123');

          expect(result.isSuccess, true);
          expect(result.data, isNotNull);
        },
      );

      test(
        'updateUserEmail should return error when configured to fail',
        () async {
          authManager.setAuthResponse(succeed: false);
          final result = await authManager.updateUserEmail('new@example.com');

          expect(result.isSuccess, false);
          expect(result.errorType, AuthErrorType.serverError);
        },
      );
    });

    group('Professional Roles', () {
      test('getProfessionalRoles should return success', () async {
        wrapper.addTableData('professional_roles', [
          {'id': '1', 'name': 'Developer'},
        ]);
        final result = await authManager.getProfessionalRoles();
        expect(result.isSuccess, true);
        expect(result.data, isNotEmpty);
        expect(result.data!.length, 1);
        expect(result.data!.first.id, '1');
        expect(result.data!.first.name, 'Developer');
      });
    });

    test('reset should clear all tracking and state', () async {
      await authManager.loginWithEmail(testEmail, testPassword);
      await authManager.sendOtp(testEmail, OtpReceiver.email);
      await authManager.resetPassword(testEmail);
      authNotifier.stateChangedEvents.clear();

      authManager.reset();

      expect(authManager.loginAttempts, isEmpty);
      expect(authManager.registrationAttempts, isEmpty);
      expect(authManager.otpSendAttempts, isEmpty);
      expect(authManager.otpVerificationAttempts, isEmpty);
      expect(authManager.passwordResetAttempts, isEmpty);
      expect(authManager.emailCheckAttempts, isEmpty);
      expect(authManager.logoutAttempts, isEmpty);
      expect(authManager.isAuthenticated(), false);
      expect(authManager.getCurrentCredentials().data, null);
    });
  });
}

class _TestAppModule extends Module {
  @override
  List<Module> get imports => [ClockTestModule()];
  @override
  void binds(Injector i) {
    i.addSingleton<AuthNotifierController>(() => FakeAuthNotifier());
    i.addSingleton<AuthRepository>(() => FakeAuthRepository(clock: i()));
    i.addSingleton<SupabaseWrapper>(() => FakeSupabaseWrapper(clock: i()));
    i.add<AuthManager>(
      () => FakeAuthManager(
        authNotifier: i(),
        authRepository: i(),
        wrapper: i(),
        clock: i(),
      ),
    );
  }
}
