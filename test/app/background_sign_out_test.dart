import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/app/per_user_registrations.dart';
import 'package:construculator/features/dashboard/dashboard_module.dart';
import 'package:construculator/features/dashboard/presentation/bloc/project_dropdown_bloc/project_dropdown_bloc.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/project/project_module.dart';
import 'package:construculator/libraries/auth/auth_library_module.dart';
import 'package:construculator/libraries/auth/check/auth_event_service.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/kept_data_limit_service.dart';
import 'package:construculator/libraries/auth/check/sign_in_check.dart';
import 'package:construculator/libraries/auth/check/sign_out_handler.dart';
import 'package:construculator/libraries/auth/check/sign_out_intent.dart';
import 'package:construculator/libraries/auth/check/start_up_recovery.dart';
import 'package:construculator/libraries/auth/check/testing/fake_sign_in_screen_navigator.dart';
import 'package:construculator/libraries/auth/data/models/auth_state.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_manager.dart';
import 'package:construculator/libraries/powersync/testing/fake_synced_data_service.dart';
import 'package:construculator/libraries/project/domain/repositories/project_repository.dart';
import 'package:construculator/libraries/session/interfaces/session_service.dart';
import 'package:construculator/libraries/session/session_service_impl.dart';
import 'package:construculator/libraries/storage/local_data_delete_service.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase_flutter;

import '../utils/fake_app_bootstrap_factory.dart';
import '../utils/sign_out_counts_test_helpers.dart';

class _TestModule extends Module {
  final AppBootstrap bootstrap;
  _TestModule(this.bootstrap);

  @override
  List<Module> get imports => [
    AuthLibraryModule(bootstrap),
    DashboardModule(bootstrap),
    ProjectModule(bootstrap),
    EstimationModule(bootstrap),
  ];
}

void main() {
  late FakeSupabaseWrapper supabase;
  late AuthManager authManager;
  late SessionService sessionService;
  late AuthNotifier authNotifier;
  late AuthEventService authEventService;
  late SignInCheck signInCheck;

  FakeUser user(String id) =>
      FakeUser(id: id, email: '$id@example.com', createdAt: '2026-11-01');

  Future<void> signIn(String id) async {
    final signedIn = expectLater(
      authNotifier.onAuthStateChanged,
      emits(predicate<AuthState>((s) => s.status == AuthStatus.authenticated)),
    );
    supabase.setCurrentUser(user(id));
    await signedIn;
  }

  late FakeSignInScreenNavigator signInScreen;

  Future<void> signOutInTheBackground() async {
    final signedOut = expectLater(
      authNotifier.onAuthStateChanged,
      emits(
        predicate<AuthState>((s) => s.status == AuthStatus.unauthenticated),
      ),
    );
    supabase.endSessionBecause(supabase_flutter.SignOutReason.sessionExpired);
    await signedOut;
    await authEventService.idle;
  }

  // One Modular.init for the file: modular_core keeps an imported module's
  // injector across Modular.destroy, so a fresh setup per test would leave
  // the auth manager listening to the first test's Supabase.
  setUpAll(() {
    // ignore: no_direct_instantiation, reason: the fake records what the handler shows
    signInScreen = FakeSignInScreenNavigator();
    // ignore: no_direct_instantiation
    sessionService = SessionServiceImpl(registrations: perUserRegistrations);
    final bootstrap = FakeAppBootstrapFactory.create(
      sessionService: sessionService,
    );
    supabase = bootstrap.supabaseWrapper as FakeSupabaseWrapper;
    Modular.init(_TestModule(bootstrap));
    final ownerRecords = FakeOwnerRecordStorageService();
    final powerSync = FakePowerSyncManager();
    // ignore: no_direct_instantiation, reason: the real delete routine runs on fakes
    final deleteService = LocalDataDeleteService(
      ownerRecords: ownerRecords,
      database: FakePowerSyncDatabaseWrapper(),
      syncedData: FakeSyncedDataService(),
      userSpace: FakeStorageService(),
      counts: buildSignOutCountsService(),
      registrations: const [],
    );
    // ignore: no_direct_instantiation, reason: the check under test runs on fakes and the real session
    signInCheck = SignInCheck(
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      sessionService: sessionService,
      powerSync: powerSync,
      wrapper: supabase,
      resetIdentity: () async {},
    );
    // ignore: no_direct_instantiation, reason: the handler under test is built from its fakes
    final signOutHandler = SignOutHandler(
      signInCheck: signInCheck,
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      clearIdentity: () async {},
      signInScreen: signInScreen,
      clock: FakeClockImpl(),
      routerTimeout: const Duration(seconds: 1),
    );
    // ignore: no_direct_instantiation, reason: the intent of the sign-out the app starts is shared state
    final signOutIntent = PendingSignOutIntent();
    // ignore: no_direct_instantiation, reason: recovery runs on fakes with the real delete routine
    final recovery = StartUpRecovery(
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      wrapper: supabase,
      signOutHandler: signOutHandler,
      signOutIntent: signOutIntent,
      clock: FakeClockImpl(),
      // ignore: no_direct_instantiation, reason: the kept-data limit runs on the fake device space
      keptDataLimit: KeptDataLimitService(
        deviceSpace: FakeDeviceSpaceStorageService(),
        clock: FakeClockImpl(),
        days: 30,
      ),
    );
    // ignore: no_direct_instantiation, reason: the service under test is built from its fakes and the real session
    authEventService = AuthEventService(
      wrapper: supabase,
      // ignore: no_direct_instantiation, reason: the queue is built from its settings
      queue: AuthEventQueue(
        actionTimeout: const Duration(seconds: 5),
        onUnstoppedRun: () {},
      ),
      state: Modular.get<CheckFinishedState>(),
      signInCheck: signInCheck,
      signOutHandler: signOutHandler,
      signOutIntent: signOutIntent,
      recovery: recovery,
    );
    authNotifier = Modular.get<AuthNotifier>();
    authManager = Modular.get<AuthManager>();
  });

  tearDownAll(() {
    authEventService.dispose();
    Modular.destroy();
  });

  tearDown(() {
    sessionService.endSession();
    supabase.setCurrentUser(null);
  });

  group('a session that Supabase ends in the background', () {
    test('keeps the per-user objects while the sign-in screen shows, then '
        'removes them', () async {
      await signIn('user-1');
      final dropdown = Modular.get<ProjectDropdownBloc>();
      var wasOpenWhileShowing = false;
      signInScreen.onShow = () => wasOpenWhileShowing = !dropdown.isClosed;

      await signOutInTheBackground();

      expect(signInScreen.showCount, 1);
      expect(wasOpenWhileShowing, isTrue);
      expect(dropdown.isClosed, isTrue);
      expect(Modular.tryGet<ProjectRepository>(), isNull);
    });

    test('gives a different user who signs in next new objects', () async {
      await signIn('user-1');
      final firstDropdown = Modular.get<ProjectDropdownBloc>();
      await signOutInTheBackground();

      await signIn('user-2');

      expect(firstDropdown.isClosed, isTrue);
      expect(Modular.get<ProjectDropdownBloc>(), isNot(same(firstDropdown)));
    });
  });

  group('a logout the user asked for', () {
    test('removes the per-user objects', () async {
      await signIn('user-1');
      final dropdown = Modular.get<ProjectDropdownBloc>();

      await authManager.logout();
      await authEventService.idle;

      expect(dropdown.isClosed, isTrue);
      expect(Modular.tryGet<ProjectRepository>(), isNull);
    });
  });
}
