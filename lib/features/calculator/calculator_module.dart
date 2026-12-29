import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/calculator/data/data_source/interfaces/local_group_order_data_source.dart';
import 'package:construculator/features/calculator/data/data_source/interfaces/local_recents_data_source.dart';
import 'package:construculator/features/calculator/data/data_source/interfaces/local_trade_stores_data_source.dart';
import 'package:construculator/features/calculator/data/data_source/powersync_local_group_order_data_source.dart';
import 'package:construculator/features/calculator/data/data_source/powersync_local_recents_data_source.dart';
import 'package:construculator/features/calculator/data/data_source/powersync_local_trade_stores_data_source.dart';
import 'package:construculator/features/calculator/data/repositories/calculator_preferences_repository_impl.dart';
import 'package:construculator/features/calculator/data/repositories/calculator_rates_repository_impl.dart';
import 'package:construculator/features/calculator/data/repositories/group_order_repository_impl.dart';
import 'package:construculator/features/calculator/data/repositories/recents_repository_impl.dart';
import 'package:construculator/features/calculator/data/repositories/trade_stores_repository_impl.dart';
import 'package:construculator/features/calculator/domain/repositories/calculator_preferences_repository.dart';
import 'package:construculator/features/calculator/domain/repositories/calculator_rates_repository.dart';
import 'package:construculator/features/calculator/domain/repositories/group_order_repository.dart';
import 'package:construculator/features/calculator/domain/repositories/recents_repository.dart';
import 'package:construculator/features/calculator/domain/repositories/trade_stores_repository.dart';
import 'package:construculator/features/calculator/domain/usecases/add_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/bank_calculation_session_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/delete_calculation_session_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/delete_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/update_cost_rate_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/update_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/update_waste_factor_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_fence_count_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_footing_volumes_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_history_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_material_weights_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_spacing_counts_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_trade_stores_usecase.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/libraries/auth/auth_library_module.dart';
import 'package:construculator/libraries/calculation/calculation_library_module.dart';
import 'package:construculator/libraries/powersync/powersync_module.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/router_module.dart';
import 'package:construculator/libraries/time/clock_module.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:powersync/powersync.dart';

/// The calculator feature: its page, the bloc the page creates for its
/// lifetime, the settings repository the bloc watches, which follows the
/// signed-in profile through the auth library, and the trade stores repository
/// over the synced `user_calculator_stores` rows, which the bloc reads the
/// sheet counts through. The history a finished tape is banked to, and the
/// history stage reads back, is the calculation library's, imported here.
class CalculatorModule extends Module {
  /// The app's shared bootstrap, handed on to the imported
  /// [AuthLibraryModule] so the repository sees the same auth state as the
  /// rest of the app.
  final AppBootstrap appBootstrap;

  /// Creates the module over the app's [appBootstrap].
  CalculatorModule(this.appBootstrap);

  @override
  List<Module> get imports => [
    AuthLibraryModule(appBootstrap),
    CalculationLibraryModule(appBootstrap),
    PowerSyncModule(appBootstrap),
    ClockModule(),
    RouterModule(),
  ];

