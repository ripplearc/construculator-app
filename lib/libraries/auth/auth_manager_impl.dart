import 'dart:async';
import 'package:construculator/libraries/analytics/domain/entities/analytics_event.dart';
import 'package:construculator/libraries/analytics/domain/entities/analytics_user_properties.dart';
import 'package:construculator/libraries/analytics/domain/repositories/analytics_repository.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/data/models/auth_state.dart';
import 'package:construculator/libraries/auth/data/models/auth_user.dart';
import 'package:construculator/libraries/auth/data/models/professional_role.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/domain/validation/auth_validation.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier_controller.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class AuthManagerImpl implements AuthManager {
  final SupabaseWrapper _wrapper;
  final AuthNotifierController _authNotifier;
  final AuthRepository _authRepository;
  final SentryWrapper _sentryWrapper;
  final AnalyticsRepository _analyticsRepository;
  final CurrentCompanyResolver? Function() _currentCompanyResolver;
  final Future<void> Function() _clearKeptCompanyId;
  final ActiveUserProvider _activeUserProvider;
  final _logger = AppLogger().tag('AuthManagerImpl');
  late final StreamSubscription<supabase.AuthState> _authSubscription;

  bool _isDisposed = false;
  int _authenticationAttempt = 0;

  AuthManagerImpl({
    required this._wrapper,
    required this._authRepository,
    required this._authNotifier,
    required this._sentryWrapper,
    required this._analyticsRepository,
    required this._currentCompanyResolver,
    required this._clearKeptCompanyId,
    required this._activeUserProvider,
  }) {
    _initAuthListener();
  }

  Future<void>? _resolveCompanyAfterSignIn() {
    final resolver = _currentCompanyResolver();
    if (resolver == null) {
      _logger.error('No company resolver in the session at sign-in');
      return null;
    }
    return resolver.resolveAfterSignIn();
  }

  Future<void> _clearCompanyData(CurrentCompanyResolver? resolver) async {
    if (resolver != null) {
      await resolver.clearCache();
      return;
    }
    try {
      await _clearKeptCompanyId();
    } catch (_) {
      // The data source already logged it, and sign-out must still finish.
    }
  }

  void _emitAuthStateChanged(AuthStatus status, UserCredential? user) {
    _authNotifier.emitAuthStateChanged(AuthState(status: status, user: user));
  }

  void _initAuthListener() {
    _authSubscription = _wrapper.onAuthStateChange.listen(
      (state) {
        if (state.event == supabase.AuthChangeEvent.signedIn) {
          final user = state.session?.user;
          if (user != null) {
            unawaited(_emitAuthenticatedOnceChecked(user));
          } else {
            _emitAuthStateChanged(AuthStatus.unauthenticated, null);
          }
        } else if (state.event == supabase.AuthChangeEvent.signedOut) {
          _authenticationAttempt++;
          unawaited(_clearCompanyData(_currentCompanyResolver()));
          _emitAuthStateChanged(AuthStatus.unauthenticated, null);
          // The sign-out handler ends the session after the sign-in screen
          // shows, because open screens still hold its objects until then.
        }
      },
      onError: (error) {
        _logger.warning('Error in auth state stream', error.runtimeType);
        if (error is supabase.AuthSessionMissingException) {
          _logger.warning('Auth-specific error, emitting unauthenticated');
          _authenticationAttempt++;
          _emitAuthStateChanged(AuthStatus.unauthenticated, null);
        } else {
          _logger.warning(
            'Stream error (network/connection issue), emitting connectionError',
          );
          _emitAuthStateChanged(AuthStatus.connectionError, null);
        }
      },
    );
    if (_wrapper.isAuthenticated) {
      final user = _wrapper.currentUser;
      if (user != null) {
        unawaited(_emitAuthenticatedOnceChecked(user, identifiesUser: true));
      } else {
        _emitAuthStateChanged(AuthStatus.unauthenticated, null);
      }
    } else {
      _emitAuthStateChanged(AuthStatus.unauthenticated, null);
    }
  }

  Future<void> _emitAuthenticatedOnceChecked(
    supabase.User user, {
    bool identifiesUser = false,
  }) async {
    final attempt = ++_authenticationAttempt;
    final isChecked = await _activeUserProvider.whenFinishedFor(user.id);
    if (_isDisposed || !isChecked || attempt != _authenticationAttempt) return;
    unawaited(_resolveCompanyAfterSignIn());
    if (identifiesUser) {
      unawaited(_sentryWrapper.setUser(user.id));
      // TODO: [CA-961] Gate identify() on recorded analytics consent once
      // the server-driven consent flow lands; currently relies on the
      // signup terms & privacy acceptance covering analytics consent.
      unawaited(
        _analyticsRepository.identify(
          userId: user.id,
          properties: const AnalyticsUserProperties(),
        ),
      );
    }
    _emitAuthStateChanged(
      AuthStatus.authenticated,
      _mapSupabaseUserToCredential(user),
    );
  }

  UserCredential _mapSupabaseUserToCredential(supabase.User user) {
    return UserCredential(
      id: user.id,
      email: user.email ?? '',
      metadata: {...user.appMetadata, ...user.userMetadata ?? {}},
      createdAt: DateTime.parse(user.createdAt),
    );
  }

  AuthResult<T> _handleException<T>(dynamic error, String operation) {
    if (error is supabase.AuthException) {
      final code = SupabaseAuthErrorCode.fromCode(error.code ?? 'unknown');
      final errorType = code.toAuthErrorType();

      if (_isExpectedAuthError(errorType)) {
        _logger.warning(
          '$operation failed with expected error',
          errorType.name,
        );
      } else {
        _logger.error(
          '$operation failed with error (code: ${error.code})',
          error,
        );
      }

      return AuthResult.failure(errorType);
    }

    if (error is TimeoutException) {
      _logger.error('$operation failed with timeout', error);
      return AuthResult.failure(AuthErrorType.timeout);
    }

    if (error is supabase.PostgrestException) {
      final code = PostgresErrorCode.fromCode(error.code ?? 'unknown');
      final errorType = code.toAuthErrorType();

      if (errorType == AuthErrorType.uniqueViolation) {
        _logger.warning(
          '$operation failed with expected error',
          errorType.name,
        );
      } else {
        _logger.error(
          '$operation failed with error (code: ${error.code})',
          error,
        );
      }

      return AuthResult.failure(errorType);
    }

    _logger.error('$operation failed with error', error);
    return AuthResult.failure(AuthErrorType.serverError);
  }

  bool _isExpectedAuthError(AuthErrorType type) {
    return type == AuthErrorType.invalidCredentials ||
        type == AuthErrorType.registrationFailure ||
        type == AuthErrorType.uniqueViolation ||
        type == AuthErrorType.invalidEmail ||
        type == AuthErrorType.invalidPhone ||
        type == AuthErrorType.invalidOtp;
  }

  @override
  Future<AuthResult<UserCredential>> loginWithEmail(
    String email,
    String password,
  ) async {
    _logger.info('Attempting login');

    final emailError = AuthValidation.validateEmail(email);
    if (emailError != null) {
      return AuthResult.failure(emailError);
    }

    final passwordError = AuthValidation.validatePassword(password);
    if (passwordError != null) {
      return AuthResult.failure(passwordError);
    }

    try {
      final response = await _wrapper.signInWithPassword(
        email: email,
        password: password,
      );
      final user = response.user;
      if (user == null) {
        _logger.warning('Login failed, no user returned');
        return AuthResult.failure(AuthErrorType.invalidCredentials);
      }

      await _sentryWrapper.setUser(user.id);
      // TODO: [CA-961] Gate identify() on recorded analytics consent once
      // the server-driven consent flow lands; currently relies on the
      // signup terms & privacy acceptance covering analytics consent.
      await _analyticsRepository.identify(
        userId: user.id,
        properties: const AnalyticsUserProperties(),
      );

      _logger.info('Login successful');
      return AuthResult.success(_mapSupabaseUserToCredential(user));
    } catch (e) {
      return _handleException(e, 'Login');
    }
  }

  @override
  Future<AuthResult<UserCredential>> registerWithEmail(
    String email,
    String password,
  ) async {
    _logger.info('Attempting registration');

    final emailError = AuthValidation.validateEmail(email);
    if (emailError != null) {
      return AuthResult.failure(emailError);
    }

    final passwordError = AuthValidation.validatePassword(password);
    if (passwordError != null) {
      return AuthResult.failure(passwordError);
    }

    try {
      // TODO: [CA-1592] Send the sign-in callback link as the redirect URL.
      // https://ripplearc.youtrack.cloud/issue/CA-1592
      final response = await _wrapper.signUp(email: email, password: password);
      final user = response.user;
      if (user == null) {
        _logger.warning('Registration failed, no user returned');
        return AuthResult.failure(AuthErrorType.registrationFailure);
      }

      await _sentryWrapper.setUser(user.id);
      // TODO: [CA-961] Gate identify() on recorded analytics consent once
      // the server-driven consent flow lands; currently relies on the
      // signup terms & privacy acceptance covering analytics consent.
      await _analyticsRepository.identify(
        userId: user.id,
        properties: const AnalyticsUserProperties(),
      );

      _logger.info('Registration successful');
      return AuthResult.success(_mapSupabaseUserToCredential(user));
    } catch (e) {
      return _handleException(e, 'Registration');
    }
  }

  @override
  Future<AuthResult> sendOtp(String address, OtpReceiver receiver) async {
    _logger.info('Sending OTP');

    final addressError = receiver == OtpReceiver.email
        ? AuthValidation.validateEmail(address)
        : AuthValidation.validatePhoneNumber(address);
    if (addressError != null) {
      return AuthResult.failure(addressError);
    }

    try {
      // TODO: [CA-1592] Send the sign-in callback link as the redirect URL.
      // https://ripplearc.youtrack.cloud/issue/CA-1592
      await _wrapper.signInWithOtp(
        email: receiver == OtpReceiver.email ? address : null,
        phone: receiver == OtpReceiver.phone ? address : null,
        shouldCreateUser: true,
      );

      _logger.info('OTP sent successfully');
      return AuthResult.success(null);
    } catch (e) {
      return _handleException(e, 'Send OTP');
    }
  }

  @override
  Future<AuthResult<UserCredential>> verifyOtp(
    String address,
    String otp,
    OtpReceiver receiver,
  ) async {
    _logger.info('Verifying OTP');

    final addressError = receiver == OtpReceiver.email
        ? AuthValidation.validateEmail(address)
        : AuthValidation.validatePhoneNumber(address);

    if (addressError != null) {
      return AuthResult.failure(addressError);
    }

    final otpError = AuthValidation.validateOtp(otp);
    if (otpError != null) {
      return AuthResult.failure(otpError);
    }

    try {
      final response = await _wrapper.verifyOTP(
        email: receiver == OtpReceiver.email ? address : null,
        phone: receiver == OtpReceiver.phone ? address : null,
        token: otp,
        type: receiver == OtpReceiver.email
            ? supabase.OtpType.email
            : supabase.OtpType.sms,
      );
      final user = response.user;
      if (user == null) {
        _logger.warning('OTP verification failed, no user returned');
        return AuthResult.failure(AuthErrorType.invalidCredentials);
      }

      await _sentryWrapper.setUser(user.id);
      // TODO: [CA-961] Gate identify() on recorded analytics consent once
      // the server-driven consent flow lands; currently relies on the
      // signup terms & privacy acceptance covering analytics consent.
      await _analyticsRepository.identify(
        userId: user.id,
        properties: const AnalyticsUserProperties(),
      );

      _logger.info('OTP verification successful');
      return AuthResult.success(_mapSupabaseUserToCredential(user));
    } catch (e) {
      return _handleException(e, 'OTP verification');
    }
  }

  @override
  Future<AuthResult<bool>> resetPassword(String email) async {
    _logger.info('Initiating password reset');

    final emailError = AuthValidation.validateEmail(email);
    if (emailError != null) {
      return AuthResult.failure(emailError);
    }

    try {
      // TODO: [CA-1592] Send the sign-in callback link as the redirect URL.
      // https://ripplearc.youtrack.cloud/issue/CA-1592
      await _wrapper.resetPasswordForEmail(email, redirectTo: null);

      _logger.info('Password reset email sent successfully');
      return AuthResult.success(null);
    } catch (e) {
      return _handleException(e, 'Password reset');
    }
  }

  @override
  Future<AuthResult<bool>> isEmailRegistered(String email) async {
    _logger.info('Checking if email is registered');

    final emailError = AuthValidation.validateEmail(email);
    if (emailError != null) {
      return AuthResult.failure(emailError);
    }

    try {
      final response = await _wrapper.rpc<bool>(
        'check_email_exists',
        params: {'email_input': email},
      );

      _logger.info('Email check complete, registered: $response');
      return AuthResult.success(response);
    } catch (e) {
      return _handleException(e, 'Email registration check');
    }
  }

  @override
  Future<AuthResult<void>> logout() async {
    _logger.info('Logging out user');
    try {
      final companyResolver = _currentCompanyResolver();
      await _analyticsRepository.track(
        const AnalyticsEvent(name: 'user_logged_out'),
      );
      await _wrapper.signOut();
      await _clearCompanyData(companyResolver);

      _logger.info('Logout successful');
      return AuthResult.success(null);
    } catch (e) {
      return _handleException(e, 'Logout');
    }
  }

  @override
  Future<void> dispose() {
    _isDisposed = true;
    return _authSubscription.cancel();
  }

  @override
  bool isAuthenticated() {
    return _wrapper.isAuthenticated;
  }

  @override
  Future<bool> isAuthenticatedOnceChecked() async {
    final user = _wrapper.currentUser;
    if (!_wrapper.isAuthenticated || user == null) return false;
    if (_activeUserProvider.activeUserId == user.id) return true;
    final isChecked = await _activeUserProvider.whenNextFinishedFor(user.id);
    return isChecked && _wrapper.currentUser?.id == user.id;
  }

  @override
  Future<AuthResult<User?>> createUserProfile(User user) async {
    try {
      final credentialResult = getCurrentCredentials();
      if (!credentialResult.isSuccess) {
        return AuthResult.failure(AuthErrorType.serverError);
      }
      final credentialId = credentialResult.data?.id;
      if (credentialId == null || credentialId.isEmpty) {
        return AuthResult.failure(AuthErrorType.invalidCredentials);
      }
      user = user.copyWith(credentialId: credentialId);
      final result = await _authRepository.createUserProfile(user);
      _authNotifier.emitUserProfileChanged(result);
      return AuthResult.success(result);
    } catch (e) {
      return _handleException(e, 'Create user profile');
    }
  }

  @override
  AuthResult<UserCredential?> getCurrentCredentials() {
    try {
      final result = _authRepository.getCurrentCredentials();
      return AuthResult.success(result);
    } catch (e) {
      return _handleException(e, 'Get current credentials');
    }
  }

  @override
  Future<AuthResult<User?>> getUserProfile(String credentialId) async {
    try {
      final result = await _authRepository.getUserProfile(credentialId);
      _authNotifier.emitUserProfileChanged(result);
      return AuthResult.success(result);
    } catch (e) {
      return _handleException(e, 'Get user profile');
    }
  }

  @override
  Future<AuthResult<String?>> getCurrentProfileId() async {
    final credentials = getCurrentCredentials();
    if (!credentials.isSuccess) {
      return AuthResult.failure(
        credentials.errorType ?? AuthErrorType.serverError,
      );
    }
    try {
      final credentialId = credentials.data?.id;
      if (credentialId == null) return AuthResult.success(null);
      final tokenProfileId = _wrapper.getInternalUserId();
      if (tokenProfileId != null) return AuthResult.success(tokenProfileId);
      // Right after sign-up the token has no profile id yet.
      final profile = await _authRepository.getUserProfile(credentialId);
      return AuthResult.success(profile?.id);
    } on TimeoutException {
      return AuthResult.failure(AuthErrorType.timeout);
    } on supabase.PostgrestException catch (e) {
      final code = PostgresErrorCode.fromCode(e.code ?? 'unknown');
      return AuthResult.failure(code.toAuthErrorType());
    } catch (_) {
      // The repository already reported it; logging again would send it twice.
      return AuthResult.failure(AuthErrorType.serverError);
    }
  }

  @override
  Future<AuthResult<User?>> updateUserProfile(User user) async {
    try {
      final result = await _authRepository.updateUserProfile(user);
      _authNotifier.emitUserProfileChanged(result);
      return AuthResult.success(result);
    } catch (e) {
      return _handleException(e, 'Update user profile');
    }
  }

  @override
  Future<AuthResult<User?>> mergeUserPreference(
    String key,
    Map<String, dynamic> value,
  ) async {
    try {
      final result = await _authRepository.mergeUserPreference(key, value);
      if (result != null) _authNotifier.emitUserProfileChanged(result);
      return AuthResult.success(result);
    } catch (e) {
      return _handleException(e, 'Merge user preference');
    }
  }

  @override
  Future<AuthResult<UserCredential?>> updateUserPassword(
    String password,
  ) async {
    try {
      final result = await _authRepository.updateUserPassword(password);
      if (result == null) {
        return AuthResult.failure(AuthErrorType.invalidCredentials);
      }
      _authNotifier.emitAuthStateChanged(
        AuthState(status: AuthStatus.authenticated, user: result),
      );
      return AuthResult.success(result);
    } catch (e) {
      return _handleException(e, 'Update user password');
    }
  }

  @override
  Future<AuthResult<UserCredential?>> updateUserEmail(String email) async {
    try {
      final result = await _authRepository.updateUserEmail(email);
      if (result == null) {
        return AuthResult.failure(AuthErrorType.invalidCredentials);
      }
      _authNotifier.emitAuthStateChanged(
        AuthState(status: AuthStatus.authenticated, user: result),
      );
      return AuthResult.success(result);
    } catch (e) {
      return _handleException(e, 'Update user email');
    }
  }

  @override
  Future<AuthResult<List<ProfessionalRole>>> getProfessionalRoles() async {
    try {
      final rolesData = await _wrapper.selectAllProfessionalRoles();
      return AuthResult.success(
        rolesData.map((roleMap) => ProfessionalRole.fromJson(roleMap)).toList(),
      );
    } catch (e) {
      return _handleException(e, 'Get professional roles');
    }
  }
}
