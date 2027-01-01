import 'dart:async';

import 'package:construculator/libraries/auth/check/blocked_sign_out.dart';
import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/sign_in_check.dart';
import 'package:construculator/libraries/auth/check/sign_out_handler.dart';
import 'package:construculator/libraries/auth/check/testing/fake_check_finished_state.dart';
import 'package:construculator/libraries/auth/check/testing/fake_sign_in_screen_navigator.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_manager.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_notifier.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_manager.dart';
import 'package:construculator/libraries/powersync/testing/fake_synced_data_service.dart';
import 'package:construculator/libraries/session/testing/fake_session_service.dart';
import 'package:construculator/libraries/storage/interfaces/owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/local_data_delete_service.dart';
import 'package:construculator/libraries/storage/models/owner_record.dart';
import 'package:construculator/libraries/storage/testing/fake_owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../../../utils/sign_out_counts_test_helpers.dart';

class _HangingLogoutAuthManager extends FakeAuthManager {
  _HangingLogoutAuthManager({
    required super.authNotifier,
    required super.authRepository,
    required super.wrapper,
    required super.clock,
  });

  @override
  Future<AuthResult<void>> logout() {
    logoutAttempts.add(null);
    return Completer<AuthResult<void>>().future;
  }
}

void main() {
  late FakeCheckFinishedState state;
  late FakeOwnerRecordStorageService ownerRecords;
  late FakeSyncedDataService syncedData;
  late FakeSupabaseWrapper wrapper;
  late FakeAuthManager authManager;
  late AuthEventQueue queue;
  late BlockedSignOut blockedSignOut;
  late SignOutHandler signOutHandler;
  const arrival = PendingDelete.arrivalOf('user-a');
  const logoutTimeout = Duration(seconds: 30);

  setUp(() {
    state = FakeCheckFinishedState();
    ownerRecords = FakeOwnerRecordStorageService();
    syncedData = FakeSyncedDataService();
    wrapper = FakeSupabaseWrapper(clock: FakeClockImpl());
    final clock = FakeClockImpl();
    authManager = FakeAuthManager(
      authNotifier: FakeAuthNotifier(),
      authRepository: FakeAuthRepository(clock: clock),
      wrapper: wrapper,
      clock: clock,
    );
    // ignore: no_direct_instantiation, reason: the real delete routine runs on fakes
    final deleteService = LocalDataDeleteService(
      ownerRecords: ownerRecords,
      database: FakePowerSyncDatabaseWrapper(),
      syncedData: syncedData,
      userSpace: FakeStorageService(),
      counts: buildSignOutCountsService(),
      registrations: const [],
    );
    // ignore: no_direct_instantiation, reason: the handler uses the real check to stop syncing
    final check = SignInCheck(
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      sessionService: FakeSessionService(),
      powerSync: FakePowerSyncManager(),
      wrapper: wrapper,
      resetIdentity: () async {},
    );
    // ignore: no_direct_instantiation, reason: the real handler runs on fakes
    signOutHandler = SignOutHandler(
      signInCheck: check,
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      signInScreen: FakeSignInScreenNavigator(),
      clock: clock,
      clearIdentity: () async {},
      routerTimeout: const Duration(milliseconds: 20),
    );
    // ignore: no_direct_instantiation, reason: the queue is built from its settings
    queue = AuthEventQueue(
      actionTimeout: const Duration(milliseconds: 100),
      onUnstoppedRun: state.requireRestart,
    );
    // ignore: no_direct_instantiation, reason: the class under test runs on fakes
    blockedSignOut = BlockedSignOut(
      authManager: authManager,
      queue: queue,
      state: state,
      signOutHandler: signOutHandler,
      wrapper: wrapper,
      logoutTimeout: logoutTimeout,
    );
  });

  tearDown(() => state.dispose());

  void blockDuringSignIn() {
    ownerRecords.seed(OwnerRecord(userId: 'user-old', pendingDelete: arrival));
    state.emit(const Blocked('user-a'));
  }

  group('BlockedSignOut', () {
    test('does nothing unless the state is blocked', () async {
      state.emit(const FinishedFor('user-a'));

      final signedOut = await blockedSignOut.signOut();

      expect(signedOut, isFalse);
      expect(authManager.logoutAttempts, isEmpty);
    });

    test(
      'logs out, deletes once more and finishes with nobody signed in',
      () async {
        blockDuringSignIn();

        final signedOut = await blockedSignOut.signOut();

        expect(signedOut, isTrue);
        expect(authManager.logoutAttempts, hasLength(1));
        expect(syncedData.deleteCallCount, 1);
        expect(state.value, const FinishedNobodySignedIn());
      },
    );

    test('deletes even when the owner record has no delete flag', () async {
      ownerRecords.seed(OwnerRecord(userId: 'user-a'));
      state.emit(const Blocked('user-a'));

      await blockedSignOut.signOut();

      expect(syncedData.deleteCallCount, 1);
    });

    test('removes the owner record when the delete finishes', () async {
      blockDuringSignIn();

      await blockedSignOut.signOut();

      expect(await ownerRecords.read(), isA<OwnerRecordAbsent>());
    });

    test('leaves the arrival flag set when the delete fails again', () async {
      blockDuringSignIn();
      syncedData.shouldThrowOnDelete = true;

      final signedOut = await blockedSignOut.signOut();

      final record = (await ownerRecords.read() as OwnerRecordFound).record;
      expect(record.pendingDelete, arrival);
      expect(signedOut, isTrue);
      expect(state.value, const FinishedNobodySignedIn());
    });

    test('stays blocked and deletes nothing when the logout fails and a '
        'session is still current', () async {
      blockDuringSignIn();
      wrapper.setCurrentUser(
        FakeUser(id: 'user-a', email: 'a@example.com', createdAt: '2026-11-01'),
      );
      authManager.setAuthResponse(
        succeed: false,
        errorType: AuthErrorType.serverError,
      );

      final signedOut = await blockedSignOut.signOut();

      expect(signedOut, isFalse);
      expect(syncedData.deleteCallCount, 0);
      expect(state.value, const Blocked('user-a'));
    });

    test('counts a logout that failed with no session left as signed out, '
        'for example offline', () async {
      blockDuringSignIn();
      authManager.setAuthResponse(
        succeed: false,
        errorType: AuthErrorType.connectionError,
      );

      final signedOut = await blockedSignOut.signOut();

      expect(signedOut, isTrue);
      expect(syncedData.deleteCallCount, 1);
      expect(state.value, const FinishedNobodySignedIn());
    });

    test('logs out a second time after a failed logout with no session '
        'left', () async {
      blockDuringSignIn();
      authManager.setAuthResponse(
        succeed: false,
        errorType: AuthErrorType.connectionError,
      );

      await blockedSignOut.signOut();

      expect(authManager.logoutAttempts, hasLength(2));
    });

    test(
      'logs out only once when it failed and a session is still current',
      () async {
        blockDuringSignIn();
        wrapper.setCurrentUser(
          FakeUser(
            id: 'user-a',
            email: 'a@example.com',
            createdAt: '2026-11-01',
          ),
        );
        authManager.setAuthResponse(
          succeed: false,
          errorType: AuthErrorType.serverError,
        );

        await blockedSignOut.signOut();

        expect(authManager.logoutAttempts, hasLength(1));
      },
    );

    test('logs out only once when the first logout worked', () async {
      blockDuringSignIn();

      await blockedSignOut.signOut();

      expect(authManager.logoutAttempts, hasLength(1));
    });

    test(
      'stays blocked for the user when a session is still current',
      () async {
        blockDuringSignIn();
        wrapper.setCurrentUser(
          FakeUser(
            id: 'user-a',
            email: 'a@example.com',
            createdAt: '2026-11-01',
          ),
        );

        await blockedSignOut.signOut();

        expect(state.value, const Blocked('user-a'));
      },
    );

    test('deletes once more when the logout succeeded, even though a session '
        'is still current', () async {
      blockDuringSignIn();
      wrapper.setCurrentUser(
        FakeUser(id: 'user-a', email: 'a@example.com', createdAt: '2026-11-01'),
      );

      final signedOut = await blockedSignOut.signOut();

      expect(signedOut, isTrue);
      expect(syncedData.deleteCallCount, 1);
    });

    test('deletes nothing when the state changed while the sign-out waited '
        'in the queue', () async {
      blockDuringSignIn();
      final earlierItem = Completer<void>();
      final earlierItemDone = queue.enqueueWithoutEvent(
        item: (_) => earlierItem.future,
        settle: (_) async {},
      );

      final signingOut = blockedSignOut.signOut();
      state.emit(const FinishedFor('user-a'));
      earlierItem.complete();
      await earlierItemDone;
      await signingOut;

      expect(syncedData.deleteCallCount, 0);
      expect(state.value, const FinishedFor('user-a'));
    });

    test('returns false after the limit when the logout never finishes and a '
        'session is still current', () {
      blockDuringSignIn();
      wrapper.setCurrentUser(
        FakeUser(id: 'user-a', email: 'a@example.com', createdAt: '2026-11-01'),
      );
      // ignore: no_direct_instantiation, reason: fake of this test whose logout never finishes, which no module makes
      final hangingLogout = _HangingLogoutAuthManager(
        authNotifier: FakeAuthNotifier(),
        authRepository: FakeAuthRepository(clock: FakeClockImpl()),
        wrapper: wrapper,
        clock: FakeClockImpl(),
      );
      // ignore: no_direct_instantiation, reason: the class under test runs on fakes
      final hangingSignOut = BlockedSignOut(
        authManager: hangingLogout,
        queue: queue,
        state: state,
        signOutHandler: signOutHandler,
        wrapper: wrapper,
        logoutTimeout: logoutTimeout,
      );

      fakeAsync((async) {
        bool? signedOut;
        hangingSignOut.signOut().then((value) => signedOut = value);

        async.elapse(logoutTimeout - const Duration(seconds: 1));
        expect(signedOut, isNull);
        async.elapse(const Duration(seconds: 1));

        expect(signedOut, isFalse);
        expect(hangingLogout.logoutAttempts, hasLength(1));
        expect(syncedData.deleteCallCount, 0);
        expect(state.value, const Blocked('user-a'));
      });
    });

    test('finishes with nobody signed in when the delete hangs', () async {
      blockDuringSignIn();
      syncedData.deleteGate = Completer<void>();

      final signedOut = await blockedSignOut.signOut();
      syncedData.deleteGate!.complete();

      expect(signedOut, isTrue);
      expect(state.value, const FinishedNobodySignedIn());
    });
  });
}
