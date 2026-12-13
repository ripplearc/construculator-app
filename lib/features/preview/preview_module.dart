import 'package:construculator/features/preview/data/repositories/last_detail_level_repository_impl.dart';
import 'package:construculator/features/preview/domain/repositories/last_detail_level_repository.dart';
import 'package:construculator/libraries/storage/storage_module.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// The CUJ 7 Preview feature: what it keeps on the phone for itself.
class PreviewModule extends Module {
  @override
  List<Module> get imports => [StorageModule()];

  @override
  void binds(Injector i) {
    i.addLazySingleton<LastDetailLevelRepository>(
      () => LastDetailLevelRepositoryImpl(i()),
    );
  }
}
