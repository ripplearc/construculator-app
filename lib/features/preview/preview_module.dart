import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/preview/data/repositories/last_detail_level_repository_impl.dart';
import 'package:construculator/features/preview/data/repositories/sent_estimate_repository_impl.dart';
import 'package:construculator/features/preview/domain/repositories/last_detail_level_repository.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/domain/usecases/get_opening_detail_level_usecase.dart';
import 'package:construculator/features/preview/domain/usecases/save_detail_level_usecase.dart';
import 'package:construculator/libraries/estimation/estimation_library_module.dart';
import 'package:construculator/libraries/storage/storage_module.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// The CUJ 7 Preview feature: what it keeps on the phone for itself.
class PreviewModule extends Module {
  /// The bootstrap that the estimation library needs.
  final AppBootstrap appBootstrap;

  /// Creates the module with the bootstrap the estimation library needs.
  PreviewModule(this.appBootstrap);

  @override
  List<Module> get imports => [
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
  }
}
