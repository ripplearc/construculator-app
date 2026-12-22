import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/estimation/data/data_source/interfaces/cost_estimation_log_data_source.dart';
import 'package:construculator/features/estimation/data/data_source/interfaces/cost_item_data_source.dart';
import 'package:construculator/features/estimation/data/data_source/interfaces/local_cost_item_data_source.dart';
import 'package:construculator/features/estimation/data/data_source/interfaces/your_rate_refusal_data_source.dart';
import 'package:construculator/features/estimation/data/data_source/interfaces/your_rates_data_source.dart';
import 'package:construculator/features/estimation/data/data_source/local_your_rate_refusal_data_source.dart';
import 'package:construculator/features/estimation/data/data_source/local_your_rates_data_source.dart';
import 'package:construculator/features/estimation/data/data_source/powersync_local_cost_item_data_source.dart';
import 'package:construculator/features/estimation/data/data_source/remote_cost_estimation_log_data_source.dart';
import 'package:construculator/features/estimation/data/data_source/remote_cost_item_data_source.dart';
import 'package:construculator/features/estimation/data/repositories/cost_estimation_log_repository_impl.dart';
import 'package:construculator/features/estimation/data/repositories/cost_item_repository_impl.dart';
import 'package:construculator/features/estimation/data/repositories/estimate_cost_lines_repository_impl.dart';
import 'package:construculator/features/estimation/data/repositories/last_used_unit_repository_impl.dart';
import 'package:construculator/features/estimation/data/repositories/unfinished_cost_line_repository_impl.dart';
import 'package:construculator/features/estimation/data/repositories/your_rates_repository_impl.dart';
import 'package:construculator/features/estimation/domain/mappers/cost_item_cost_line_mapper.dart';
import 'package:construculator/features/estimation/domain/repositories/cost_estimation_log_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/cost_item_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/last_used_unit_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/your_rates_repository.dart';
import 'package:construculator/features/estimation/domain/usecases/add_cost_estimation_usecase.dart';
import 'package:construculator/features/estimation/domain/usecases/get_estimate_to_reopen_usecase.dart';
import 'package:construculator/features/estimation/domain/usecases/wait_for_cost_line_on_server_usecase.dart';
import 'package:construculator/features/estimation/presentation/bloc/add_cost_estimation_bloc/add_cost_estimation_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/change_lock_status_bloc/change_lock_status_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/cost_estimation_list_bloc/cost_estimation_list_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/cost_estimation_log_bloc/cost_estimation_log_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/cost_items_bloc/cost_items_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/delete_cost_estimation_bloc/delete_cost_estimation_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/equipment_cost_form_bloc/equipment_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/estimate_summary_bloc/estimate_summary_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/labour_cost_form_bloc/labour_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/material_cost_form_bloc/material_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/rename_estimation_bloc/rename_estimation_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/pages/cost_estimation_landing_page.dart';
import 'package:construculator/libraries/auth/auth_library_module.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/company/company_library_module.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/estimation/data/estimation_tile_provider_impl.dart';
import 'package:construculator/libraries/estimation/domain/estimation_tile_provider.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:construculator/libraries/estimation/domain/repositories/estimate_cost_lines_repository.dart';
import 'package:construculator/libraries/estimation/estimation_library_module.dart';
import 'package:construculator/libraries/identifiers/identifiers_module.dart';
import 'package:construculator/libraries/network_status/network_status_module.dart';
import 'package:construculator/libraries/powersync/powersync_module.dart';
import 'package:construculator/libraries/project/domain/repositories/project_repository.dart';
import 'package:construculator/libraries/project/interfaces/current_project_notifier.dart';
import 'package:construculator/libraries/project/project_library_module.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/storage/storage_module.dart';
import 'package:construculator/libraries/time/clock_module.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';

class EstimationModule extends Module {
  final AppBootstrap appBootstrap;
  EstimationModule(this.appBootstrap);

