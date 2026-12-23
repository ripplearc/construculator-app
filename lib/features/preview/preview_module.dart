import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/preview/data/data_source/interfaces/local_user_preferences_data_source.dart';
import 'package:construculator/features/preview/data/data_source/powersync_local_user_preferences_data_source.dart';
import 'package:construculator/features/preview/data/repositories/kept_markup_rates_repository_impl.dart';
import 'package:construculator/features/preview/data/repositories/last_detail_level_repository_impl.dart';
import 'package:construculator/features/preview/data/repositories/sent_estimate_repository_impl.dart';
import 'package:construculator/features/preview/domain/repositories/kept_markup_rates_repository.dart';
import 'package:construculator/features/preview/domain/repositories/last_detail_level_repository.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/domain/usecases/get_opening_detail_level_usecase.dart';
import 'package:construculator/features/preview/domain/usecases/save_detail_level_usecase.dart';
import 'package:construculator/libraries/auth/auth_library_module.dart';
import 'package:construculator/libraries/estimation/estimation_library_module.dart';
import 'package:construculator/libraries/powersync/powersync_module.dart';
import 'package:construculator/libraries/storage/storage_module.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// The CUJ 7 Preview feature: what it keeps for itself, on the phone and on
/// the account.
class PreviewModule extends Module {
  /// The app's shared bootstrap, handed on to the auth and estimation libraries.
  final AppBootstrap appBootstrap;

  /// Creates the module over the app's [appBootstrap].
  PreviewModule(this.appBootstrap);

  @override
  List<Module> get imports => [
    AuthLibraryModule(appBootstrap),
    PowerSyncModule(appBootstrap),
    StorageModule(),
    EstimationLibraryModule(appBootstrap),
  ];

  @override
  void binds(Injector i) {
    i.addLazySingleton<LastDetailLevelRepository>(
      () => LastDetailLevelRepositoryImpl(i()),
    );
    i.addLazySingleton<SentEstimateRepository>(
      () => const SentEstimateRepositoryImpl(),
    );
    i.add<GetOpeningDetailLevelUseCase>(
      () => GetOpeningDetailLevelUseCase(i()),
    );
    i.add<SaveDetailLevelUseCase>(() => SaveDetailLevelUseCase(i(), i()));
    i.addLazySingleton<LocalUserPreferencesDataSource>(
      () => PowerSyncLocalUserPreferencesDataSource(i()),
    );
    i.addLazySingleton<KeptMarkupRatesRepository>(
      () => KeptMarkupRatesRepositoryImpl(i(), i(), i()),
    );
  }
}
