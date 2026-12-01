// coverage:ignore-file
import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/app/check_gate/check_gate_bloc.dart';
import 'package:construculator/app/shell/shell_module.dart';
import 'package:construculator/features/auth/auth_module.dart';
import 'package:construculator/features/consent/consent_module.dart';
import 'package:construculator/features/project/project_module.dart';
import 'package:construculator/libraries/analytics/analytics_module.dart';
import 'package:construculator/libraries/auth/auth_library_module.dart';
import 'package:construculator/libraries/auth/check/auth_check_module.dart';
import 'package:construculator/libraries/auth/check/interfaces/blocked_recovery.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/sign_in_links/sign_in_link_module.dart';
import 'package:construculator/libraries/config/config_module.dart';
import 'package:construculator/libraries/network_status/network_status_module.dart';
import 'package:construculator/libraries/powersync/powersync_module.dart';
import 'package:construculator/libraries/router/router_module.dart';
import 'package:construculator/libraries/router/routes/consent_routes.dart';
import 'package:construculator/libraries/supabase/supabase_module.dart';
import 'package:flutter_modular/flutter_modular.dart';

class AppModule extends Module {
  final AppBootstrap appBootstrap;
  AppModule(this.appBootstrap);

  @override
  List<Module> get imports => [
    RouterModule(),
    ConfigModule(appBootstrap),
    SupabaseModule(appBootstrap),
    AnalyticsModule(appBootstrap),
    AuthLibraryModule(appBootstrap),
    ProjectModule(appBootstrap),
    PowerSyncModule(appBootstrap),
    NetworkStatusModule(appBootstrap),
    AuthCheckModule(appBootstrap),
    SignInLinkModule(appBootstrap),
  ];

  @override
  void binds(Injector i) {
    i.add<CheckGateBloc>(
      () => CheckGateBloc(
        checkFinishedState: i<CheckFinishedState>(),
        blockedRecovery: i<BlockedRecovery>(),
      ),
    );
  }

  @override
  void routes(RouteManager r) {
    r.module('/auth', module: AuthModule(appBootstrap));
    r.module(consentBaseRoute, module: ConsentModule(appBootstrap));
    r.module('/', module: ShellModule(appBootstrap));
  }
}
