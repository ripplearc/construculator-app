import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/estimation/data/data_source/interfaces/cost_estimation_data_source.dart';
import 'package:construculator/libraries/estimation/data/data_source/interfaces/powersync_cost_estimation_data_source.dart';
import 'package:construculator/libraries/estimation/data/data_source/powersync_cost_estimation_data_source_impl.dart';
import 'package:construculator/libraries/estimation/data/data_source/remote_cost_estimation_data_source.dart';
import 'package:construculator/libraries/estimation/data/repositories/cost_estimation_repository_impl.dart';
import 'package:construculator/libraries/estimation/data/zero_estimate_markup_provider.dart';
import 'package:construculator/libraries/estimation/domain/estimate_markup_provider.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:construculator/libraries/powersync/powersync_module.dart';
import 'package:construculator/libraries/supabase/supabase_module.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// Modular module that registers estimation data-layer dependencies
/// as exported bindings so any importing module gains access to
/// [CostEstimationDataSource], [CostEstimationRepository] and
/// [EstimateMarkupProvider].
class EstimationLibraryModule extends Module {
  final AppBootstrap appBootstrap;

  /// Creates an [EstimationLibraryModule] with the given [appBootstrap]
  /// used to configure the Supabase dependency.
  EstimationLibraryModule(this.appBootstrap);

  @override
  List<Module> get imports => [
    SupabaseModule(appBootstrap),
    PowerSyncModule(appBootstrap),
  ];

  @override
  void exportedBinds(Injector i) {
    i.addLazySingleton<CostEstimationDataSource>(
      () => RemoteCostEstimationDataSource(supabaseWrapper: i.get()),
    );

    i.addLazySingleton<PowerSyncCostEstimationDataSource>(
      () => PowerSyncCostEstimationDataSourceImpl(wrapper: i.get()),
    );

    i.addLazySingleton<CostEstimationRepository>(
      () => CostEstimationRepositoryImpl(
        dataSource: i.get<CostEstimationDataSource>(),
        localDataSource: i.get<PowerSyncCostEstimationDataSource>(),
      ),
      config: BindConfig(onDispose: (repository) => repository.dispose()),
    );

    i.addLazySingleton<EstimateMarkupProvider>(
      () => const ZeroEstimateMarkupProvider(),
    );
  }
}
