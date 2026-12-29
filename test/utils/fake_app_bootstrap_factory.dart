import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/analytics/current_screen_tracker.dart';
import 'package:construculator/libraries/analytics/data/repositories/no_op_analytics_repository.dart';
import 'package:construculator/libraries/analytics/domain/repositories/analytics_repository.dart';
import 'package:construculator/libraries/analytics/domain/repositories/feature_flag_repository.dart';
import 'package:construculator/libraries/analytics/testing/fake_feature_flag_repository.dart';
import 'package:construculator/libraries/app_lifecycle/testing/fake_app_lifecycle_wrapper.dart';
import 'package:construculator/libraries/app_links/testing/fake_app_links_wrapper.dart';
import 'package:construculator/libraries/config/interfaces/config.dart';
import 'package:construculator/libraries/config/interfaces/env_loader.dart';
import 'package:construculator/libraries/config/testing/fake_app_config.dart';
import 'package:construculator/libraries/config/testing/fake_env_loader.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/session/interfaces/session_service.dart';
import 'package:construculator/libraries/session/testing/fake_session_service.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/interfaces/owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_owner_record_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:powersync/powersync.dart';

/// Factory for creating test AppBootstrap instances with fake dependencies.
///
/// Provides convenient methods to create AppBootstrap with sensible test
/// defaults, reducing boilerplate in test setup.
class FakeAppBootstrapFactory {
  /// Creates an AppBootstrap with fake dependencies for testing.
  ///
  /// All parameters are optional:
  /// - [supabaseWrapper]: Provide a specific FakeSupabaseWrapper to control
  ///   database state and assertions
  /// - [config]: Provide custom app configuration for the test
  /// - [envLoader]: Provide custom environment loading behavior
  /// - [analyticsRepository]: Provide a specific AnalyticsRepository; defaults
  ///   to the production no-op
  /// - [powerSyncDatabase]: Provide a specific fake database to assert against
  ///   sync lifecycle calls
  /// - [featureFlagRepository]: Provide a specific FeatureFlagRepository
  ///   (e.g. FakeFeatureFlagRepository with overrides) to control flag state
  /// - [appLifecycleWrapper]: Provide a specific fake to move the app between
  ///   foreground and background
  /// - [appLinksWrapper]: Provide a specific fake to open links on the app
  /// - [sessionService]: Provide a specific SessionService; defaults to
  ///   FakeSessionService, which adds no per-user objects
  /// - [deviceSpaceStorage]: Provide a specific DeviceSpaceStorageService;
  ///   defaults to FakeDeviceSpaceStorageService, so no test reads the platform
  ///   preferences
  /// - [appVersion]: Provide a distinctive version to assert where it ends up
  ///
  /// When parameters are omitted, sensible test defaults are provided.
  ///
  /// Example:
  /// ```dart
  /// // Basic usage with all defaults
  /// final bootstrap = FakeAppBootstrapFactory.create();
  ///
  /// // With custom clock for time-dependent tests
  /// final fakeClock = FakeClockImpl(DateTime(2025, 1, 1));
  /// final bootstrap = FakeAppBootstrapFactory.create(
  ///   supabaseWrapper: FakeSupabaseWrapper(clock: fakeClock),
  /// );
  /// ```
  static AppBootstrap create({
    FakeSupabaseWrapper? supabaseWrapper,
    Config? config,
    EnvLoader? envLoader,
    AnalyticsRepository? analyticsRepository,
    PowerSyncDatabase? powerSyncDatabase,
    FeatureFlagRepository? featureFlagRepository,
    FakeAppLifecycleWrapper? appLifecycleWrapper,
    FakeAppLinksWrapper? appLinksWrapper,
    SessionService? sessionService,
    OwnerRecordStorageService? ownerRecordStorage,
    DeviceSpaceStorageService? deviceSpaceStorage,
    String appVersion = '1.0.0',
  }) {
    return AppBootstrap(
      supabaseWrapper:
          supabaseWrapper ?? FakeSupabaseWrapper(clock: FakeClockImpl()),
      config: config ?? FakeAppConfig(),
      envLoader: envLoader ?? FakeEnvLoader(),
      sentryWrapper: FakeSentryWrapper(),
      analyticsRepository:
          analyticsRepository ?? const NoOpAnalyticsRepository(),
      powerSyncDatabase: powerSyncDatabase ?? FakePowerSyncDatabase(),
      featureFlagRepository:
          featureFlagRepository ?? FakeFeatureFlagRepository(),
      // ignore: no_direct_instantiation, reason: part of the bootstrap, which is built before the modules
      currentScreenTracker: CurrentScreenTracker(),
      appLifecycleWrapper: appLifecycleWrapper ?? FakeAppLifecycleWrapper(),
      appLinksWrapper: appLinksWrapper ?? FakeAppLinksWrapper(),
      appVersion: appVersion,
      sessionService: sessionService ?? FakeSessionService(),
      ownerRecordStorage: ownerRecordStorage ?? FakeOwnerRecordStorageService(),
      deviceSpaceStorage: deviceSpaceStorage ?? FakeDeviceSpaceStorageService(),
    );
  }
}
