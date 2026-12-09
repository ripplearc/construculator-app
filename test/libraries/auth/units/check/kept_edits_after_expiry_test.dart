import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/auth/check/auth_event_service.dart';
import 'package:construculator/libraries/auth/check/check_finished_state_impl.dart';
import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/kept_data_limit_service.dart';
import 'package:construculator/libraries/auth/check/sign_in_check.dart';
import 'package:construculator/libraries/auth/check/sign_out_handler.dart';
import 'package:construculator/libraries/auth/check/sign_out_intent.dart';
import 'package:construculator/libraries/auth/check/start_up_recovery.dart';
import 'package:construculator/libraries/auth/check/testing/fake_sign_in_screen_navigator.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_manager.dart';
import 'package:construculator/libraries/powersync/powersync_module.dart';
import 'package:construculator/libraries/powersync/powersync_synced_data_service.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/session/testing/fake_session_service.dart';
import 'package:construculator/libraries/storage/local_data_delete_service.dart';
import 'package:construculator/libraries/storage/models/owner_record.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/sign_out_counts_test_helpers.dart';

/// The real sign-in check, sign-out handler, delete routine, PowerSync manager
/// and upload connector. Only the edges are faked: Supabase, the PowerSync
/// database and its wrapper, the router, the session service, the clock and
/// the owner record and user space storage.
void main() {
  final fakeSupabase = FakeSupabaseWrapper(clock: FakeClockImpl());
  final fakeDatabase = FakePowerSyncDatabase();
  final clock = FakeClockImpl();
  final bootstrap = FakeAppBootstrapFactory.create(
    supabaseWrapper: fakeSupabase,
    powerSyncDatabase: fakeDatabase,
  );
  late FakeOwnerRecordStorageService ownerRecords;
  late AuthEventService service;
  late CheckFinishedState state;
  late FakeCrudTransaction unsentEdit;

  FakeUser user(String id) => FakeUser(id: id, createdAt: '2026-01-01');

  Future<void> signIn(String id) async {
    final finished = expectLater(state.changes, emitsThrough(FinishedFor(id)));
    fakeSupabase.signInEvent = supabase.AuthChangeEvent.signedIn;
    fakeSupabase.setCurrentUser(user(id));
    await finished;
  }

  Future<void> expireSession() async {
    final finished = expectLater(
      state.changes,
      emitsThrough(const FinishedNobodySignedIn()),
    );
    fakeSupabase.endSessionBecause(supabase.SignOutReason.sessionExpired);
    await finished;
  }

  Future<void> uploadUnsentEdit() async {
    final connector = fakeDatabase.lastConnector!;
    await connector.uploadData(fakeDatabase);
  }

  setUpAll(() => Modular.init(_TestModule(bootstrap)));

  tearDownAll(() {
    Modular.destroy();
    fakeSupabase.dispose();
  });

  setUp(() async {
    Modular.dispose<PowerSyncManager>();
    fakeSupabase.reset();
    fakeDatabase.reset();
    state = Modular.get<CheckFinishedState>();
    // ignore: no_direct_instantiation, reason: the fake owner record store is the boundary
    ownerRecords = FakeOwnerRecordStorageService()
      ..seed(OwnerRecord(userId: 'user-a'));
    final manager = Modular.get<PowerSyncManager>();
    // ignore: no_direct_instantiation, reason: the real delete routine runs on fakes
    final deleteService = LocalDataDeleteService(
      ownerRecords: ownerRecords,
      database: FakePowerSyncDatabaseWrapper(),
      // ignore: no_direct_instantiation, reason: the real service over the real manager is under test
      syncedData: PowerSyncSyncedDataService(manager: manager),
      userSpace: FakeStorageService(),
      counts: buildSignOutCountsService(),
      registrations: const [],
    );
    // ignore: no_direct_instantiation, reason: the real check runs on fakes
    final check = SignInCheck(
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      sessionService: FakeSessionService(),
      powerSync: manager,
      wrapper: fakeSupabase,
      resetIdentity: () async {},
    );
    // ignore: no_direct_instantiation, reason: the handler under test is built from its real collaborators
    final signOutHandler = SignOutHandler(
      signInCheck: check,
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      clearIdentity: () async {},
      signInScreen: FakeSignInScreenNavigator(),
      clock: clock,
      routerTimeout: const Duration(seconds: 1),
    );
    // ignore: no_direct_instantiation, reason: the intent of the sign-out the app starts is shared state
    final signOutIntent = PendingSignOutIntent();
    // ignore: no_direct_instantiation, reason: the service under test is built from its real collaborators
    service = AuthEventService(
      wrapper: fakeSupabase,
      // ignore: no_direct_instantiation, reason: the queue is built from its settings
      queue: AuthEventQueue(
        actionTimeout: const Duration(seconds: 5),
        onUnstoppedRun: () {},
      ),
      state: state,
      signInCheck: check,
      signOutHandler: signOutHandler,
      signOutIntent: signOutIntent,
      // ignore: no_direct_instantiation, reason: recovery runs on fakes with the real delete routine
      recovery: StartUpRecovery(
        ownerRecords: ownerRecords,
        deleteService: deleteService,
        wrapper: fakeSupabase,
        signOutHandler: signOutHandler,
        signOutIntent: signOutIntent,
        clock: clock,
        // ignore: no_direct_instantiation, reason: the kept-data limit runs on the fake device space
        keptDataLimit: KeptDataLimitService(
          deviceSpace: FakeDeviceSpaceStorageService(),
          clock: clock,
          days: 30,
        ),
      ),
    );
    unsentEdit = FakeCrudTransaction([
      CrudEntry(1, UpdateType.put, 'projects', 'project-1', null, {
        'name': 'Written while signed in',
      }),
    ]);
    await signIn('user-a');
    fakeDatabase.setNextTransaction(unsentEdit);
  });

  tearDown(() {
    service.dispose();
    fakeSupabase.endSessionBecause(supabase.SignOutReason.userInitiated);
  });

  group('edits written before the session expired', () {
    test('stay on the phone when the session expires', () async {
      await expireSession();

      expect(fakeDatabase.disconnectAndClearCallCount, 0);
      expect(unsentEdit.isCompleted, isFalse);
      expect(ownerRecords.record!.userId, 'user-a');
      expect(ownerRecords.record!.signOutDate, clock.now().toUtc());
    });

    test('are not sent while nobody is signed in', () async {
      await expireSession();

      await expectLater(uploadUnsentEdit(), throwsA(isA<Exception>()));

      expect(fakeSupabase.getMethodCallsFor('upsert'), isEmpty);
      expect(unsentEdit.isCompleted, isFalse);
    });

    test('are sent when the same user signs in again', () async {
      await expireSession();

      await signIn('user-a');
      await uploadUnsentEdit();

      expect(fakeSupabase.getMethodCallsFor('upsert'), hasLength(1));
      expect(unsentEdit.isCompleted, isTrue);
    });

    test('are deleted and never sent when another user signs in', () async {
      await expireSession();

      await signIn('user-b');
      await uploadUnsentEdit();

      expect(fakeDatabase.disconnectAndClearCallCount, 1);
      expect(fakeSupabase.getMethodCallsFor('upsert'), isEmpty);
      expect(unsentEdit.isCompleted, isFalse);
      expect(ownerRecords.record, OwnerRecord(userId: 'user-b'));
    });
  });
}

class _TestModule extends Module {
  final AppBootstrap appBootstrap;
  _TestModule(this.appBootstrap);

  @override
  List<Module> get imports => [PowerSyncModule(appBootstrap)];

  @override
  void binds(Injector i) {
    // ignore: no_direct_instantiation, reason: the real state is what the connector reads
    i.addLazySingleton<CheckFinishedState>(CheckFinishedStateImpl.new);
    i.addLazySingleton<ActiveUserProvider>(() => i<CheckFinishedState>());
  }
}
