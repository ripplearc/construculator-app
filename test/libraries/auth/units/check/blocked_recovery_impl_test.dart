import 'package:construculator/app/per_user_registrations.dart';
import 'package:construculator/libraries/auth/check/blocked_recovery_impl.dart';
import 'package:construculator/libraries/auth/check/blocked_retry.dart';
import 'package:construculator/libraries/auth/check/blocked_sign_out.dart';
import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/erase_all_data.dart';
import 'package:construculator/libraries/auth/check/kept_data_limit_service.dart';
import 'package:construculator/libraries/auth/check/retry_attempts.dart';
import 'package:construculator/libraries/auth/check/sign_in_check.dart';
import 'package:construculator/libraries/auth/check/sign_out_handler.dart';
import 'package:construculator/libraries/auth/check/sign_out_intent.dart';
import 'package:construculator/libraries/auth/check/start_up_recovery.dart';
import 'package:construculator/libraries/auth/check/testing/fake_check_finished_state.dart';
import 'package:construculator/libraries/auth/check/testing/fake_sign_in_screen_navigator.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_manager.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_notifier.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_manager.dart';
import 'package:construculator/libraries/powersync/testing/fake_synced_data_service.dart';
import 'package:construculator/libraries/session/session_service_impl.dart';
import 'package:construculator/libraries/storage/local_data_delete_service.dart';
import 'package:construculator/libraries/storage/models/owner_record.dart';
import 'package:construculator/libraries/storage/testing/fake_app_files_eraser.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../../../utils/sign_out_counts_test_helpers.dart';

void main() {
  late FakeCheckFinishedState state;
  late FakePowerSyncManager powerSync;
  late FakeAppFilesEraser appFiles;
  late FakeSupabaseWrapper wrapper;
  late FakeAuthManager authManager;
  late BlockedRecoveryImpl recovery;

  setUp(() {
    state = FakeCheckFinishedState();
    // ignore: no_direct_instantiation, reason: the real counter runs on a fake device space
    final attempts = RetryAttempts(
      deviceSpace: FakeDeviceSpaceStorageService(),
    );
    powerSync = FakePowerSyncManager();
    appFiles = FakeAppFilesEraser();
    final ownerRecords = FakeOwnerRecordStorageService()
      ..seed(OwnerRecord(userId: 'user-old', pendingDelete: null));
    wrapper = FakeSupabaseWrapper(clock: FakeClockImpl());
    final clock = FakeClockImpl();
    authManager = FakeAuthManager(
      authNotifier: FakeAuthNotifier(),
      authRepository: FakeAuthRepository(clock: clock),
      wrapper: wrapper,
      clock: clock,
    );
    // ignore: no_direct_instantiation, reason: the real queue is built from its settings
    final queue = AuthEventQueue(
      actionTimeout: const Duration(milliseconds: 100),
      onUnstoppedRun: state.requireRestart,
    );
    // ignore: no_direct_instantiation, reason: the real delete routine runs on fakes
    final deleteService = LocalDataDeleteService(
      ownerRecords: ownerRecords,
      database: FakePowerSyncDatabaseWrapper(),
      syncedData: FakeSyncedDataService(),
      userSpace: FakeStorageService(),
      counts: buildSignOutCountsService(),
      registrations: const [],
    );
    // ignore: no_direct_instantiation, reason: the real session runs the check
    final sessionService = SessionServiceImpl(
      registrations: perUserRegistrations,
    );
    addTearDown(sessionService.endSession);
    // ignore: no_direct_instantiation, reason: the real check runs on fakes
    final signInCheck = SignInCheck(
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      sessionService: sessionService,
      powerSync: powerSync,
      wrapper: wrapper,
      resetIdentity: () async {},
    );
    // ignore: no_direct_instantiation, reason: the real handler runs on fakes
    final signOutHandler = SignOutHandler(
      signInCheck: signInCheck,
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      clearIdentity: () async {},
      signInScreen: FakeSignInScreenNavigator(),
      clock: clock,
      routerTimeout: const Duration(milliseconds: 20),
    );
    // ignore: no_direct_instantiation, reason: the real recovery runs on fakes
    final startUp = StartUpRecovery(
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      wrapper: wrapper,
      signOutHandler: signOutHandler,
      // ignore: no_direct_instantiation, reason: the real intent holder is a plain object
      signOutIntent: PendingSignOutIntent(),
      clock: clock,
      // ignore: no_direct_instantiation, reason: the kept-data limit runs on a fake device space
      keptDataLimit: KeptDataLimitService(
        deviceSpace: FakeDeviceSpaceStorageService(),
        clock: clock,
        days: 30,
      ),
    );
    // ignore: no_direct_instantiation, reason: the class under test runs on fakes
    recovery = BlockedRecoveryImpl(
      // ignore: no_direct_instantiation, reason: the real retry runs on fakes
      retry: BlockedRetry(
        queue: queue,
        state: state,
        ownerRecords: ownerRecords,
        recovery: startUp,
        signInCheck: signInCheck,
        wrapper: wrapper,
        // ignore: no_direct_instantiation, reason: the real counter runs on a fake
        attempts: attempts,
      ),
      // ignore: no_direct_instantiation, reason: the real sign-out runs on fakes
      signOut: BlockedSignOut(
        authManager: authManager,
        queue: queue,
        state: state,
        signOutHandler: signOutHandler,
        wrapper: wrapper,
        logoutTimeout: const Duration(seconds: 30),
      ),
      // ignore: no_direct_instantiation, reason: the real erase runs on fakes
      eraseAllData: EraseAllData(
        queue: queue,
        state: state,
        powerSync: powerSync,
        appFiles: appFiles,
        userSpace: FakeStorageService(),
        ownerRecords: ownerRecords,
        attempts: attempts,
      ),
    );
  });

  tearDown(() => state.dispose());

  group('BlockedRecoveryImpl', () {
    test('offers no Erase before a retry failed', () async {
      state.emit(const Blocked('user-a'));

      expect(await recovery.shouldOfferErase(), isFalse);
    });

    test('retries through the retry class', () async {
      state.emit(const Blocked(null));

      await recovery.retry();

      expect(state.value, const FinishedNobodySignedIn());
    });

    test('signs out through the sign-out class', () async {
      state.emit(const Blocked('user-a'));

      final signedOut = await recovery.signOut();

      expect(signedOut, isTrue);
      expect(authManager.logoutAttempts, hasLength(1));
    });

    test('erases through the erase class', () async {
      state.emit(const Blocked('user-a'));

      await recovery.erase();

      expect(state.value, const RestartRequired());
      expect(appFiles.eraseCallCount, 1);
    });

    test('a retry queued behind an erase does nothing', () async {
      wrapper.setCurrentUser(
        FakeUser(
          id: 'user-a',
          email: 'user-a@example.com',
          createdAt: '2026-11-01',
        ),
      );
      state.emit(const Blocked('user-a'));

      await Future.wait([recovery.erase(), recovery.retry()]);

      expect(powerSync.connectCallCount, 0);
      expect(state.value, const RestartRequired());
    });

    test(
      'a sign-out queued behind an erase leaves the restart required',
      () async {
        state.emit(const Blocked('user-a'));

        await Future.wait([recovery.erase(), recovery.signOut()]);

        expect(state.value, const RestartRequired());
      },
    );
  });
}
