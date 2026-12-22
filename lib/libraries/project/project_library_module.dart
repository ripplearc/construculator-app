import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/powersync/powersync_module.dart';
import 'package:construculator/libraries/project/data/current_project_notifier_impl.dart';
import 'package:construculator/libraries/project/data/data_source/interfaces/local_project_contact_data_source.dart';
import 'package:construculator/libraries/project/data/data_source/interfaces/permission_data_source.dart';
import 'package:construculator/libraries/project/data/data_source/interfaces/project_data_source.dart';
import 'package:construculator/libraries/project/data/data_source/interfaces/project_search_data_source.dart';
import 'package:construculator/libraries/project/data/data_source/interfaces/project_setting_data_source.dart';
import 'package:construculator/libraries/project/data/data_source/local_jwt_project_permission_data_source.dart';
import 'package:construculator/libraries/project/data/data_source/powersync_local_project_contact_data_source.dart';
import 'package:construculator/libraries/project/data/data_source/remote_project_data_source.dart';
import 'package:construculator/libraries/project/data/data_source/remote_project_search_data_source.dart';
import 'package:construculator/libraries/project/data/data_source/remote_project_setting_data_source.dart';
import 'package:construculator/libraries/project/data/repositories/project_contact_repository_impl.dart';
import 'package:construculator/libraries/project/data/repositories/project_repository_impl.dart';
import 'package:construculator/libraries/project/data/repositories/project_search_repository_impl.dart';
import 'package:construculator/libraries/project/data/repositories/project_setting_repository_impl.dart';
import 'package:construculator/libraries/project/domain/repositories/project_contact_repository.dart';
import 'package:construculator/libraries/project/domain/repositories/project_repository.dart';
import 'package:construculator/libraries/project/domain/repositories/project_search_repository.dart';
import 'package:construculator/libraries/project/domain/repositories/project_setting_repository.dart';
import 'package:construculator/libraries/project/interfaces/current_project_notifier.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/supabase_module.dart';
import 'package:construculator/libraries/time/clock_module.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:flutter_modular/flutter_modular.dart';

class ProjectLibraryModule extends Module {
  final AppBootstrap appBootstrap;
  ProjectLibraryModule(this.appBootstrap);

  @override
  List<Module> get imports => [
    ClockModule(),
    SupabaseModule(appBootstrap),
    PowerSyncModule(appBootstrap),
  ];

  @override
  void routes(RouteManager r) {}

  @override
  void exportedBinds(Injector i) => _registerDependencies(i);
}

void _registerDependencies(Injector i) {
  i.addLazySingleton<ProjectDataSource>(
    () => RemoteProjectDataSource(
      supabaseWrapper: Modular.get<SupabaseWrapper>(),
    ),
  );

  i.addLazySingleton<ProjectPermissionDataSource>(
    () => LocalJwtProjectPermissionDataSource(
      supabaseWrapper: Modular.get<SupabaseWrapper>(),
    ),
  );

  i.addLazySingleton<ProjectSearchDataSource>(
    () => RemoteProjectSearchDataSource(
      supabaseWrapper: Modular.get<SupabaseWrapper>(),
    ),
  );

  i.addLazySingleton<ProjectSettingDataSource>(
    () => RemoteProjectSettingDataSource(
      supabaseWrapper: Modular.get<SupabaseWrapper>(),
    ),
  );

  i.addLazySingleton<ProjectSettingRepository>(
    () => ProjectSettingRepositoryImpl(
      dataSource: Modular.get<ProjectSettingDataSource>(),
      permissionDataSource: Modular.get<ProjectPermissionDataSource>(),
    ),
    config: BindConfig(onDispose: (repository) => repository.dispose()),
  );

  i.addLazySingleton<LocalProjectContactDataSource>(
    () => PowerSyncLocalProjectContactDataSource(
      database: i.get(),
      clock: Modular.get<Clock>(),
    ),
  );

  i.addLazySingleton<ProjectContactRepository>(
    () => ProjectContactRepositoryImpl(
      dataSource: i.get<LocalProjectContactDataSource>(),
    ),
  );

  i.addLazySingleton<ProjectSearchRepository>(
    () => ProjectSearchRepositoryImpl(
      dataSource: Modular.get<ProjectSearchDataSource>(),
    ),
  );
}

/// Adds the project objects that belong to one signed-in user: the selected
/// project and the project repository that reads it.
///
/// Only the session module calls this, so both are removed when the user
/// signs out and new ones are created at the next sign-in.
void registerProjectPerUserObjects(Injector i) => _registerPerUserObjects(i);

void _registerPerUserObjects(Injector i) {
  i.addLazySingleton<CurrentProjectNotifier>(
    () => CurrentProjectNotifierImpl(),
  );

  i.addLazySingleton<ProjectRepository>(
    () => ProjectRepositoryImpl(
      projectDataSource: Modular.get<ProjectDataSource>(),
      permissionDataSource: Modular.get<ProjectPermissionDataSource>(),
      currentProjectNotifier: i.get<CurrentProjectNotifier>(),
      clock: Modular.get<Clock>(),
    ),
    config: BindConfig(onDispose: (repository) => repository.dispose()),
  );
}