  @override
  void binds(Injector i) {
    i.addLazySingleton<CalculatorPreferencesRepository>(
      () => CalculatorPreferencesRepositoryImpl(
        authNotifier: i(),
        authManager: i(),
        activeUserProvider: i(),
      ),
      config: BindConfig(onDispose: (repository) => repository.dispose()),
    );
    i.addLazySingleton<LocalTradeStoresDataSource>(
      () => PowerSyncLocalTradeStoresDataSource(
        database: Modular.get<PowerSyncDatabase>(),
      ),
      config: BindConfig(onDispose: (source) => source.dispose()),
    );
    i.addLazySingleton<TradeStoresRepository>(
      () => TradeStoresRepositoryImpl(
        dataSource: i(),
        supabaseWrapper: appBootstrap.supabaseWrapper,
        clock: i(),
      ),
      config: BindConfig(onDispose: (repository) => repository.dispose()),
    );
    i.add<WatchTradeStoresUseCase>(
      () => WatchTradeStoresUseCase(
        repository: i(),
        rates: Modular.get<CalculatorRatesRepository>(),
      ),
    );
    i.add<WatchFootingVolumesUseCase>(
      () => WatchFootingVolumesUseCase(repository: i()),
    );
    i.add<WatchFenceCountUseCase>(
      () => WatchFenceCountUseCase(repository: i()),
    );
    i.add<WatchSpacingCountsUseCase>(
      () => WatchSpacingCountsUseCase(repository: i()),
    );
    i.add<WatchMaterialWeightsUseCase>(
      () => WatchMaterialWeightsUseCase(repository: i()),
    );
    i.addLazySingleton<LocalRecentsDataSource>(
      () => PowerSyncLocalRecentsDataSource(
        database: Modular.get<PowerSyncDatabase>(),
      ),
      config: BindConfig(onDispose: (source) => source.dispose()),
    );
    i.addLazySingleton<RecentsRepository>(
      () => RecentsRepositoryImpl(dataSource: i()),
      config: BindConfig(onDispose: (repository) => repository.dispose()),
    );
    i.addLazySingleton<LocalGroupOrderDataSource>(
      () => PowerSyncLocalGroupOrderDataSource(
        database: Modular.get<PowerSyncDatabase>(),
      ),
      config: BindConfig(onDispose: (source) => source.dispose()),
    );
    i.addLazySingleton<GroupOrderRepository>(
      () => GroupOrderRepositoryImpl(
        dataSource: i(),
        clock: i(),
        defaultOrder: CalculatorGroupId.defaultOrder,
      ),
      config: BindConfig(onDispose: (repository) => repository.dispose()),
    );
    i.add<DeleteMaterialSizeUseCase>(
      () => DeleteMaterialSizeUseCase(repository: i()),
    );
    i.add<AddMaterialSizeUseCase>(
      () => AddMaterialSizeUseCase(repository: i()),
    );
    i.add<UpdateMaterialSizeUseCase>(
      () => UpdateMaterialSizeUseCase(repository: i()),
    );
    i.add<UpdateCostRateUseCase>(
      () => UpdateCostRateUseCase(
        repository: Modular.get<CalculatorRatesRepository>(),
      ),
    );
    i.add<UpdateWasteFactorUseCase>(
      () => UpdateWasteFactorUseCase(repository: i()),
    );
    i.add<BankCalculationSessionUseCase>(
      () => BankCalculationSessionUseCase(repository: i()),
    );
    i.add<DeleteCalculationSessionUseCase>(
      () => DeleteCalculationSessionUseCase(repository: i()),
    );
    i.add<WatchHistoryUseCase>(
      () => WatchHistoryUseCase(repository: i(), clock: i()),
    );
    i.add<CalculatorBloc>(
      () => CalculatorBloc(
        preferencesRepository: i(),
        tradeStores: i(),
        deleteMaterialSize: i(),
        addMaterialSize: i(),
        updateMaterialSize: i(),
        updateCostRate: i(),
        updateWasteFactor: i(),
        bankSession: i(),
        deleteSession: i(),
        watchHistory: i(),
        groupOrder: i(),
      ),
    );
  }

  @override
  void routes(RouteManager r) {
    r.child(
      '/',
      child: (_) => CalculatorPage(
        router: Modular.get<AppRouter>(),
        calculatorBlocFactory: () => Modular.get<CalculatorBloc>(),
      ),
    );
  }
}

/// Adds the calculator objects that belong to one signed-in user: the rates
/// store.
///
/// Only the session module calls this. The calculator's own module ends when
/// the calculator closes, and a price the user saved must still be there when
/// it opens again (decision tree rows 234 and 627).
void registerCalculatorPerUserObjects(Injector i) => _registerPerUserObjects(i);

void _registerPerUserObjects(Injector i) {
  i.addLazySingleton<CalculatorRatesRepository>(
    CalculatorRatesRepositoryImpl.new,
    config: BindConfig(onDispose: (repository) => repository.dispose()),
  );
}
