import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/calculations/presentation/bloc/calculation_sessions_bloc/calculation_sessions_bloc.dart';
import 'package:construculator/features/calculations/presentation/pages/calculations_page.dart';
import 'package:construculator/libraries/calculation/calculation_library_module.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/router_module.dart';
import 'package:construculator/libraries/time/clock_module.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// The Calculations tab: the phone's sessions by day over the calculation
/// library's repository, and the root route pointing to [CalculationsPage].
class CalculationsModule extends Module {
  /// The app's shared bootstrap, handed on to the imported
  /// [CalculationLibraryModule].
  final AppBootstrap appBootstrap;

  /// Creates the module over the app's [appBootstrap].
  CalculationsModule(this.appBootstrap);

  @override
  List<Module> get imports => [
    CalculationLibraryModule(appBootstrap),
    RouterModule(),
    ClockModule(),
  ];

  @override
  void binds(Injector i) {
    i.add<CalculationSessionsBloc>(
      () => CalculationSessionsBloc(repository: i(), clock: i()),
    );
  }

  /// The tab's root widget: [CalculationsPage] under a
  /// [CalculationSessionsBloc] that starts its watch on creation, hiding
  /// the bloc from the shell as `EstimationModule.landingPage` does.
  static Widget page() => BlocProvider<CalculationSessionsBloc>(
    create: (_) =>
        Modular.get<CalculationSessionsBloc>()
          ..add(const CalculationSessionsWatchStarted()),
    child: CalculationsPage(router: Modular.get<AppRouter>()),
  );

  @override
  void routes(RouteManager r) {
    r.child('/', child: (_) => page());
  }
}