  /// Exposes the Estimation Feature's UI entry point, hiding its Bloc dependencies.
  static Widget landingPage() {
    return MultiBlocProvider(
      providers: [
        BlocProvider<CostEstimationListBloc>(
          create: (context) =>
              Modular.get<CostEstimationListBloc>()
                ..add(const CostEstimationListStartWatching()),
        ),
        BlocProvider<AddCostEstimationBloc>(
          create: (context) => Modular.get<AddCostEstimationBloc>(),
        ),
        BlocProvider<DeleteCostEstimationBloc>(
          create: (context) => Modular.get<DeleteCostEstimationBloc>(),
        ),
        BlocProvider<ChangeLockStatusBloc>(
          create: (context) => Modular.get<ChangeLockStatusBloc>(),
        ),
        BlocProvider<RenameEstimationBloc>(
          create: (context) => Modular.get<RenameEstimationBloc>(),
        ),
      ],
      child: CostEstimationLandingPage(
        projectId: Modular.get<CurrentProjectNotifier>().currentProjectId ?? '',
        router: Modular.get<AppRouter>(),
        tileProvider: Modular.get<EstimationTileProvider>(),
        logBlocBuilder: () => Modular.get<CostEstimationLogBloc>(),
      ),
    );
  }

  @override
  List<Module> get imports => [
    AuthLibraryModule(appBootstrap),
    CompanyLibraryModule(appBootstrap),
    EstimationLibraryModule(appBootstrap),
    ProjectLibraryModule(appBootstrap),
    ClockModule(),
    IdentifiersModule(),
    StorageModule(),
    PowerSyncModule(appBootstrap),
    NetworkStatusModule(appBootstrap),
  ];

  @override
  void exportedBinds(Injector i) {
    i.add<GetEstimateToReopenUseCase>(
      () => GetEstimateToReopenUseCase(
        unfinishedLines: i.get(),
        estimations: i.get(),
      ),
    );
  }

