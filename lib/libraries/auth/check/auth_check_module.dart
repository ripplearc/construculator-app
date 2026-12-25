// coverage:ignore-file
import 'dart:async';

import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/auth/auth_library_module.dart';
import 'package:construculator/libraries/auth/check/auth_event_service.dart';
import 'package:construculator/libraries/auth/check/blocked_recovery_impl.dart';
import 'package:construculator/libraries/auth/check/blocked_retry.dart';
import 'package:construculator/libraries/auth/check/blocked_sign_out.dart';
import 'package:construculator/libraries/auth/check/erase_all_data.dart';
import 'package:construculator/libraries/auth/check/identity_switcher.dart';
import 'package:construculator/libraries/auth/check/interfaces/blocked_recovery.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/kept_data_limit_service.dart';
import 'package:construculator/libraries/auth/check/retry_attempts.dart';
import 'package:construculator/libraries/auth/check/router_sign_in_screen_navigator.dart';
import 'package:construculator/libraries/auth/check/sign_in_check.dart';
import 'package:construculator/libraries/auth/check/sign_out_counts_reporting_service.dart';
import 'package:construculator/libraries/auth/check/sign_out_handler.dart';
import 'package:construculator/libraries/auth/check/sign_out_intent.dart';
import 'package:construculator/libraries/auth/check/start_up_recovery.dart';
import 'package:construculator/libraries/auth/check/unstopped_run_handler.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/consent/consent_library_module.dart';
import 'package:construculator/libraries/consent/domain/usecases/watch_consent_status_usecase.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_manager.dart';
import 'package:construculator/libraries/powersync/powersync_module.dart';
import 'package:construculator/libraries/powersync/powersync_synced_data_service.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/router_module.dart';
import 'package:construculator/libraries/storage/interfaces/app_files_eraser.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/interfaces/owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/interfaces/storage_service.dart';
import 'package:construculator/libraries/storage/local_data_delete_service.dart';
import 'package:construculator/libraries/storage/sign_out_counts_service.dart';
import 'package:construculator/libraries/storage/storage_module.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/supabase_module.dart';
import 'package:construculator/libraries/time/clock_module.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// Wires the sign-in check, the queue it runs on and the service that feeds
/// both from the Supabase auth events, and the retry screen's recovery
/// ([BlockedRecovery]) on the same queue, check and recovery instances. A run
/// the queue finds still hung is handled by [UnstoppedRunHandler].
///
/// [AuthEventService] is an eager singleton, so it listens from the moment the
/// module is committed at app start, before the first screen.
class AuthCheckModule extends Module {
  static const _defaultActionTimeout = Duration(seconds: 30);
  static const _routerTimeout = Duration(seconds: 10);

  /// Where the Sentry, analytics and session objects come from.
  final AppBootstrap appBootstrap;

  /// How long an action of a queue item may run before it counts as hung.
  final Duration actionTimeout;

  /// A module that takes its Sentry, analytics and session objects from
  /// [appBootstrap]. [actionTimeout] is 30 seconds unless a test shortens it.
  AuthCheckModule(
    this.appBootstrap, {
    this.actionTimeout = _defaultActionTimeout,
  });

  @override
  List<Module> get imports => [
    AuthLibraryModule(appBootstrap),
    SupabaseModule(appBootstrap),
    StorageModule(),
    PowerSyncModule(appBootstrap),
    ClockModule(),
    RouterModule(),
    ConsentLibraryModule(appBootstrap),
  ];

