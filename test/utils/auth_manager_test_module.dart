import 'package:construculator/libraries/analytics/domain/repositories/analytics_repository.dart';
import 'package:construculator/libraries/analytics/testing/fake_analytics_repository.dart';
import 'package:construculator/libraries/auth/auth_manager_impl.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/testing/fake_active_user_provider.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier_controller.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/repositories/supabase_repository_impl.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_notifier.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/company/data/current_company_resolver_impl.dart';
import 'package:construculator/libraries/company/data/data_source/interfaces/local_current_company_data_source.dart';
import 'package:construculator/libraries/company/data/data_source/powersync_local_current_company_data_source.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/company/testing/fake_current_company_database.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/session/interfaces/session_service.dart';
import 'package:construculator/libraries/session/testing/fake_session_service.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/clock_test_module.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// The auth manager over fakes, shared by the auth manager test files.
class AuthManagerTestModule extends Module {
  /// Runs the real profile repository over the fake database when true.
  final bool realRepository;

  AuthManagerTestModule({this.realRepository = false});

  @override
  List<Module> get imports => [ClockTestModule()];
  @override
  void binds(Injector i) {
    i.addSingleton<AuthNotifierController>(() => FakeAuthNotifier());
    i.addSingleton<AuthRepository>(
      () => realRepository
          ? SupabaseRepositoryImpl(supabaseWrapper: i())
          : FakeAuthRepository(clock: i()),
    );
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
