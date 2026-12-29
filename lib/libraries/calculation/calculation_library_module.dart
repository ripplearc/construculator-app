import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/calculation/data/data_source/powersync_local_calculation_session_data_source.dart';
import 'package:construculator/libraries/calculation/data/repositories/calculation_session_repository_impl.dart';
import 'package:construculator/libraries/calculation/data/repositories/unsaved_tape_repository_impl.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
import 'package:construculator/libraries/calculation/domain/repositories/unsaved_tape_repository.dart';
import 'package:construculator/libraries/powersync/powersync_module.dart';
import 'package:construculator/libraries/supabase/supabase_module.dart';
import 'package:construculator/libraries/time/clock_module.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// Modular module that registers the calculator's history as an exported
/// binding, so any importing module gains access to
/// [CalculationSessionRepository].
class CalculationLibraryModule extends Module {
  /// Supplies the Supabase and PowerSync dependencies this module needs.
  final AppBootstrap appBootstrap;

  /// Creates a [CalculationLibraryModule] with the given [appBootstrap]
  /// used to configure the Supabase and PowerSync dependencies.
  CalculationLibraryModule(this.appBootstrap);

  @override
  List<Module> get imports => [
    SupabaseModule(appBootstrap),
    PowerSyncModule(appBootstrap),
    ClockModule(),
  ];

  @override
  void exportedBinds(Injector i) {
    i.addLazySingleton<CalculationSessionRepository>(
      () => CalculationSessionRepositoryImpl(
        dataSource: PowerSyncLocalCalculationSessionDataSource(
          database: i.get(),
        ),
        supabaseWrapper: appBootstrap.supabaseWrapper,
        clock: i.get(),
      ),
      config: BindConfig(onDispose: (repository) => repository.dispose()),
    );
  }
}

/// Adds the calculation object that belongs to one signed-in user: the tape
/// history refused after the calculator was left.
///
/// Only the session module calls this, so the next user starts with none.
void registerCalculationPerUserObjects(Injector i) =>
    _registerPerUserObjects(i);

void _registerPerUserObjects(Injector i) {
  i.addLazySingleton<UnsavedTapeRepository>(
    () => UnsavedTapeRepositoryImpl(),
    config: BindConfig(onDispose: (repository) => repository.dispose()),
  );
}