  @override
  void exportedBinds(Injector i) {
    OwnerRecordStorageService ownerRecords() =>
        appBootstrap.ownerRecordStorage ?? i<OwnerRecordStorageService>();

    i.addSingleton<RetryAttempts>(
      () => RetryAttempts(
        deviceSpace:
            appBootstrap.deviceSpaceStorage ?? i<DeviceSpaceStorageService>(),
      ),
    );
    i.addSingleton<UnstoppedRunHandler>(
      () => UnstoppedRunHandler(
        state: i<CheckFinishedState>(),
        attempts: i<RetryAttempts>(),
      ),
    );
    i.addSingleton<AuthEventQueue>(
      () => AuthEventQueue(
        actionTimeout: actionTimeout,
        onUnstoppedRun: () => unawaited(i<UnstoppedRunHandler>().handle()),
      ),
    );
    i.addLazySingleton<SignOutCountsService>(
      () => SignOutCountsService(
        deviceSpace:
            appBootstrap.deviceSpaceStorage ?? i<DeviceSpaceStorageService>(),
      ),
    );
    i.addSingleton<LocalDataDeleteService>(
      () => LocalDataDeleteService(
        ownerRecords: ownerRecords(),
        database: i<PowerSyncDatabaseWrapper>(),
        syncedData: PowerSyncSyncedDataService(manager: i<PowerSyncManager>()),
        userSpace: i<StorageService>(),
        counts: i<SignOutCountsService>(),
      ),
    );
    i.addSingleton<IdentitySwitcher>(
      () => IdentitySwitcher(
        sentryWrapper: appBootstrap.sentryWrapper,
        analyticsRepository: appBootstrap.analyticsRepository,
        wrapper: i<SupabaseWrapper>(),
      ),
    );
    i.addSingleton<SignInCheck>(
      () => SignInCheck(
        ownerRecords: ownerRecords(),
        deleteService: i<LocalDataDeleteService>(),
        sessionService: appBootstrap.sessionService,
        powerSync: i<PowerSyncManager>(),
        wrapper: i<SupabaseWrapper>(),
        resetIdentity: i<IdentitySwitcher>().switchToSignedInUser,
      ),
    );
    i.addSingleton<PendingSignOutIntent>(PendingSignOutIntent.new);
    i.addSingleton<SignOutHandler>(
      () => SignOutHandler(
        signInCheck: i<SignInCheck>(),
        ownerRecords: ownerRecords(),
        deleteService: i<LocalDataDeleteService>(),
        clearIdentity: i<IdentitySwitcher>().clearIdentity,
        signInScreen: RouterSignInScreenNavigator(
          router: Modular.get<AppRouter>,
        ),
        clock: i<Clock>(),
        routerTimeout: _routerTimeout,
      ),
    );
    i.addSingleton<StartUpRecovery>(
      () => StartUpRecovery(
        ownerRecords: ownerRecords(),
        deleteService: i<LocalDataDeleteService>(),
        wrapper: i<SupabaseWrapper>(),
        signOutHandler: i<SignOutHandler>(),
        signOutIntent: i<PendingSignOutIntent>(),
        clock: i<Clock>(),
        keptDataLimit: KeptDataLimitService(
          deviceSpace:
              appBootstrap.deviceSpaceStorage ?? i<DeviceSpaceStorageService>(),
          clock: i<Clock>(),
          days: appBootstrap.config.keptDataDays,
        ),
      ),
    );
    i.addSingleton<SignOutCountsReportingService>(
      () => SignOutCountsReportingService(
        counts: i<SignOutCountsService>(),
        watchConsentStatus: i<WatchConsentStatusUseCase>(),
        analytics: appBootstrap.analyticsRepository,
        state: i<CheckFinishedState>(),
      ),
      config: BindConfig(onDispose: (service) => service.dispose()),
    );
    i.addSingleton<AuthEventService>(
      () => AuthEventService(
        wrapper: i<SupabaseWrapper>(),
        queue: i<AuthEventQueue>(),
        state: i<CheckFinishedState>(),
        signInCheck: i<SignInCheck>(),
        signOutHandler: i<SignOutHandler>(),
        signOutIntent: i<PendingSignOutIntent>(),
        recovery: i<StartUpRecovery>(),
      ),
    );
    i.addSingleton<BlockedRecovery>(
      () => BlockedRecoveryImpl(
        retry: BlockedRetry(
          queue: i<AuthEventQueue>(),
          state: i<CheckFinishedState>(),
          ownerRecords: ownerRecords(),
          recovery: i<StartUpRecovery>(),
          signInCheck: i<SignInCheck>(),
          wrapper: i<SupabaseWrapper>(),
          attempts: i<RetryAttempts>(),
        ),
        signOut: BlockedSignOut(
          authManager: i<AuthManager>(),
          queue: i<AuthEventQueue>(),
          state: i<CheckFinishedState>(),
          signOutHandler: i<SignOutHandler>(),
          wrapper: i<SupabaseWrapper>(),
          logoutTimeout: actionTimeout,
        ),
        eraseAllData: EraseAllData(
          queue: i<AuthEventQueue>(),
          state: i<CheckFinishedState>(),
          powerSync: i<PowerSyncManager>(),
          appFiles: i<AppFilesEraser>(),
          userSpace: i<StorageService>(),
          ownerRecords: ownerRecords(),
          attempts: i<RetryAttempts>(),
        ),
      ),
    );
  }
}