  @override
  void binds(Injector i) {
    i.addLazySingleton<CostEstimationLogDataSource>(
      () => RemoteCostEstimationLogDataSource(
        supabaseWrapper: appBootstrap.supabaseWrapper,
      ),
    );

    i.addLazySingleton<CostItemDataSource>(
      () => RemoteCostItemDataSource(
        supabaseWrapper: appBootstrap.supabaseWrapper,
      ),
    );

    i.addLazySingleton<LocalCostItemDataSource>(
      () => PowerSyncLocalCostItemDataSource(database: i.get()),
    );

    i.addLazySingleton<LocalYourRatesDataSource>(
      () => LocalYourRatesDataSource(database: i.get(), clock: i.get()),
      config: BindConfig(onDispose: (dataSource) => dataSource.dispose()),
    );

    i.addLazySingleton<YourRateRefusalDataSource>(
      () => LocalYourRateRefusalDataSource(database: i.get(), clock: i.get()),
    );

    i.addLazySingleton<YourRatesDataSource>(
      () => i.get<LocalYourRatesDataSource>(),
    );

    i.addLazySingleton<CostEstimationLogRepository>(
      () => CostEstimationLogRepositoryImpl(
        dataSource: i.get(),
        appLifecycleWrapper: appBootstrap.appLifecycleWrapper,
      ),
      config: BindConfig(onDispose: (repository) => repository.dispose()),
    );

    i.addLazySingleton<CostItemRepository>(
      () => CostItemRepositoryImpl(
        dataSource: i.get<CostItemDataSource>(),
        localDataSource: i.get<LocalCostItemDataSource>(),
      ),
    );

    i.addLazySingleton<EstimateCostLinesRepository>(
      () => EstimateCostLinesRepositoryImpl(
        i.get<CostItemRepository>(),
        const CostItemCostLineMapper(),
      ),
    );

    i.addLazySingleton<LastUsedUnitRepository>(
      () =>
          LastUsedUnitRepositoryImpl(storage: i.get(), authRepository: i.get()),
    );

    i.addLazySingleton<UnfinishedCostLineRepository>(
      () => UnfinishedCostLineRepositoryImpl(
        storage: i.get(),
        authRepository: i.get(),
        clock: i.get(),
      ),
    );

    i.addLazySingleton<YourRatesRepository>(
      () => YourRatesRepositoryImpl(
        dataSource: i.get(),
        refusalDataSource: i.get(),
        authRepository: i.get(),
      ),
    );

    i.add<CostEstimationListBloc>(
      () => CostEstimationListBloc(
        repository: i.get(),
        currentProjectNotifier: Modular.get<CurrentProjectNotifier>(),
      ),
    );
    i.add<AddCostEstimationBloc>(
      () => AddCostEstimationBloc(
        addCostEstimationUseCase: Modular.get<AddCostEstimationUseCase>(),
        projectRepository: Modular.get<ProjectRepository>(),
        currentProjectNotifier: Modular.get<CurrentProjectNotifier>(),
      ),
    );
    i.add<DeleteCostEstimationBloc>(
      () => DeleteCostEstimationBloc(
        costEstimationRepository: i.get(),
        projectRepository: Modular.get<ProjectRepository>(),
        currentProjectNotifier: Modular.get<CurrentProjectNotifier>(),
      ),
    );
    i.add<ChangeLockStatusBloc>(
      () => ChangeLockStatusBloc(
        repository: i.get(),
        projectRepository: Modular.get<ProjectRepository>(),
        currentProjectNotifier: Modular.get<CurrentProjectNotifier>(),
      ),
    );
    i.add<RenameEstimationBloc>(
      () => RenameEstimationBloc(
        repository: i.get(),
        projectRepository: Modular.get<ProjectRepository>(),
        currentProjectNotifier: Modular.get<CurrentProjectNotifier>(),
      ),
    );
    i.add<CostEstimationLogBloc>(
      () => CostEstimationLogBloc(repository: i.get()),
    );
    i.add<EstimateSummaryBloc>(
      () => EstimateSummaryBloc(
        repository: i.get(),
        costItemRepository: i.get(),
        markupProvider: i.get(),
      ),
    );
    i.add<WaitForCostLineOnServerUseCase>(
      () => WaitForCostLineOnServerUseCase(
        repository: i.get(),
        networkStatus: i.get(),
      ),
    );
    i.add<CostItemsBloc>(
      () => CostItemsBloc(
        repository: i.get(),
        unfinishedLineRepository: i.get(),
        networkStatus: i.get(),
        clock: i.get(),
      ),
    );
    i.add<MaterialCostFormBloc>(
      () => MaterialCostFormBloc(
        repository: i.get(),
        lastUsedUnitRepository: i.get(),
        yourRatesRepository: i.get(),
        unfinishedLineRepository: i.get(),
        clock: i.get(),
        idGenerator: i.get(),
      ),
    );
    i.add<LabourCostFormBloc>(() => LabourCostFormBloc());
    i.add<EquipmentCostFormBloc>(
      () => EquipmentCostFormBloc(
        repository: i.get(),
        yourRatesRepository: i.get(),
        companyResolver: Modular.get<CurrentCompanyResolver>(),
        clock: i.get(),
      ),
    );
    i.add<YourRatesBloc>(
      () => YourRatesBloc(
        repository: i.get(),
        companyResolver: Modular.get<CurrentCompanyResolver>(),
        clock: i.get(),
      ),
    );
    i.addSingleton<EstimationTileProvider>(
      () => const EstimationTileProviderImpl(),
    );
  }
}

/// Adds the estimation objects that belong to one signed-in user: the use case
/// that holds the selected project.
///
/// Only the session module calls this, so a new use case is built for the next
/// user.
void registerEstimationPerUserObjects(Injector i) =>
    _registerPerUserObjects(i);

void _registerPerUserObjects(Injector i) {
  i.addLazySingleton<AddCostEstimationUseCase>(
    () => AddCostEstimationUseCase(
      repository: Modular.get<CostEstimationRepository>(),
      authRepository: Modular.get<AuthRepository>(),
      clock: Modular.get<Clock>(),
      currentProjectNotifier: i.get<CurrentProjectNotifier>(),
    ),
  );
}
