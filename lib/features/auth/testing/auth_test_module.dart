// coverage:ignore-file
import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/auth/domain/usecases/check_email_availability_usecase.dart';
import 'package:construculator/features/auth/domain/usecases/create_account_usecase.dart';
import 'package:construculator/features/auth/domain/usecases/get_professional_roles_usecase.dart';
import 'package:construculator/features/auth/domain/usecases/login_usecase.dart';
import 'package:construculator/features/auth/domain/usecases/reset_password_usecase.dart';
import 'package:construculator/features/auth/domain/usecases/send_otp_usecase.dart';
import 'package:construculator/features/auth/domain/usecases/set_new_password_usecase.dart';
import 'package:construculator/features/auth/domain/usecases/verify_otp_usecase.dart';
import 'package:construculator/features/auth/presentation/bloc/create_account_bloc/create_account_bloc.dart';
import 'package:construculator/features/auth/presentation/bloc/enter_password_bloc/enter_password_bloc.dart';
import 'package:construculator/features/auth/presentation/bloc/forgot_password_bloc/forgot_password_bloc.dart';
import 'package:construculator/features/auth/presentation/bloc/login_with_email_bloc/login_with_email_bloc.dart';
import 'package:construculator/features/auth/presentation/bloc/otp_verification_bloc/otp_verification_bloc.dart';
import 'package:construculator/features/auth/presentation/bloc/register_with_email_bloc/register_with_email_bloc.dart';
import 'package:construculator/features/auth/presentation/bloc/set_new_password_bloc/set_new_password_bloc.dart';
import 'package:construculator/libraries/analytics/current_screen_tracker.dart';
import 'package:construculator/libraries/analytics/domain/repositories/analytics_repository.dart';
import 'package:construculator/libraries/analytics/testing/fake_analytics_repository.dart';
import 'package:construculator/libraries/analytics/testing/fake_feature_flag_repository.dart';
import 'package:construculator/libraries/app_lifecycle/testing/fake_app_lifecycle_wrapper.dart';
import 'package:construculator/libraries/app_links/testing/fake_app_links_wrapper.dart';
import 'package:construculator/libraries/auth/auth_library_module.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier_controller.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_notifier.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/config/env_constants.dart';
import 'package:construculator/libraries/config/interfaces/env_loader.dart';
import 'package:construculator/libraries/config/testing/fake_app_config.dart';
import 'package:construculator/libraries/config/testing/fake_env_loader.dart';
import 'package:construculator/libraries/consent/domain/repositories/consent_repository.dart';
import 'package:construculator/libraries/consent/domain/usecases/check_consent_status_usecase.dart';
import 'package:construculator/libraries/consent/domain/usecases/record_consent_usecase.dart';
import 'package:construculator/libraries/consent/testing/fake_consent_repository.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database.dart';
import 'package:construculator/libraries/router/testing/router_test_module.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/session/testing/fake_session_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/clock_test_module.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';

class AuthTestModule extends Module {
  final AppBootstrap appBootstrap = AppBootstrap(
    envLoader: FakeEnvLoader(),
    config: FakeAppConfig(),
    supabaseWrapper: FakeSupabaseWrapper(clock: FakeClockImpl()),
    sentryWrapper: FakeSentryWrapper(),
    analyticsRepository: FakeAnalyticsRepository(),
    powerSyncDatabase: FakePowerSyncDatabase(),
    featureFlagRepository: FakeFeatureFlagRepository(),
    currentScreenTracker: CurrentScreenTracker(),
    appLifecycleWrapper: FakeAppLifecycleWrapper(),
    appLinksWrapper: FakeAppLinksWrapper(),
    appVersion: '1.0.0',
    sessionService: FakeSessionService(),
  );

