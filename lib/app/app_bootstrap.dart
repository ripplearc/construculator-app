// coverage:ignore-file
import 'package:construculator/libraries/analytics/current_screen_tracker.dart';
import 'package:construculator/libraries/analytics/domain/repositories/analytics_repository.dart';
import 'package:construculator/libraries/analytics/domain/repositories/feature_flag_repository.dart';
import 'package:construculator/libraries/app_lifecycle/interfaces/app_lifecycle_wrapper.dart';
import 'package:construculator/libraries/app_links/interfaces/app_links_wrapper.dart';
import 'package:construculator/libraries/config/interfaces/config.dart';
import 'package:construculator/libraries/config/interfaces/env_loader.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/session/interfaces/session_service.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/interfaces/owner_record_storage_service.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:powersync/powersync.dart';

/// The application requires that certain services—such as the Supabase client—are fully
/// initialized before the [AppModule] is loaded. This is critical for features like
/// route guards and other components that depend on ready-to-use services.
///
/// ---
///
/// ### ❗ Why initialization can't happen inside the AppModule
///
/// While the `binds` method in a `Modular` module **can be marked as `async`**, this does **not**
/// cause Modular to `await` its completion. `Modular` expects `binds()` to be synchronous, and
/// will invoke it without waiting. This means:
///
/// - Any asynchronous initialization inside `binds()` or the module constructor will **not complete**
///   before routes are evaluated.
/// - Dependencies like the Supabase client—which may require reading environment variables,
///   setting up secure connections, or awaiting tokens—will still be initializing when Modular
///   begins handling routes or guards.
/// - This leads to race conditions, broken services, or route guards failing due to uninitialized state.
///
/// ---
///
/// ### ✅ The Solution: External Initialization
///
/// All async initialization must be done *outside* the module, typically in `main()` before calling `runApp()`.
/// Once initialized, these services are passed into the module using a dedicated wrapper class
/// named [AppBootstrap].
///
/// ---
///
/// ### Dependencies:
/// - [Config] — Manages environment selection and config loading
/// - [EnvLoader] — Loads `.env` or secret configuration
/// - [SupabaseWrapper] — Initializes and exposes the Supabase client
/// - [SentryWrapper] — Initializes error tracking and user context
///
/// These are grouped into [AppBootstrap] and passed to the [AppModule].
///
/// ---
///
/// ### Example usage:
/// ```dart
/// final env = _getEnvironmentFromString(envName);
///
/// final envLoader = EnvLoaderImpl();
/// final config = AppConfigImpl(envLoader: envLoader);
/// await config.initialize(env);
///
/// final sentryWrapper = SentryWrapperImpl(
///   envLoader: envLoader,
///   config: config,
///   sentrySdk: SentrySdkImpl(),
/// );
///
/// // Start Sentry first so a failure while the other services start is reported
/// await sentryWrapper.initialize(() async {
///   final supabaseWrapper = SupabaseWrapperImpl(
///     envLoader: envLoader,
///     secureStorage: SecureStorageWrapperImpl(),
///     sentryWrapper: sentryWrapper,
///     deviceSpaceStorage: SharedPrefDeviceSpaceService(
///       preferences: PrefixedPreferences(
///         prefix: SharedPrefDeviceSpaceService.keyPrefix,
///       ),
///     ),
///   );
///   await supabaseWrapper.initialize();
///
///   final bootstrap = AppBootstrap(
///     config: config,
///     envLoader: envLoader,
///     supabaseWrapper: supabaseWrapper,
///     sentryWrapper: sentryWrapper,
///   );
///
///   runApp(
///     ModularApp(
///       module: AppModule(bootstrap),
///       child: const AppWidget(),
///     ),
///   );
/// });
/// ```
///
/// ---
///
/// This guarantees all critical services are ready before any routing or dependency injection logic takes place.
class AppBootstrap {
  /// The environment loader, required by [Config] for initialization.
  final EnvLoader envLoader;

  /// The app config, required by supabase wrapper for initialization.
  final Config config;

  /// The Supabase wrapper, must be fully initialized before passing to the app module.
  /// Used for authentication, database operations, and real-time subscriptions.
  final SupabaseWrapper supabaseWrapper;

  /// The Sentry wrapper, must be created before app initialization.
  /// Wraps app execution to capture errors, tracks user context, and logs breadcrumbs.
  /// Its [initialize] method must be called with the app runner to enable error tracking.
  final SentryWrapper sentryWrapper;

  /// The analytics repository, resolved to either the real PostHog-backed
  /// implementation or `NoOpAnalyticsRepository` based on `ANALYTICS_ENABLED`.
  /// Must be fully initialized (if real) before passing to the app module.
  final AnalyticsRepository analyticsRepository;

  /// The opened local PowerSync database.
  ///
  /// Opened during bootstrap because resolving its on-device path is
  /// asynchronous and must complete before the module graph is built. It is
  /// usable offline immediately; syncing starts once `PowerSyncManager`
  /// connects after authentication.
  final PowerSyncDatabase powerSyncDatabase;

  /// The feature flag repository, resolved to either the real PostHog-backed
  /// implementation or `NoOpFeatureFlagRepository` based on
  /// `ANALYTICS_ENABLED`. Must be fully initialized (if real) before passing
  /// to the app module.
  final FeatureFlagRepository featureFlagRepository;

  /// Shared holder of the currently active screen's template name.
  ///
  /// Must be passed to both `AnalyticsRepositoryImpl` (which reads it to
  /// enrich every tracked event) and `AnalyticsNavigatorObserver` (which
  /// writes it on every navigation) — the same instance to both.
  final CurrentScreenTracker currentScreenTracker;

  /// Whether the app is in the foreground. Created after the Flutter binding,
  /// it lets time-limited work pause while the app is in the background.
  final AppLifecycleWrapper appLifecycleWrapper;

  /// The links the operating system opens the app with. By convention only
  /// the sign-in link handler listens to it.
  final AppLinksWrapper appLinksWrapper;

  /// The app's version name, resolved once from `package_info_plus` because
  /// reading it is asynchronous and it never changes at runtime.
  final String appVersion;

  /// Adds and removes the objects that belong to the signed-in user. One
  /// instance for the whole run, so every holder agrees on whether a session
  /// is active.
  final SessionService sessionService;

  /// Where the owner record is kept, or null to use the file in the app's own
  /// storage.
  final OwnerRecordStorageService? ownerRecordStorage;

  /// Where the settings kept on the device are saved, or null to use the
  /// platform preferences.
  final DeviceSpaceStorageService? deviceSpaceStorage;

  AppBootstrap({
    required this.envLoader,
    required this.config,
    required this.supabaseWrapper,
    required this.sentryWrapper,
    required this.analyticsRepository,
    required this.powerSyncDatabase,
    required this.featureFlagRepository,
    required this.currentScreenTracker,
    required this.appLifecycleWrapper,
    required this.appLinksWrapper,
    required this.appVersion,
    required this.sessionService,
    this.ownerRecordStorage,
    this.deviceSpaceStorage,
  });
}
