import 'dart:async';

import 'package:construculator/libraries/analytics/domain/entities/analytics_event.dart';
import 'package:construculator/libraries/analytics/domain/entities/analytics_user_properties.dart';
import 'package:construculator/libraries/analytics/domain/repositories/analytics_repository.dart';
import 'package:construculator/libraries/analytics/testing/fake_analytics_repository.dart';
import 'package:construculator/libraries/auth/auth_manager_impl.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/testing/fake_active_user_provider.dart';
import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/data/models/auth_state.dart';
import 'package:construculator/libraries/auth/data/models/auth_user.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier_controller.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_notifier.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/company/data/current_company_resolver_impl.dart';
import 'package:construculator/libraries/company/data/data_source/interfaces/local_current_company_data_source.dart';
import 'package:construculator/libraries/company/data/data_source/powersync_local_current_company_data_source.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/company/testing/fake_current_company_database.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/session/interfaces/session_service.dart';
import 'package:construculator/libraries/session/testing/fake_session_service.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/clock_test_module.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;
import '../../../utils/sentry_text_expectations.dart';

void main() {
  late FakeAuthNotifier authNotifier;
  late FakeAuthRepository authRepository;
  late FakeSupabaseWrapper supabaseWrapper;
  late FakeSentryWrapper sentryWrapper;
  late FakeAnalyticsRepository analyticsRepository;
  late CurrentCompanyResolver currentCompanyResolver;
  late AuthManager authManager;
  late Clock clock;
  const testEmail = 'test@example.com';
  const testPassword = '5i2Un@D8Y9!';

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
    Modular.init(_TestAppModule());
    authNotifier = Modular.get<AuthNotifierController>() as FakeAuthNotifier;
    authRepository = Modular.get<AuthRepository>() as FakeAuthRepository;
    supabaseWrapper = Modular.get<SupabaseWrapper>() as FakeSupabaseWrapper;
    sentryWrapper = Modular.get<SentryWrapper>() as FakeSentryWrapper;
    analyticsRepository =
        Modular.get<AnalyticsRepository>() as FakeAnalyticsRepository;
    currentCompanyResolver = Modular.get<CurrentCompanyResolver>();
    authManager = Modular.get<AuthManager>();
    clock = Modular.get<Clock>();
  });

  tearDown(() {
    AppLogger.setSentryWrapper(null);
    sentryWrapper.reset();
    analyticsRepository.resetFake();
    Modular.destroy();
  });

  group('AuthManagerImpl', () {
    group('Initialization and State Management', () {
      test('should stop forwarding auth state events after dispose', () async {
        authNotifier.reset();
        final user = FakeUser(
          email: testEmail,
          id: 'test-id',
          createdAt: clock.now().toIso8601String(),
          appMetadata: {},
        );

        supabaseWrapper.setCurrentUser(user);
        await Modular.get<ActiveUserProvider>().whenFinishedFor('test-id');
        expect(authNotifier.stateChangedEvents, hasLength(1));

        authNotifier.reset();
        await authManager.dispose();
        supabaseWrapper.setCurrentUser(null);

        expect(authNotifier.stateChangedEvents, isEmpty);
      });

      test(
        'should initialize with authenticated state when user exists',
        () async {
          authNotifier.reset();

          // Subscribe before emitting: the fake's auth stream delivers
          // synchronously, so an event raised first would be missed.
          final initialEvent = expectLater(
            authNotifier.onAuthStateChanged,
            emits(
              predicate<AuthState>(
                (state) => state.status == AuthStatus.authenticated,
              ),
            ),
          );

          supabaseWrapper.setCurrentUser(
            FakeUser(
              email: testEmail,
              id: 'test-id',
              createdAt: clock.now().toIso8601String(),
              appMetadata: {},
            ),
          );

          await initialEvent;
          expect(authNotifier.stateChangedEvents.length, 1);
          expect(
            authNotifier.stateChangedEvents[0].status,
            AuthStatus.authenticated,
          );
          expect(authNotifier.stateChangedEvents[0].user!.email, testEmail);
        },
      );

      test('should call setUser and identify when constructed with an '
          'already-authenticated (resumed) session', () async {
        // setUp() already constructed `authManager` with no session, so
        // no identify()/setUser() calls should be recorded yet.
        sentryWrapper.reset();
        analyticsRepository.resetFake();

        // Set the session on the shared fake wrapper before asking for a
        // new AuthManager instance, mirroring a persisted Supabase
        // session found at cold start. `AuthManager` is bound as a
        // factory (see `_TestAppModule.binds`), so this Modular.get call
        // constructs a brand-new AuthManagerImpl and re-runs
        // `_initAuthListener()` against the now-authenticated wrapper.
        supabaseWrapper.setCurrentUser(
          FakeUser(
            email: testEmail,
            id: 'resumed-user-id',
            createdAt: clock.now().toIso8601String(),
          ),
        );

        final authenticated = expectLater(
          authNotifier.onAuthStateChanged,
          emits(
            predicate<AuthState>((s) => s.status == AuthStatus.authenticated),
          ),
        );
        final resumedManager = Modular.get<AuthManager>();
        await authenticated;

        expect(resumedManager.isAuthenticated(), true);
        expect(sentryWrapper.userId, 'resumed-user-id');
        expect(analyticsRepository.identifyCalls, hasLength(1));
        expect(
          analyticsRepository.identifyCalls.single.userId,
          'resumed-user-id',
        );
        expect(
          analyticsRepository.identifyCalls.single.properties,
          const AnalyticsUserProperties(),
        );
      });

      test('should not call setUser or identify again when the auth stream '
          'later replays a signedIn event for the same resumed session', () {
        final resumedUser = FakeUser(
          email: testEmail,
          id: 'resumed-user-id',
          createdAt: clock.now().toIso8601String(),
        );

        // Construct the resumed-session manager first; this is the one
        // call site that identifies the user (the cold-start branch).
        supabaseWrapper.setCurrentUser(resumedUser);
        Modular.get<AuthManager>();

        sentryWrapper.reset();
        analyticsRepository.resetFake();

        // Simulate Supabase's auth stream redundantly re-emitting
        // `signedIn` for the same already-authenticated session. The
        // `.listen()` callback's `signedIn` branch intentionally does not
        // call setUser()/identify() (only the cold-start `isAuthenticated`
        // branch does), so this must not produce another call.
        supabaseWrapper.setCurrentUser(resumedUser);

        expect(sentryWrapper.userId, isNull);
        expect(analyticsRepository.identifyCalls, isEmpty);
      });

      test('should not call setUser or identify when constructed with no '
          'authenticated session', () {
        // `authManager` from setUp() was constructed while
        // `supabaseWrapper` had no current user, exercising the
        // unauthenticated cold-start branch.
        expect(supabaseWrapper.isAuthenticated, false);
        expect(sentryWrapper.userId, isNull);
        expect(analyticsRepository.identifyCalls, isEmpty);
      });

      test(
        'loginWithEmail should emit authenticated state on success',
        () async {
          final loginEvent = expectLater(
            authNotifier.onAuthStateChanged,
            emits(
              predicate<AuthState>(
                (state) =>
                    state.status == AuthStatus.authenticated &&
                    state.user!.email == testEmail,
              ),
            ),
          );

          final result = await authManager.loginWithEmail(
            testEmail,
            testPassword,
          );
          expect(result.isSuccess, true);
          await loginEvent;
        },
      );

      test('loginWithEmail should fail when user is not found', () async {
        supabaseWrapper.shouldReturnNullUser = true;

        final result = await authManager.loginWithEmail(
          testEmail,
          testPassword,
        );

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.invalidCredentials);
      });

      test('logout should emit unauthenticated state', () async {
        await authManager.loginWithEmail(testEmail, testPassword);

        final logoutEvent = expectLater(
          authNotifier.onAuthStateChanged,
          emits(
            predicate<AuthState>(
              (state) => state.status == AuthStatus.unauthenticated,
            ),
          ),
        );

        final result = await authManager.logout();
        expect(result.isSuccess, true);
        await logoutEvent;
      });

      test('session expiry should emit unauthenticated state', () async {
        await authManager.loginWithEmail(testEmail, testPassword);

        final expiryEvent = expectLater(
          authNotifier.onAuthStateChanged,
          emits(
            predicate<AuthState>(
              (state) => state.status == AuthStatus.unauthenticated,
            ),
          ),
        );

        supabaseWrapper.setAuthStreamError(
          'Auth session missing',
          exception: supabase.AuthSessionMissingException(),
        );
        await expiryEvent;
      });

      test('network error should emit connection error state', () async {
        await authManager.loginWithEmail(testEmail, testPassword);

        final errorEvent = expectLater(
          authNotifier.onAuthStateChanged,
          emits(
            predicate<AuthState>(
              (state) => state.status == AuthStatus.connectionError,
            ),
          ),
        );

        supabaseWrapper.setAuthStreamError(
          'Network error',
          exception: supabase.AuthException('Network error'),
        );
        await errorEvent;
      });

      test(
        'stream error breadcrumb holds the error type and not the error text',
        () {
          AppLogger.setSentryWrapper(sentryWrapper);

          supabaseWrapper.setAuthStreamError(
            'unused',
            exception: const FormatException(
              'refresh_token=secret-session-value',
            ),
          );

          final breadcrumb = sentryWrapper.breadcrumbs.singleWhere(
            (call) =>
                call.message == '[AuthManagerImpl] Error in auth state stream',
          );
          expect(breadcrumb.data, {'error': 'FormatException'});
        },
      );

      test('should transition through expected auth states', () async {
        final eventListener = expectLater(
          authNotifier.onAuthStateChanged,
          emitsInOrder([
            predicate<AuthState>(
              (state) => state.status == AuthStatus.authenticated,
            ),
            predicate<AuthState>(
              (state) => state.status == AuthStatus.unauthenticated,
            ),
            predicate<AuthState>(
              (state) => state.status == AuthStatus.connectionError,
            ),
            predicate<AuthState>(
              (state) => state.status == AuthStatus.unauthenticated,
            ),
          ]),
        );
        await authManager.loginWithEmail(testEmail, testPassword);
        supabaseWrapper.setAuthStreamError(
          'Auth session missing',
          exception: supabase.AuthSessionMissingException(),
        );
        supabaseWrapper.setAuthStreamError(
          'Network error',
          exception: supabase.AuthException('Network error'),
        );
        await authManager.logout();

        await eventListener;

        expect(authNotifier.stateChangedEvents.map((s) => s.status), [
          AuthStatus.unauthenticated,
          AuthStatus.authenticated,
          AuthStatus.unauthenticated,
          AuthStatus.connectionError,
          AuthStatus.unauthenticated,
        ]);
      });
    });

    group('Session', () {
      late FakeSessionService sessionService;

      FakeUser signedInUser() => FakeUser(
        email: testEmail,
        id: 'test-id',
        createdAt: clock.now().toIso8601String(),
        appMetadata: {},
      );

      setUp(() {
        sessionService = Modular.get<SessionService>() as FakeSessionService;
      });

      test('does not start a session when nobody is signed in', () {
        expect(sessionService.isActive, false);
        expect(sessionService.startCount, 0);
      });

      test('does not start a session when a user signs in, because the '
          'sign-in check does', () async {
        final signedIn = expectLater(
          authNotifier.onAuthStateChanged,
          emits(
            predicate<AuthState>((s) => s.status == AuthStatus.authenticated),
          ),
        );

        supabaseWrapper.setCurrentUser(signedInUser());
        await signedIn;

        expect(sessionService.startCount, 0);
      });

      test('clears the company id kept on the device on sign-out when no '
          'session resolver exists', () async {
        await authManager.dispose();
        final localDataSource = Modular.get<LocalCurrentCompanyDataSource>();
        await localDataSource.saveCompanyId(
          userId: 'test-id',
          companyId: 'company-1',
        );
        // ignore: no_direct_instantiation, reason: needs a manager that has no session resolver, as at start-up with an expired token
        final managerWithoutSession = AuthManagerImpl(
          wrapper: supabaseWrapper,
          authRepository: authRepository,
          authNotifier: authNotifier,
          sentryWrapper: sentryWrapper,
          analyticsRepository: analyticsRepository,
          currentCompanyResolver: () => null,
          clearKeptCompanyId: localDataSource.clearCompanyId,
          activeUserProvider: Modular.get<ActiveUserProvider>(),
        );
        addTearDown(managerWithoutSession.dispose);
        supabaseWrapper.setCurrentUser(signedInUser());
        final signedOut = expectLater(
          authNotifier.onAuthStateChanged,
          emitsThrough(
            predicate<AuthState>((s) => s.status == AuthStatus.unauthenticated),
          ),
        );

        supabaseWrapper.setCurrentUser(null);
        await signedOut;

        expect(await localDataSource.loadCompanyId('test-id'), isNull);
      });
    });

    group('Authentication Operations', () {
      test(
        'loginWithEmail should authenticate and update state on success',
        () async {
          final loginEvent = expectLater(
            authNotifier.onAuthStateChanged,
            emits(
              predicate<AuthState>(
                (state) => state.status == AuthStatus.authenticated,
              ),
            ),
          );
          final result = await authManager.loginWithEmail(
            testEmail,
            testPassword,
          );
          expect(result.isSuccess, true);
          expect(result.data!.email, testEmail);
          await loginEvent;
          expect(authNotifier.stateChangedEvents.length, 2);
          expect(
            authNotifier.stateChangedEvents[0].status,
            AuthStatus.unauthenticated,
          );
          expect(
            authNotifier.stateChangedEvents[1].status,
            AuthStatus.authenticated,
          );
          expect(
            supabaseWrapper.getMethodCallsFor('signInWithPassword').length,
            1,
          );
        },
      );

      test('loginWithEmail should handle authentication failure', () async {
        supabaseWrapper.shouldThrowOnSignIn = true;
        supabaseWrapper.signInErrorMessage = 'Invalid credentials';
        supabaseWrapper.authErrorCode =
            SupabaseAuthErrorCode.invalidCredentials;

        final result = await authManager.loginWithEmail(
          testEmail,
          testPassword,
        );

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.invalidCredentials);
        expect(
          authNotifier.stateChangedEvents.last.status,
          AuthStatus.unauthenticated,
        );
      });

      test(
        'registerWithEmail should create account and authenticate on success',
        () async {
          final registerEvent = expectLater(
            authNotifier.onAuthStateChanged,
            emits(
              predicate<AuthState>(
                (state) => state.status == AuthStatus.authenticated,
              ),
            ),
          );
          final result = await authManager.registerWithEmail(
            testEmail,
            testPassword,
          );

          expect(result.isSuccess, true);
          expect(result.data!.email, testEmail);
          await registerEvent;
          expect(authNotifier.stateChangedEvents.length, 2);
          expect(
            authNotifier.stateChangedEvents[0].status,
            AuthStatus.unauthenticated,
          );
          expect(
            authNotifier.stateChangedEvents[1].status,
            AuthStatus.authenticated,
          );
          expect(supabaseWrapper.getMethodCallsFor('signUp').length, 1);
        },
      );

      test('registerWithEmail should handle registration failure', () async {
        supabaseWrapper.shouldThrowOnSignUp = true;
        supabaseWrapper.signUpErrorMessage = 'Registration failed';
        supabaseWrapper.authErrorCode =
            SupabaseAuthErrorCode.registrationFailure;

        final result = await authManager.registerWithEmail(
          testEmail,
          testPassword,
        );

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.registrationFailure);
      });

      test('registerWithEmail should fail when user creation fails', () async {
        supabaseWrapper.shouldReturnNullUser = true;

        final result = await authManager.registerWithEmail(
          testEmail,
          testPassword,
        );

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.registrationFailure);
      });

      test('sendOtp should successfully send verification code', () async {
        final result = await authManager.sendOtp(testEmail, OtpReceiver.email);

        expect(result.isSuccess, true);
        expect(supabaseWrapper.getMethodCallsFor('signInWithOtp').length, 1);
      });

      test('sendOtp should handle sending failure', () async {
        supabaseWrapper.shouldThrowOnOtp = true;
        supabaseWrapper.otpErrorMessage = 'Failed to send OTP';
        supabaseWrapper.authErrorCode = SupabaseAuthErrorCode.timeout;

        final result = await authManager.sendOtp(testEmail, OtpReceiver.email);

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.timeout);
      });

      test(
        'verifyOtp should authenticate user on successful verification',
        () async {
          final verifyOtpEvent = expectLater(
            authNotifier.onAuthStateChanged,
            emits(
              predicate<AuthState>(
                (state) => state.status == AuthStatus.authenticated,
              ),
            ),
          );
          final result = await authManager.verifyOtp(
            testEmail,
            '123456',
            OtpReceiver.email,
          );

          expect(result.isSuccess, true);
          expect(result.data!.email, testEmail);
          await verifyOtpEvent;
          expect(authNotifier.stateChangedEvents.length, 2);
          expect(
            authNotifier.stateChangedEvents[0].status,
            AuthStatus.unauthenticated,
          );
          expect(
            authNotifier.stateChangedEvents[1].status,
            AuthStatus.authenticated,
          );
          expect(supabaseWrapper.getMethodCallsFor('verifyOTP').length, 1);
        },
      );

      test('verifyOtp should handle invalid verification code', () async {
        supabaseWrapper.shouldThrowOnVerifyOtp = true;
        supabaseWrapper.verifyOtpErrorMessage = 'Invalid OTP';
        supabaseWrapper.authErrorCode =
            SupabaseAuthErrorCode.invalidCredentials;

        final result = await authManager.verifyOtp(
          testEmail,
          '123456',
          OtpReceiver.email,
        );

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.invalidCredentials);
      });

      test('verifyOtp should fail when user verification fails', () async {
        supabaseWrapper.shouldReturnNullUser = true;

        final result = await authManager.verifyOtp(
          testEmail,
          '123456',
          OtpReceiver.email,
        );

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.invalidCredentials);
      });

      test(
        'resetPassword should successfully initiate password reset',
        () async {
          final result = await authManager.resetPassword(testEmail);

          expect(result.isSuccess, true);
          expect(
            supabaseWrapper.getMethodCallsFor('resetPasswordForEmail').length,
            1,
          );
        },
      );

      test('resetPassword should handle reset failure', () async {
        supabaseWrapper.shouldThrowOnResetPassword = true;
        supabaseWrapper.resetPasswordErrorMessage = 'Reset failed';
        supabaseWrapper.authErrorCode =
            SupabaseAuthErrorCode.invalidCredentials;

        final result = await authManager.resetPassword(testEmail);

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.invalidCredentials);
      });

      test('logout should clear auth state on success', () async {
        final logoutEvent = expectLater(
          authNotifier.onAuthStateChanged,
          emitsInOrder([
            predicate<AuthState>(
              (state) => state.status == AuthStatus.authenticated,
            ),
            predicate<AuthState>(
              (state) => state.status == AuthStatus.unauthenticated,
            ),
          ]),
        );
        await authManager.loginWithEmail(testEmail, testPassword);

        final result = await authManager.logout();

        expect(result.isSuccess, true);
        await logoutEvent;
        expect(authNotifier.stateChangedEvents.length, 3);
        expect(
          authNotifier.stateChangedEvents[0].status,
          AuthStatus.unauthenticated,
        );
        expect(
          authNotifier.stateChangedEvents[1].status,
          AuthStatus.authenticated,
        );
        expect(
          authNotifier.stateChangedEvents[2].status,
          AuthStatus.unauthenticated,
        );
        expect(authManager.isAuthenticated(), false);
        expect(supabaseWrapper.getMethodCallsFor('signOut').length, 1);
      });

      test('logout should handle logout failure', () async {
        supabaseWrapper.shouldThrowOnSignOut = true;
        supabaseWrapper.signOutErrorMessage = 'Logout failed';

        final result = await authManager.logout();

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.serverError);
      });

      test(
        'isEmailRegistered should invoke check_email_exists with the correct parameters and return true for an existing email',
        () async {
          supabaseWrapper.setRpcResponse('check_email_exists', true);
          final result = await authManager.isEmailRegistered(testEmail);

          expect(result.isSuccess, true);
          expect(result.data, true);
          expect(supabaseWrapper.getMethodCallsFor('rpc').length, 1);
          final rpcCall = supabaseWrapper.getMethodCallsFor('rpc').first;
          expect(rpcCall['functionName'], 'check_email_exists');
          expect(rpcCall['params'], {'email_input': testEmail});
        },
      );

      test(
        'isEmailRegistered should return false for non-existing email',
        () async {
          supabaseWrapper.setRpcResponse('check_email_exists', false);
          final result = await authManager.isEmailRegistered(testEmail);

          expect(result.isSuccess, true);
          expect(result.data, false);
          expect(supabaseWrapper.getMethodCallsFor('rpc').length, 1);
          final rpcCall = supabaseWrapper.getMethodCallsFor('rpc').first;
          expect(rpcCall['functionName'], 'check_email_exists');
          expect(rpcCall['params'], {'email_input': testEmail});
        },
      );

      test('isEmailRegistered should handle RPC errors', () async {
        supabaseWrapper.shouldThrowOnRpc = true;
        supabaseWrapper.rpcErrorMessage = 'RPC call failed';
        supabaseWrapper.rpcExceptionType = SupabaseExceptionType.postgrest;
        supabaseWrapper.postgrestErrorCode = PostgresErrorCode.unknownError;

        final result = await authManager.isEmailRegistered(testEmail);

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.unknownError);
      });
    });

    group('Input Validation', () {
      test('loginWithEmail should reject invalid email format', () async {
        final result = await authManager.loginWithEmail(
          'invalid-email',
          'Password123!',
        );

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.invalidEmail);
      });

      test('loginWithEmail should reject empty email', () async {
        final result = await authManager.loginWithEmail('', 'Password123!');

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.emailRequired);
      });

      test('loginWithEmail should reject weak password', () async {
        final result = await authManager.loginWithEmail(
          'test@example.com',
          'weak',
        );

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.passwordTooShort);
      });

      test('loginWithEmail should reject password without uppercase', () async {
        final result = await authManager.loginWithEmail(
          'test@example.com',
          'password123!',
        );

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.passwordMissingUppercase);
      });

      test('registerWithEmail should reject invalid email format', () async {
        final result = await authManager.registerWithEmail(
          'invalid-email',
          'Password123!',
        );

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.invalidEmail);
      });

      test(
        'registerWithEmail should reject password without special character',
        () async {
          final result = await authManager.registerWithEmail(
            'test@example.com',
            'Password123',
          );

          expect(result.isSuccess, false);
          expect(result.errorType, AuthErrorType.passwordMissingSpecialChar);
        },
      );

      test('sendOtp should reject invalid email for email receiver', () async {
        final result = await authManager.sendOtp(
          'invalid-email',
          OtpReceiver.email,
        );

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.invalidEmail);
      });

      test('sendOtp should reject invalid phone for phone receiver', () async {
        final result = await authManager.sendOtp(
          '123456789',
          OtpReceiver.phone,
        );

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.invalidPhone);
      });

      test('verifyOtp should reject invalid OTP format', () async {
        final result = await authManager.verifyOtp(
          'test@example.com',
          '12345',
          OtpReceiver.email,
        );

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.invalidOtp);
      });

      test('verifyOtp should reject non-numeric OTP', () async {
        final result = await authManager.verifyOtp(
          'test@example.com',
          '12a456',
          OtpReceiver.email,
        );

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.invalidOtp);
      });

      test('resetPassword should reject invalid email format', () async {
        final result = await authManager.resetPassword('invalid-email');

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.invalidEmail);
      });

      test('isEmailRegistered should reject invalid email format', () async {
        final result = await authManager.isEmailRegistered('invalid-email');

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.invalidEmail);
      });

      test('loginWithEmail should accept valid credentials', () async {
        final result = await authManager.loginWithEmail(
          'test@example.com',
          'Password123!',
        );

        expect(result.isSuccess, true);
      });

      test('registerWithEmail should accept valid credentials', () async {
        final result = await authManager.registerWithEmail(
          'test@example.com',
          'Password123!',
        );

        expect(result.isSuccess, true);
      });

      test('sendOtp should accept valid email', () async {
        final result = await authManager.sendOtp(
          'test@example.com',
          OtpReceiver.email,
        );

        expect(result.isSuccess, true);
      });

      test('sendOtp should accept valid phone number', () async {
        final result = await authManager.sendOtp(
          '+1234567890',
          OtpReceiver.phone,
        );

        expect(result.isSuccess, true);
      });

      test('sendOtp to an email sends the email and no phone', () async {
        await authManager.sendOtp(testEmail, OtpReceiver.email);

        final call = supabaseWrapper.getMethodCallsFor('signInWithOtp').single;
        expect(call['email'], testEmail);
        expect(call['phone'], isNull);
      });

      test('sendOtp to a phone sends the phone and no email', () async {
        await authManager.sendOtp('+1234567890', OtpReceiver.phone);

        final call = supabaseWrapper.getMethodCallsFor('signInWithOtp').single;
        expect(call['phone'], '+1234567890');
        expect(call['email'], isNull);
      });

      test(
        'verifyOtp for an email verifies the email as an email OTP',
        () async {
          await authManager.verifyOtp(testEmail, '123456', OtpReceiver.email);

          final call = supabaseWrapper.getMethodCallsFor('verifyOTP').single;
          expect(call['email'], testEmail);
          expect(call['phone'], isNull);
          expect(call['type'], supabase.OtpType.email);
        },
      );

      test('verifyOtp for a phone verifies the phone as an sms OTP', () async {
        await authManager.verifyOtp('+1234567890', '123456', OtpReceiver.phone);

        final call = supabaseWrapper.getMethodCallsFor('verifyOTP').single;
        expect(call['phone'], '+1234567890');
        expect(call['email'], isNull);
        expect(call['type'], supabase.OtpType.sms);
      });

      test('a signup the server refuses is logged as a warning, not sent to '
          'Sentry as an error', () async {
        AppLogger.setSentryWrapper(sentryWrapper);
        supabaseWrapper.shouldThrowOnOtp = true;
        supabaseWrapper.authErrorCode =
            SupabaseAuthErrorCode.registrationFailure;

        final result = await authManager.sendOtp(testEmail, OtpReceiver.email);

        expect(result.errorType, AuthErrorType.registrationFailure);
        expect(sentryWrapper.exceptions, isEmpty);
      });

      test('a timeout is sent to Sentry as an error', () async {
        AppLogger.setSentryWrapper(sentryWrapper);
        supabaseWrapper.shouldThrowOnOtp = true;
        supabaseWrapper.authErrorCode = SupabaseAuthErrorCode.timeout;

        final result = await authManager.sendOtp(testEmail, OtpReceiver.email);

        expect(result.errorType, AuthErrorType.timeout);
        expect(sentryWrapper.exceptions, hasLength(1));
      });

      test('verifyOtp should accept valid OTP format', () async {
        final result = await authManager.verifyOtp(
          'test@example.com',
          '123456',
          OtpReceiver.email,
        );

        expect(result.isSuccess, true);
      });
    });

    group('User Profile Management', () {
      group('updateUserEmail', () {
        test('should update email and password successfully', () async {
          final credential = UserCredential(
            id: 'test-id',
            email: 'old@example.com',
            metadata: {},
            createdAt: clock.now(),
          );
          authRepository.setCurrentCredentials(credential);
          authRepository.setAuthResponse(succeed: true);

          final result = await authManager.updateUserEmail('new@example.com');

          expect(result.isSuccess, true);
          expect(result.data!.email, 'new@example.com');
          expect(authRepository.createProfileCalls.length, 0);
          expect(authRepository.updateProfileCalls.length, 0);
        });

        test('should update only email when password is null', () async {
          final credential = UserCredential(
            id: 'test-id',
            email: 'old@example.com',
            metadata: {},
            createdAt: clock.now(),
          );
          authRepository.setCurrentCredentials(credential);
          authRepository.setAuthResponse(succeed: true);

          final result = await authManager.updateUserPassword('newpass123');

          expect(result.isSuccess, true);
          expect(authRepository.createProfileCalls.length, 0);
          expect(authRepository.updateProfileCalls.length, 0);
        });

        test('should update only password when email is null', () async {
          final credential = UserCredential(
            id: 'test-id',
            email: 'old@example.com',
            metadata: {},
            createdAt: clock.now(),
          );
          authRepository.setCurrentCredentials(credential);
          authRepository.setAuthResponse(succeed: true);

          final result = await authManager.updateUserPassword('newpass123');

          expect(result.isSuccess, true);
          expect(result.data!.metadata['password'], 'newpass123');
          expect(authRepository.createProfileCalls.length, 0);
          expect(authRepository.updateProfileCalls.length, 0);
        });

        test('should handle update failure', () async {
          authRepository.setAuthResponse(succeed: false);
          authRepository.exceptionMessage = 'Update failed';

          final result = await authManager.updateUserEmail('new@example.com');

          expect(result.isSuccess, false);
          expect(result.errorType, AuthErrorType.serverError);
        });

        test('should handle errors when credentials does not exist', () async {
          authRepository.setAuthResponse(succeed: false);
          final result = await authManager.updateUserPassword(
            'new@example.com',
          );

          expect(result.isSuccess, false);
          expect(result.errorType, AuthErrorType.serverError);
        });

        test('should emit auth state change on success', () async {
          final credential = UserCredential(
            id: 'test-id',
            email: 'old@example.com',
            metadata: {},
            createdAt: clock.now(),
          );
          authRepository.setCurrentCredentials(credential);
          authRepository.setAuthResponse(succeed: true);

          final stateChangeEvent = expectLater(
            authNotifier.onAuthStateChanged,
            emits(
              predicate<AuthState>(
                (state) =>
                    state.status == AuthStatus.authenticated &&
                    state.user!.email == 'new@example.com',
              ),
            ),
          );

          final result = await authManager.updateUserEmail('new@example.com');

          expect(result.isSuccess, true);
          await stateChangeEvent;
          expect(authNotifier.stateChangedEvents.length, 2);
          expect(
            authNotifier.stateChangedEvents[1].user!.email,
            'new@example.com',
          );
        });
      });
      test('createUserProfile should create and notify on success', () async {
        final createUserProfileEvent = expectLater(
          authNotifier.onUserProfileChanged,
          emits(predicate<User?>((user) => user!.email == testEmail)),
        );
        final testUser = createTestUser();
        authRepository.setAuthResponse(succeed: true);
        authRepository.setCurrentCredentials(
          UserCredential(
            id: 'test-id',
            email: testEmail,
            metadata: {},
            createdAt: clock.now(),
          ),
        );

        final result = await authManager.createUserProfile(testUser);

        expect(result.isSuccess, true);
        expect(result.data!.email, testEmail);
        expect(authRepository.createProfileCalls.length, 1);
        await createUserProfileEvent;
        expect(authNotifier.userProfileChangedEvents.length, 1);
        expect(authNotifier.userProfileChangedEvents[0]!.email, testEmail);
      });

      test('createUserProfile should handle creation failure', () async {
        authRepository.setAuthResponse(
          succeed: false,
          errorMessage: 'Failed to create profile',
        );
        final testUser = createTestUser();
        final result = await authManager.createUserProfile(testUser);

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.serverError);
      });
      test(
        'createUserProfile should fail if current user is not found',
        () async {
          supabaseWrapper.setCurrentUser(null);
          final testUser = createTestUser();
          final result = await authManager.createUserProfile(testUser);

          expect(result.isSuccess, false);
          expect(result.errorType, AuthErrorType.invalidCredentials);
        },
      );
      test('getUserProfile should fetch and notify on success', () async {
        final getUserProfileEvent = expectLater(
          authNotifier.onUserProfileChanged,
          emits(predicate<User?>((user) => user!.email == testEmail)),
        );
        final testUser = createTestUser();
        authRepository.setUserProfile(testUser);

        final result = await authManager.getUserProfile(testUser.credentialId!);

        expect(result.isSuccess, true);
        expect(result.data!.email, testEmail);
        expect(authRepository.getUserProfileCalls.length, 1);
        await getUserProfileEvent;
        expect(authNotifier.userProfileChangedEvents.length, 1);
        expect(authNotifier.userProfileChangedEvents[0]!.email, testEmail);
      });

      test('getUserProfile should handle fetch failure', () async {
        authRepository.shouldThrowOnGetUserProfile = true;
        final testUser = createTestUser();
        final result = await authManager.getUserProfile(testUser.credentialId!);

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.serverError);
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

      test('updateUserProfile should update and notify on success', () async {
        final updateUserProfileEvent = expectLater(
          authNotifier.onUserProfileChanged,
          emits(predicate<User?>((user) => user!.email == testEmail)),
        );
        final testUser = createTestUser();
        authRepository.setUserProfile(testUser);

        final result = await authManager.updateUserProfile(testUser);

        expect(result.isSuccess, true);
        expect(result.data!.email, testEmail);
        expect(authRepository.updateProfileCalls.length, 1);
        await updateUserProfileEvent;
        expect(authNotifier.userProfileChangedEvents.length, 1);
        expect(authNotifier.userProfileChangedEvents[0]!.email, testEmail);
      });

      test('mergeUserPreference should merge and notify on success', () async {
        final testUser = createTestUser();
        authRepository.setCurrentCredentials(
          UserCredential(
            id: testUser.credentialId!,
            email: testEmail,
            metadata: {},
            createdAt: clock.now(),
          ),
        );
        authRepository.setUserProfile(
          testUser.copyWith(userPreferences: {'theme': 'dark'}),
        );
        final announced = expectLater(
          authNotifier.onUserProfileChanged,
          emits(
            predicate<User?>(
              (user) =>
                  user!.userPreferences['theme'] == 'dark' &&
                  user.userPreferences['calculator'] != null,
            ),
          ),
        );

        final result = await authManager.mergeUserPreference('calculator', {
          'system': 'metric',
        });

        expect(result.isSuccess, true);
        expect(result.data!.userPreferences, {
          'theme': 'dark',
          'calculator': {'system': 'metric'},
        });
        await announced;
        expect(authRepository.updateProfileCalls, isEmpty);
      });

      test('mergeUserPreference announces nothing when the user has no '
          'profile, because a null profile reads as no account', () async {
        authRepository.setCurrentCredentials(
          UserCredential(
            id: 'test-cred-id',
            email: testEmail,
            metadata: {},
            createdAt: clock.now(),
          ),
        );

        final result = await authManager.mergeUserPreference('calculator', {
          'system': 'metric',
        });

        expect(result.isSuccess, true);
        expect(result.data, isNull);
        expect(authNotifier.userProfileChangedEvents, isEmpty);
      });

      test('mergeUserPreference should handle merge failure', () async {
        authRepository.setAuthResponse(
          succeed: false,
          errorMessage: 'Failed to merge',
        );

        final result = await authManager.mergeUserPreference('calculator', {});

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.serverError);
        expect(authNotifier.userProfileChangedEvents, isEmpty);
      });

      test('updateUserProfile should handle update failure', () async {
        authRepository.setAuthResponse(
          succeed: false,
          errorMessage: 'Failed to update profile',
        );
        final testUser = createTestUser();
        final result = await authManager.updateUserProfile(testUser);

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.serverError);
      });

      test(
        'getCurrentCredentials should return current user credentials',
        () async {
          final credential = UserCredential(
            id: 'test-id',
            email: testEmail,
            metadata: {},
            createdAt: clock.now(),
          );
          authRepository.setCurrentCredentials(credential);

          final result = authManager.getCurrentCredentials();

          expect(result.isSuccess, true);
          expect(result.data!.email, testEmail);
          expect(authRepository.getCurrentUserCallCount, 1);
        },
      );

      test('getCurrentCredentials should handle retrieval failure', () async {
        authRepository.setAuthResponse(
          succeed: false,
          errorMessage: 'Failed to get credentials',
        );

        final result = authManager.getCurrentCredentials();

        expect(result.isSuccess, false);
        expect(result.errorType, AuthErrorType.serverError);
      });
    });

    group('Sentry Integration', () {
      test(
        'loginWithEmail should call setUser with user ID on success',
        () async {
          final result = await authManager.loginWithEmail(
            testEmail,
            testPassword,
          );

          expect(result.isSuccess, true);
          expect(sentryWrapper.userId, result.data!.id);
        },
      );

      test('loginWithEmail should not call setUser on failure', () async {
        supabaseWrapper.shouldThrowOnSignIn = true;
        supabaseWrapper.signInErrorMessage = 'Invalid credentials';
        supabaseWrapper.authErrorCode =
            SupabaseAuthErrorCode.invalidCredentials;

        final result = await authManager.loginWithEmail(
          testEmail,
          testPassword,
        );

        expect(result.isSuccess, false);
        expect(sentryWrapper.userId, isNull);
      });

      test(
        'registerWithEmail should call setUser with user ID on success',
        () async {
          final result = await authManager.registerWithEmail(
            testEmail,
            testPassword,
          );

          expect(result.isSuccess, true);
          expect(sentryWrapper.userId, isNotNull);
          expect(sentryWrapper.userId, result.data!.id);
        },
      );

      test('registerWithEmail should not call setUser on failure', () async {
        supabaseWrapper.shouldThrowOnSignUp = true;
        supabaseWrapper.signUpErrorMessage = 'Registration failed';
        supabaseWrapper.authErrorCode =
            SupabaseAuthErrorCode.registrationFailure;

        final result = await authManager.registerWithEmail(
          testEmail,
          testPassword,
        );

        expect(result.isSuccess, false);
        expect(sentryWrapper.userId, isNull);
      });

      test('verifyOtp should call setUser with user ID on success', () async {
        final result = await authManager.verifyOtp(
          testEmail,
          '123456',
          OtpReceiver.email,
        );

        expect(result.isSuccess, true);
        expect(sentryWrapper.userId, isNotNull);
        expect(sentryWrapper.userId, result.data!.id);
      });

      test('verifyOtp should not call setUser on failure', () async {
        supabaseWrapper.shouldThrowOnVerifyOtp = true;
        supabaseWrapper.verifyOtpErrorMessage = 'Invalid OTP';
        supabaseWrapper.authErrorCode =
            SupabaseAuthErrorCode.invalidCredentials;

        final result = await authManager.verifyOtp(
          testEmail,
          '123456',
          OtpReceiver.email,
        );

        expect(result.isSuccess, false);
        expect(sentryWrapper.userId, isNull);
      });

      test(
        'logout leaves the Sentry identity to the sign-out handler',
        () async {
          await authManager.loginWithEmail(testEmail, testPassword);
          final userId = sentryWrapper.userId;
          expect(userId, isNotNull);

          final result = await authManager.logout();

          expect(result.isSuccess, true);
          expect(sentryWrapper.userId, userId);
        },
      );
    });

    group('Sentry breadcrumbs', () {
      const testPhone = '+1234567890';
      const testOtp = '123456';
      const logTag = '[AuthManagerImpl]';

      setUp(() {
        AppLogger.setSentryWrapper(sentryWrapper);
      });

      tearDown(() {
        AppLogger.setSentryWrapper(null);
      });

      final cases = <_BreadcrumbCase>[
        _breadcrumbCase(
          'loginWithEmail on success',
          (m, _) => m.loginWithEmail(testEmail, testPassword),
          ['Attempting login', 'Login successful'],
        ),
        _breadcrumbCase(
          'loginWithEmail when no user is returned',
          (m, s) {
            s.shouldReturnNullUser = true;
            return m.loginWithEmail(testEmail, testPassword);
          },
          ['Attempting login', 'Login failed, no user returned'],
        ),
        _breadcrumbCase(
          'registerWithEmail on success',
          (m, _) => m.registerWithEmail(testEmail, testPassword),
          ['Attempting registration', 'Registration successful'],
        ),
        _breadcrumbCase(
          'registerWithEmail when no user is returned',
          (m, s) {
            s.shouldReturnNullUser = true;
            return m.registerWithEmail(testEmail, testPassword);
          },
          ['Attempting registration', 'Registration failed, no user returned'],
        ),
        _breadcrumbCase(
          'sendOtp to an email',
          (m, _) => m.sendOtp(testEmail, OtpReceiver.email),
          ['Sending OTP', 'OTP sent successfully'],
        ),
        _breadcrumbCase(
          'sendOtp to a phone number',
          (m, _) => m.sendOtp(testPhone, OtpReceiver.phone),
          ['Sending OTP', 'OTP sent successfully'],
        ),
        _breadcrumbCase(
          'verifyOtp for an email',
          (m, _) => m.verifyOtp(testEmail, testOtp, OtpReceiver.email),
          ['Verifying OTP', 'OTP verification successful'],
        ),
        _breadcrumbCase(
          'verifyOtp for a phone number',
          (m, _) => m.verifyOtp(testPhone, testOtp, OtpReceiver.phone),
          ['Verifying OTP', 'OTP verification successful'],
        ),
        _breadcrumbCase(
          'verifyOtp when no user is returned',
          (m, s) {
            s.shouldReturnNullUser = true;
            return m.verifyOtp(testEmail, testOtp, OtpReceiver.email);
          },
          ['Verifying OTP', 'OTP verification failed, no user returned'],
        ),
        _breadcrumbCase('resetPassword', (m, _) => m.resetPassword(testEmail), [
          'Initiating password reset',
          'Password reset email sent successfully',
        ]),
        _breadcrumbCase('logout', (m, _) => m.logout(), [
          'Logging out user',
          'Logout successful',
        ]),
        _breadcrumbCase(
          'isEmailRegistered',
          (m, s) {
            s.setRpcResponse('check_email_exists', true);
            return m.isEmailRegistered(testEmail);
          },
          [
            'Checking if email is registered',
            'Email check complete, registered: true',
          ],
        ),
      ];

      for (final breadcrumbCase in cases) {
        test(
          '${breadcrumbCase.operation} names the operation and outcome without the email or phone number',
          () async {
            await breadcrumbCase.run(authManager, supabaseWrapper);

            final messages = sentryWrapper.breadcrumbs
                .map((breadcrumb) => breadcrumb.message)
                .toList();
            expect(messages, [
              for (final message in breadcrumbCase.expectedMessages)
                '$logTag $message',
            ]);
            for (final message in messages) {
              expect(message, isNot(contains(testEmail)));
              expect(message, isNot(contains(testPhone)));
            }
          },
        );
      }

      test(
        'an expected auth error adds the error name to the breadcrumb, not the error text',
        () async {
          supabaseWrapper.shouldThrowOnSignIn = true;
          supabaseWrapper.signInErrorMessage = 'Invalid login for $testEmail';
          supabaseWrapper.authErrorCode =
              SupabaseAuthErrorCode.invalidCredentials;

          await authManager.loginWithEmail(testEmail, testPassword);

          final failure = sentryWrapper.breadcrumbs.singleWhere(
            (breadcrumb) =>
                breadcrumb.message ==
                '$logTag Login failed with expected error',
          );
          expect(failure.data, {'error': 'invalidCredentials'});
        },
      );

      test(
        'an expected database error adds the error name to the breadcrumb, not the error text',
        () async {
          supabaseWrapper.shouldThrowOnRpc = true;
          supabaseWrapper.rpcExceptionType = SupabaseExceptionType.postgrest;
          supabaseWrapper.postgrestErrorCode =
              PostgresErrorCode.uniqueViolation;
          supabaseWrapper.rpcErrorMessage = 'Key (email)=($testEmail) exists';

          await authManager.isEmailRegistered(testEmail);

          final failure = sentryWrapper.breadcrumbs.singleWhere(
            (breadcrumb) =>
                breadcrumb.message ==
                '$logTag Email registration check failed with expected error',
          );
          expect(failure.data, {'error': 'uniqueViolation'});
        },
      );

      test(
        'an unexpected auth error that quotes the email reaches Sentry as its type only',
        () async {
          supabaseWrapper.shouldThrowOnSignIn = true;
          supabaseWrapper.signInErrorMessage = 'Invalid login for $testEmail';
          supabaseWrapper.authErrorCode = SupabaseAuthErrorCode.unknown;

          await authManager.loginWithEmail(testEmail, testPassword);

          expect(
            sentryWrapper.exceptions.map((call) => call.exception.toString()),
            ['AuthException'],
          );
          expectNoTextReachedSentry(sentryWrapper, testEmail);
        },
      );

      test(
        'an unexpected database error that quotes the email reaches Sentry as its type only',
        () async {
          supabaseWrapper.shouldThrowOnRpc = true;
          supabaseWrapper.rpcExceptionType = SupabaseExceptionType.postgrest;
          supabaseWrapper.postgrestErrorCode = PostgresErrorCode.checkViolation;
          supabaseWrapper.rpcErrorMessage = 'Key (email)=($testEmail) is bad';

          await authManager.isEmailRegistered(testEmail);

          expect(
            sentryWrapper.exceptions.map((call) => call.exception.toString()),
            ['PostgrestException'],
          );
          expectNoTextReachedSentry(sentryWrapper, testEmail);
        },
      );

      test(
        'an error of no known kind that quotes the email reaches Sentry as its type only',
        () async {
          supabaseWrapper.shouldThrowOnRpc = true;
          supabaseWrapper.rpcExceptionType = SupabaseExceptionType.unknown;
          supabaseWrapper.rpcErrorMessage = 'Lookup failed for $testEmail';

          await authManager.isEmailRegistered(testEmail);

          expect(
            sentryWrapper.exceptions.map((call) => call.exception.toString()),
            ['ServerException'],
          );
          expectNoTextReachedSentry(sentryWrapper, testEmail);
        },
      );
    });

    group('Analytics Integration', () {
      test(
        'loginWithEmail should call identify with user ID on success',
        () async {
          final result = await authManager.loginWithEmail(
            testEmail,
            testPassword,
          );

          expect(result.isSuccess, true);
          expect(analyticsRepository.identifyCalls, hasLength(1));
          expect(
            analyticsRepository.identifyCalls.single.userId,
            result.data!.id,
          );
          expect(
            analyticsRepository.identifyCalls.single.properties,
            const AnalyticsUserProperties(),
          );
        },
      );

      test('loginWithEmail should not call identify on failure', () async {
        supabaseWrapper.shouldThrowOnSignIn = true;
        supabaseWrapper.signInErrorMessage = 'Invalid credentials';
        supabaseWrapper.authErrorCode =
            SupabaseAuthErrorCode.invalidCredentials;

        final result = await authManager.loginWithEmail(
          testEmail,
          testPassword,
        );

        expect(result.isSuccess, false);
        expect(analyticsRepository.identifyCalls, isEmpty);
      });

      test(
        'registerWithEmail should call identify with user ID on success',
        () async {
          final result = await authManager.registerWithEmail(
            testEmail,
            testPassword,
          );

          expect(result.isSuccess, true);
          expect(analyticsRepository.identifyCalls, hasLength(1));
          expect(
            analyticsRepository.identifyCalls.single.userId,
            result.data!.id,
          );
        },
      );

      test('registerWithEmail should not call identify on failure', () async {
        supabaseWrapper.shouldThrowOnSignUp = true;
        supabaseWrapper.signUpErrorMessage = 'Registration failed';
        supabaseWrapper.authErrorCode =
            SupabaseAuthErrorCode.registrationFailure;

        final result = await authManager.registerWithEmail(
          testEmail,
          testPassword,
        );

        expect(result.isSuccess, false);
        expect(analyticsRepository.identifyCalls, isEmpty);
      });

      test('verifyOtp should call identify with user ID on success', () async {
        final result = await authManager.verifyOtp(
          testEmail,
          '123456',
          OtpReceiver.email,
        );

        expect(result.isSuccess, true);
        expect(analyticsRepository.identifyCalls, hasLength(1));
        expect(
          analyticsRepository.identifyCalls.single.userId,
          result.data!.id,
        );
      });

      test('verifyOtp should not call identify on failure', () async {
        supabaseWrapper.shouldThrowOnVerifyOtp = true;
        supabaseWrapper.verifyOtpErrorMessage = 'Invalid OTP';
        supabaseWrapper.authErrorCode =
            SupabaseAuthErrorCode.invalidCredentials;

        final result = await authManager.verifyOtp(
          testEmail,
          '123456',
          OtpReceiver.email,
        );

        expect(result.isSuccess, false);
        expect(analyticsRepository.identifyCalls, isEmpty);
      });

      test('logout tracks the logout event and leaves the reset to the '
          'sign-out handler', () async {
        await authManager.loginWithEmail(testEmail, testPassword);
        analyticsRepository.callSequence.clear();

        final result = await authManager.logout();

        expect(result.isSuccess, true);
        expect(
          analyticsRepository.trackedEvents,
          contains(const AnalyticsEvent(name: 'user_logged_out')),
        );
        expect(analyticsRepository.resetCallCount, 0);
      });

      test('logout signs out only after the logout event is tracked', () async {
        await authManager.loginWithEmail(testEmail, testPassword);
        final trackGate = Completer<void>();
        final trackStarted = Completer<void>();
        analyticsRepository.trackGate = trackGate;
        analyticsRepository.trackStarted = trackStarted;

        final logout = authManager.logout();
        await trackStarted.future;

        expect(supabaseWrapper.isAuthenticated, true);

        trackGate.complete();
        await logout;

        expect(supabaseWrapper.isAuthenticated, false);
      });

      test('logout clears the current-company cache so the next user is '
          'resolved fresh', () async {
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.getMyCompanyIdRpcFunction,
          'company-a',
        );
        await authManager.loginWithEmail(testEmail, testPassword);
        expect(
          (await currentCompanyResolver.resolve()).getRightOrNull(),
          'company-a',
        );

        await authManager.logout();

        supabaseWrapper.setRpcResponse(
          DatabaseConstants.getMyCompanyIdRpcFunction,
          'company-b',
        );
        expect(
          (await currentCompanyResolver.resolve()).getRightOrNull(),
          'company-b',
        );
        expect(
          supabaseWrapper
              .getMethodCallsFor('rpc')
              .where(
                (call) =>
                    call['functionName'] ==
                    DatabaseConstants.getMyCompanyIdRpcFunction,
              ),
          hasLength(2),
        );
      });

      Future<void> signInAndAwaitAuthenticated() async {
        final authenticated = authNotifier.onAuthStateChanged.firstWhere(
          (state) => state.status == AuthStatus.authenticated,
        );
        await authManager.loginWithEmail(testEmail, testPassword);
        await authenticated;
      }

      test('signing in asks the server to ensure the user has a company, and '
          'keeps the id it returns', () async {
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.ensureMyCompanyRpcFunction,
          'new-company',
        );

        await signInAndAwaitAuthenticated();

        expect(
          (await currentCompanyResolver.resolve()).getRightOrNull(),
          'new-company',
        );
        expect(
          supabaseWrapper
              .getMethodCallsFor('rpc')
              .map((call) => call['functionName']),
          [DatabaseConstants.ensureMyCompanyRpcFunction],
        );
      });

      test('signing in again in the same session does not ask the server to '
          'ensure the company a second time', () async {
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.ensureMyCompanyRpcFunction,
          'new-company',
        );

        await signInAndAwaitAuthenticated();
        await signInAndAwaitAuthenticated();
        await currentCompanyResolver.resolve();

        expect(
          supabaseWrapper
              .getMethodCallsFor('rpc')
              .where(
                (call) =>
                    call['functionName'] ==
                    DatabaseConstants.ensureMyCompanyRpcFunction,
              ),
          hasLength(1),
        );
      });

      test('signing in still succeeds and the user still resolves their '
          'company when the ensure step fails', () async {
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.getMyCompanyIdRpcFunction,
          'existing-company',
        );

        final authenticated = authNotifier.onAuthStateChanged.firstWhere(
          (state) => state.status == AuthStatus.authenticated,
        );
        final result = await authManager.loginWithEmail(
          testEmail,
          testPassword,
        );
        await authenticated;

        expect(result.isSuccess, isTrue);
        expect(
          (await currentCompanyResolver.resolve()).getRightOrNull(),
          'existing-company',
        );
      });

      test('signing in keeps the company id on the device without anything '
          'else asking for it', () async {
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.getMyCompanyIdRpcFunction,
          'company-a',
        );

        final saved =
            Modular.get<FakeCurrentCompanyDatabase>().nextInsertApplied;

        await authManager.loginWithEmail(testEmail, testPassword);
        await saved;

        final deviceStore = Modular.get<LocalCurrentCompanyDataSource>();
        expect(
          await deviceStore.loadCompanyId(supabaseWrapper.currentUser!.id),
          'company-a',
        );
      });

      test('logout clears the company id kept on the device', () async {
        final authenticated = expectLater(
          authNotifier.onAuthStateChanged,
          emits(
            predicate<AuthState>((s) => s.status == AuthStatus.authenticated),
          ),
        );
        await authManager.loginWithEmail(testEmail, testPassword);
        await authenticated;
        final userId = supabaseWrapper.currentUser!.id;
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.getMyCompanyIdRpcFunction,
          'company-a',
        );
        await currentCompanyResolver.resolve();
        final deviceStore = Modular.get<LocalCurrentCompanyDataSource>();
        expect(await deviceStore.loadCompanyId(userId), 'company-a');

        await authManager.logout();

        expect(await deviceStore.loadCompanyId(userId), isNull);
      });

      test('a signed-out event that does not come from logout() clears the '
          'company id kept on the device', () async {
        final authenticated = expectLater(
          authNotifier.onAuthStateChanged,
          emits(
            predicate<AuthState>((s) => s.status == AuthStatus.authenticated),
          ),
        );
        await authManager.loginWithEmail(testEmail, testPassword);
        await authenticated;
        final userId = supabaseWrapper.currentUser!.id;
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.getMyCompanyIdRpcFunction,
          'company-a',
        );
        await currentCompanyResolver.resolve();
        final deviceStore = Modular.get<LocalCurrentCompanyDataSource>();

        final cleared =
            Modular.get<FakeCurrentCompanyDatabase>().nextDeleteApplied;

        await supabaseWrapper.signOut();
        await cleared;

        expect(await deviceStore.loadCompanyId(userId), isNull);
      });

      test('a signed-out event that does not come from logout() clears the '
          'current-company cache too', () async {
        final authenticated = expectLater(
          authNotifier.onAuthStateChanged,
          emits(
            predicate<AuthState>((s) => s.status == AuthStatus.authenticated),
          ),
        );
        await authManager.loginWithEmail(testEmail, testPassword);
        await authenticated;
        supabaseWrapper.setRpcResponse(
          DatabaseConstants.getMyCompanyIdRpcFunction,
          'company-a',
        );
        expect(
          (await currentCompanyResolver.resolve()).getRightOrNull(),
          'company-a',
        );

        await supabaseWrapper.signOut();

        supabaseWrapper.setRpcResponse(
          DatabaseConstants.getMyCompanyIdRpcFunction,
          'company-b',
        );
        expect(
          (await currentCompanyResolver.resolve()).getRightOrNull(),
          'company-b',
        );
      });

      test(
        'logout does not clear the current-company cache on failure',
        () async {
          final authenticated = expectLater(
            authNotifier.onAuthStateChanged,
            emits(
              predicate<AuthState>((s) => s.status == AuthStatus.authenticated),
            ),
          );
          await authManager.loginWithEmail(testEmail, testPassword);
          await authenticated;
          supabaseWrapper.setRpcResponse(
            DatabaseConstants.getMyCompanyIdRpcFunction,
            'company-a',
          );
          expect(
            (await currentCompanyResolver.resolve()).getRightOrNull(),
            'company-a',
          );

          supabaseWrapper.shouldThrowOnSignOut = true;
          supabaseWrapper.signOutErrorMessage = 'Logout failed';
          await authManager.logout();

          supabaseWrapper.setRpcResponse(
            DatabaseConstants.getMyCompanyIdRpcFunction,
            'company-b',
          );
          expect(
            (await currentCompanyResolver.resolve()).getRightOrNull(),
            'company-a',
          );
        },
      );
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
    i.addSingleton<SentryWrapper>(() => FakeSentryWrapper());
    i.addSingleton<AnalyticsRepository>(() => FakeAnalyticsRepository());
    i.addSingleton<FakeCurrentCompanyDatabase>(
      () => FakeCurrentCompanyDatabase(),
    );
    i.addSingleton<LocalCurrentCompanyDataSource>(
      () => PowerSyncLocalCurrentCompanyDataSource(
        database: i<FakeCurrentCompanyDatabase>(),
      ),
    );
    i.addSingleton<CurrentCompanyResolver>(
      () => CurrentCompanyResolverImpl(
        supabaseWrapper: i(),
        activeUserProvider: FakeActiveUserProvider(
          userIdOf: () => i<SupabaseWrapper>().currentUser?.id,
        ),
        localDataSource: i(),
      ),
    );
    i.add<AuthManager>(
      () => AuthManagerImpl(
        wrapper: i(),
        authRepository: i(),
        authNotifier: i(),
        sentryWrapper: i<SentryWrapper>(),
        analyticsRepository: i<AnalyticsRepository>(),
        currentCompanyResolver: () => i<CurrentCompanyResolver>(),
        clearKeptCompanyId: () async {},
        activeUserProvider: i<ActiveUserProvider>(),
      ),
    );
    i.addSingleton<ActiveUserProvider>(
      () => FakeActiveUserProvider(
        userIdOf: () => i<SupabaseWrapper>().currentUser?.id,
      ),
    );
    i.addSingleton<SessionService>(() => FakeSessionService());
  }
}

typedef _BreadcrumbCase = ({
  String operation,
  Future<void> Function(AuthManager, FakeSupabaseWrapper) run,
  List<String> expectedMessages,
});

_BreadcrumbCase _breadcrumbCase(
  String operation,
  Future<void> Function(AuthManager, FakeSupabaseWrapper) run,
  List<String> expectedMessages,
) => (operation: operation, run: run, expectedMessages: expectedMessages);
