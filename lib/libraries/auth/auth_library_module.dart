import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/auth/auth_manager_impl.dart';
import 'package:construculator/libraries/auth/auth_notifier_impl.dart';
import 'package:construculator/libraries/auth/check/check_finished_state_impl.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier_controller.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/repositories/supabase_repository_impl.dart';
import 'package:construculator/libraries/company/company_library_module.dart';
import 'package:construculator/libraries/company/data/data_source/interfaces/local_current_company_data_source.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/supabase/supabase_module.dart';
import 'package:flutter_modular/flutter_modular.dart';

class AuthLibraryModule extends Module {
  final AppBootstrap appBootstrap;
  AuthLibraryModule(this.appBootstrap);
  @override
  List<Module> get imports => [
    SupabaseModule(appBootstrap),
    CompanyLibraryModule(appBootstrap),
  ];
  final AuthNotifierController authNotifierImpl = AuthNotifierImpl();
  @override
  void binds(Injector i) {
    i.addLazySingleton<AuthNotifierController>(() => authNotifierImpl);
    i.addLazySingleton<AuthRepository>(
      () => SupabaseRepositoryImpl(supabaseWrapper: i()),
    );
  }

  @override
  void exportedBinds(Injector i) {
    i.addLazySingleton<CheckFinishedState>(CheckFinishedStateImpl.new);
    i.addLazySingleton<ActiveUserProvider>(() => i.get<CheckFinishedState>());
    i.addLazySingleton<AuthNotifier>(() => authNotifierImpl);
    i.addLazySingleton<AuthManager>(
      () => AuthManagerImpl(
        wrapper: i(),
        authRepository: i(),
        authNotifier: i(),
        sentryWrapper: appBootstrap.sentryWrapper,
        analyticsRepository: appBootstrap.analyticsRepository,
        currentCompanyResolver: () => Modular.tryGet<CurrentCompanyResolver>(),
        clearKeptCompanyId: () =>
            Modular.get<LocalCurrentCompanyDataSource>().clearCompanyId(),
        sessionService: appBootstrap.sessionService,
        activeUserProvider: i(),
      ),
      config: BindConfig(onDispose: (manager) => manager.dispose()),
    );
  }
}