  @override
  List<Module> get imports => [
    ClockTestModule(),
    AuthLibraryModule(
      AppBootstrap(
        // Defaults to 'on' here so existing signup-consent tests exercise
        // _recordSignupConsent the way they did before that call was gated
        // -- a test that is specifically about the flag being off grabs
        // Modular.get<EnvLoader>() and overrides it. Pairs with
        // persistenceReady: true on the bloc bind below; the flag alone
        // cannot reach that code path any more.
        envLoader: FakeEnvLoader()..setEnvVar(consentGateEnabledKey, 'true'),
        config: FakeAppConfig(),
        supabaseWrapper: FakeSupabaseWrapper(clock: FakeClockImpl()),
        sentryWrapper: FakeSentryWrapper(),
        // Shared with the outer appBootstrap, not fresh fakes: AuthManagerImpl
        // is built from this bootstrap, and tests observe events and PowerSync
        // state through the outer instances via Modular.get.
        analyticsRepository: appBootstrap.analyticsRepository,
        powerSyncDatabase: appBootstrap.powerSyncDatabase,
        featureFlagRepository: appBootstrap.featureFlagRepository,
        currentScreenTracker: appBootstrap.currentScreenTracker,
        appLifecycleWrapper: appBootstrap.appLifecycleWrapper,
        appLinksWrapper: appBootstrap.appLinksWrapper,
        appVersion: appBootstrap.appVersion,
        sessionService: appBootstrap.sessionService,
      ),
    ),
    RouterTestModule(),
  ];

  @override
  void binds(Injector i) {
    i.addSingleton<AuthNotifierController>(() => FakeAuthNotifier());
    i.addSingleton<AuthNotifier>(
      () => i<AuthNotifierController>() as AuthNotifier,
    );
    i.addSingleton<AuthRepository>(() => FakeAuthRepository(clock: i<Clock>()));
    i.addSingleton<AnalyticsRepository>(() => appBootstrap.analyticsRepository);

    i.add<ResetPasswordUseCase>(() => ResetPasswordUseCase(i()));
    i.add<GetProfessionalRolesUseCase>(() => GetProfessionalRolesUseCase(i()));
    i.add<CheckEmailAvailabilityUseCase>(
      () => CheckEmailAvailabilityUseCase(i()),
    );
    i.add<CreateAccountUseCase>(() => CreateAccountUseCase(i(), i()));
    i.add<SendOtpUseCase>(() => SendOtpUseCase(i()));

    // Signup records an initial acceptance, so the consent path has to be
    // resolvable here. Faked at the repository because it belongs to another
    // library — tests drive it via Modular.get<ConsentRepository>().
    i.addSingleton<ConsentRepository>(FakeConsentRepository.new);
    i.add<CheckConsentStatusUseCase>(() => CheckConsentStatusUseCase(i()));
    i.add<RecordConsentUseCase>(() => RecordConsentUseCase(i()));
    i.add<VerifyOtpUseCase>(() => VerifyOtpUseCase(i()));
    i.add<LoginUseCase>(() => LoginUseCase(i()));
    i.add<SetNewPasswordUseCase>(() => SetNewPasswordUseCase(i()));
    i.add<OtpVerificationBloc>(
      () => OtpVerificationBloc(
        verifyOtpUseCase: i(),
        sendOtpUseCase: i(),
        resetPasswordUseCase: i(),
      ),
    );
    i.add<RegisterWithEmailBloc>(
      () => RegisterWithEmailBloc(
        checkEmailAvailabilityUseCase: i(),
        sendOtpUseCase: i(),
      ),
    );
    i.add<CreateAccountBloc>(
      () => CreateAccountBloc(
        createAccountUseCase: i(),
        getProfessionalRolesUseCase: i(),
        sendOtpUseCase: i(),
        analyticsRepository: appBootstrap.analyticsRepository,
        checkConsentStatusUseCase: i(),
        recordConsentUseCase: i(),
        envLoader: Modular.get<EnvLoader>(),
        // Stands in for CA-971 having landed, so the recording tests keep
        // exercising the real write path while consentPersistenceReady is
        // false. The real AuthModule passes nothing and gets the block.
        persistenceReady: true,
      ),
    );
    i.add<LoginWithEmailBloc>(
      () => LoginWithEmailBloc(checkEmailAvailabilityUseCase: i()),
    );
    i.add<EnterPasswordBloc>(
      () => EnterPasswordBloc(
        loginUseCase: i(),
        analyticsRepository: appBootstrap.analyticsRepository,
      ),
    );
    i.add<ForgotPasswordBloc>(
      () => ForgotPasswordBloc(resetPasswordUseCase: i()),
    );
    i.add<SetNewPasswordBloc>(
      () => SetNewPasswordBloc(setNewPasswordUseCase: i()),
    );
  }
}
