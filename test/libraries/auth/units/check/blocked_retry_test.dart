import 'dart:async';
import 'dart:convert';

import 'package:construculator/app/per_user_registrations.dart';
import 'package:construculator/libraries/auth/check/blocked_retry.dart';
import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/kept_data_limit_service.dart';
import 'package:construculator/libraries/auth/check/retry_attempts.dart';
import 'package:construculator/libraries/auth/check/sign_in_check.dart';
import 'package:construculator/libraries/auth/check/sign_out_handler.dart';
import 'package:construculator/libraries/auth/check/sign_out_intent.dart';
import 'package:construculator/libraries/auth/check/start_up_recovery.dart';
import 'package:construculator/libraries/auth/check/testing/fake_check_finished_state.dart';
import 'package:construculator/libraries/auth/check/testing/fake_sign_in_screen_navigator.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_manager.dart';
import 'package:construculator/libraries/powersync/testing/fake_synced_data_service.dart';
import 'package:construculator/libraries/session/session_service_impl.dart';
import 'package:construculator/libraries/storage/interfaces/owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/local_data_delete_service.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:construculator/libraries/storage/models/owner_record.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../../../utils/sign_out_counts_test_helpers.dart';

/// A [RetryAttempts] that tells a test when the last storage call of the settle
/// step has ended, so the test waits for it instead of for a number of turns.
class _SignalingRetryAttempts extends RetryAttempts {
  final failureRecorded = Completer<void>();
  final hungRunsForgotten = Completer<void>();

  _SignalingRetryAttempts({required super.deviceSpace});

  @override
  Future<void> recordFailure({
    required String? userId,
    required PendingDelete? flag,
  }) async {
    await super.recordFailure(userId: userId, flag: flag);
    if (!failureRecorded.isCompleted) failureRecorded.complete();
  }

  @override
  Future<void> forgetHungRuns() async {
    await super.forgetHungRuns();
    if (!hungRunsForgotten.isCompleted) hungRunsForgotten.complete();
  }
}

String _savedSessionOf(String userId) => json.encode({
  'access_token': 'fake-access-token-$userId',
  'token_type': 'bearer',
  'refresh_token': 'r-$userId',
  'user': {'id': userId},
});

void main() {
  late FakeCheckFinishedState state;
  late FakeOwnerRecordStorageService ownerRecords;
  late AuthEventQueue queue;
  late FakeSyncedDataService syncedData;
  late FakePowerSyncManager powerSync;
  late FakeSupabaseWrapper wrapper;
  late FakeDeviceSpaceStorageService deviceSpace;
  late SessionServiceImpl sessionService;
  late _SignalingRetryAttempts attempts;
  late BlockedRetry blockedRetry;
  const arrival = PendingDelete.arrivalOf('user-a');

  FakeUser user(String id) =>
      FakeUser(id: id, email: '$id@example.com', createdAt: '2026-11-01');

  setUp(() {
    state = FakeCheckFinishedState();
    ownerRecords = FakeOwnerRecordStorageService();
    syncedData = FakeSyncedDataService();
    powerSync = FakePowerSyncManager();
    wrapper = FakeSupabaseWrapper(clock: FakeClockImpl());
    deviceSpace = FakeDeviceSpaceStorageService();
    // ignore: no_direct_instantiation, reason: the real session runs the check
    sessionService = SessionServiceImpl(registrations: perUserRegistrations);
    // ignore: no_direct_instantiation, reason: the real delete routine runs on fakes
    final deleteService = LocalDataDeleteService(
      ownerRecords: ownerRecords,
      database: FakePowerSyncDatabaseWrapper(),
      syncedData: syncedData,
      userSpace: FakeStorageService(),
      counts: buildSignOutCountsService(),
      registrations: const [],
    );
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
      signInScreen: FakeSignInScreenNavigator(),
      clock: FakeClockImpl(),
      clearIdentity: () async {},
      routerTimeout: const Duration(milliseconds: 20),
    );
    // ignore: no_direct_instantiation, reason: the real recovery runs on fakes
    final recovery = StartUpRecovery(
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      wrapper: wrapper,
      signOutHandler: signOutHandler,
      // ignore: no_direct_instantiation, reason: the real intent holder is a plain object
      signOutIntent: PendingSignOutIntent(),
      clock: FakeClockImpl(),
      // ignore: no_direct_instantiation, reason: the kept-data limit runs on the fake device space
      keptDataLimit: KeptDataLimitService(
        deviceSpace: deviceSpace,
        clock: FakeClockImpl(),
        days: 30,
      ),
    );
    // ignore: no_direct_instantiation, reason: the real counter runs on a fake device space
    attempts = _SignalingRetryAttempts(deviceSpace: deviceSpace);
    // ignore: no_direct_instantiation, reason: the queue is built from its settings
    queue = AuthEventQueue(
      actionTimeout: const Duration(milliseconds: 100),
      onUnstoppedRun: state.requireRestart,
    );
    // ignore: no_direct_instantiation, reason: the class under test runs on fakes
    blockedRetry = BlockedRetry(
      queue: queue,
      state: state,
      ownerRecords: ownerRecords,
      recovery: recovery,
      signInCheck: signInCheck,
      wrapper: wrapper,
      attempts: attempts,
    );
  });

  tearDown(() {
    sessionService.endSession();
    state.dispose();
  });

  void blockDuringSignIn() {
    ownerRecords.seed(OwnerRecord(userId: 'user-old', pendingDelete: arrival));
    wrapper.setCurrentUser(user('user-a'));
    state.emit(const Blocked('user-a'));
  }

  group('BlockedRetry', () {
    test('does nothing unless the state is blocked', () async {
      state.emit(const FinishedFor('user-a'));

      await blockedRetry.retry();

      expect(state.value, const FinishedFor('user-a'));
      expect(powerSync.connectCallCount, 0);
    });

    test('does not wait for the queue when the state is not blocked', () async {
      state.emit(const FinishedFor('user-a'));
      final earlierItem = Completer<void>();
      final earlierItemDone = queue.enqueueWithoutEvent(
        item: (_) => earlierItem.future,
        settle: (_) async {},
      );

      await blockedRetry.retry();

      expect(state.value, const FinishedFor('user-a'));
      earlierItem.complete();
      await earlierItemDone;
    });

    test(
      'counts a hung run even when reading the flag afterwards hangs',
      () async {
        blockDuringSignIn();
        powerSync.connectGate = Completer<void>();
        powerSync.onConnect = () => ownerRecords.readGate = Completer<void>();

        await blockedRetry.retry();

        expect(deviceSpace.valueOf(DeviceSetting.hungRunCount), 1);
        powerSync.connectGate!.complete();
        ownerRecords.readGate!.complete();
      },
    );

    test('offers Erase after a hung run even when reading the owner record '
        'hangs', () async {
      blockDuringSignIn();
      await attempts.recordHungRun();
      ownerRecords.readGate = Completer<void>();

      final offered = await blockedRetry.shouldOfferErase();

      expect(offered, isTrue);
      ownerRecords.readGate!.complete();
    });

    test('stays blocked when reading the owner record hangs', () async {
      blockDuringSignIn();
      final readGate = Completer<void>();
      ownerRecords.readGate = readGate;

      await blockedRetry.retry();
      readGate.complete();

      expect(state.value, const Blocked('user-a'));
      expect(deviceSpace.valueOf(DeviceSetting.hungRunCount), 1);
    });

    test('a settle step that ends late leaves a newer state alone', () async {
      blockDuringSignIn();
      powerSync.shouldThrowOnConnect = true;
      powerSync.onConnect = () => ownerRecords.readGate = Completer<void>();
      await blockedRetry.retry();
      final newer = queue.enqueueWithoutEvent(
        item: (_) async {},
        settle: (_) async => state.settle(
          result: const FinishedNobodySignedIn(),
          isNewestEvent: true,
        ),
      );
      await newer;

      ownerRecords.readGate!.complete();
      await attempts.failureRecorded.future;

      expect(state.value, const FinishedNobodySignedIn());
    });

    test(
      'a finishing settle step that ends late leaves a newer state alone',
      () async {
        blockDuringSignIn();
        deviceSpace.removeGate = Completer<void>();
        await blockedRetry.retry();
        final newer = queue.enqueueWithoutEvent(
          item: (_) async {},
          settle: (_) async => state.settle(
            result: const FinishedNobodySignedIn(),
            isNewestEvent: true,
          ),
        );
        await newer;

        deviceSpace.removeGate!.complete();
        await attempts.hungRunsForgotten.future;

        expect(state.value, const FinishedNobodySignedIn());
      },
    );

    test(
      'finishes the delete and the check, then finishes for the user',
      () async {
        blockDuringSignIn();

        await blockedRetry.retry();

        expect(state.value, const FinishedFor('user-a'));
        expect(powerSync.connectCallCount, 1);
      },
    );

    test(
      'saves the arriving user as the owner once the delete finished',
      () async {
        blockDuringSignIn();

        await blockedRetry.retry();

        final record = await ownerRecords.read();
        expect(
          (record as OwnerRecordFound).record,
          OwnerRecord(userId: 'user-a'),
        );
      },
    );

    test(
      'stays blocked and connects nothing when the delete fails again',
      () async {
        blockDuringSignIn();
        syncedData.shouldThrowOnDelete = true;

        await blockedRetry.retry();

        expect(state.value, const Blocked('user-a'));
        expect(powerSync.connectCallCount, 0);
      },
    );

    test('keeps the flag set when the delete fails again', () async {
      blockDuringSignIn();
      syncedData.shouldThrowOnDelete = true;

      await blockedRetry.retry();

      final record = (await ownerRecords.read() as OwnerRecordFound).record;
      expect(record.pendingDelete, arrival);
    });

    test('offers Erase after the second failed retry, not the first', () async {
      blockDuringSignIn();
      syncedData.shouldThrowOnDelete = true;

      await blockedRetry.retry();
      final afterFirst = await attempts.shouldOfferErase(
        userId: 'user-a',
        flag: arrival,
      );
      await blockedRetry.retry();
      final afterSecond = await attempts.shouldOfferErase(
        userId: 'user-a',
        flag: arrival,
      );

      expect([afterFirst, afterSecond], [false, true]);
    });

    test(
      'a retry that connects PowerSync after a failure finishes the check',
      () async {
        blockDuringSignIn();
        syncedData.shouldThrowOnDelete = true;
        await blockedRetry.retry();
        syncedData.shouldThrowOnDelete = false;

        await blockedRetry.retry();

        expect(state.value, const FinishedFor('user-a'));
      },
    );

    test('a failed connect leaves the state blocked', () async {
      blockDuringSignIn();
      powerSync.shouldThrowOnConnect = true;

      await blockedRetry.retry();

      expect(state.value, const Blocked('user-a'));
    });

    test(
      'a hung run counts as a failed retry and is saved on the phone',
      () async {
        blockDuringSignIn();
        powerSync.connectGate = Completer<void>();

        await blockedRetry.retry();

        expect(state.value, const Blocked('user-a'));
        expect(deviceSpace.valueOf(DeviceSetting.hungRunCount), 1);
        expect(
          await attempts.shouldOfferErase(userId: 'user-a', flag: arrival),
          isTrue,
        );
      },
    );

    test(
      'a retry while an old run has not stopped asks for a restart',
      () async {
        blockDuringSignIn();
        powerSync.connectGate = Completer<void>();
        await blockedRetry.retry();
        state.emit(const Blocked('user-a'));

        await blockedRetry.retry();

        expect(state.value, const RestartRequired());
      },
    );

    test('a finished retry forgets the hung runs', () async {
      blockDuringSignIn();
      await deviceSpace.saveSetting(DeviceSetting.hungRunCount, 1);

      await blockedRetry.retry();

      expect(deviceSpace.valueOf(DeviceSetting.hungRunCount), isNull);
    });

    test('finishes with nobody signed in when no session is left', () async {
      ownerRecords.seed(
        OwnerRecord(pendingDelete: const PendingDelete.logoutOrNoOwnerRecord()),
      );
      state.emit(const Blocked(null));

      await blockedRetry.retry();

      expect(state.value, const FinishedNobodySignedIn());
      expect(syncedData.deleteCallCount, 1);
    });

    test(
      'never signs out a session itself while it finishes a delete',
      () async {
        blockDuringSignIn();

        await blockedRetry.retry();

        expect(wrapper.getMethodCallsFor('signOut'), isEmpty);
      },
    );

    test('offers Erase after two failed retries even when the first retry '
        'finished the delete and removed the flag', () async {
      blockDuringSignIn();
      powerSync.shouldThrowOnConnect = true;

      await blockedRetry.retry();
      await blockedRetry.retry();

      expect(await blockedRetry.shouldOfferErase(), isTrue);
    });

    test('a retry queued behind another one that finished the check does '
        'nothing', () async {
      blockDuringSignIn();

      await Future.wait([blockedRetry.retry(), blockedRetry.retry()]);

      expect(powerSync.connectCallCount, 1);
    });

    test('a retry queued behind another one that finished the check does '
        'not run recovery again', () async {
      blockDuringSignIn();

      await Future.wait([blockedRetry.retry(), blockedRetry.retry()]);

      expect(ownerRecords.record!.signOutDate, isNull);
    });

    test('never signs out the saved session of a logout flag when the delete '
        'fails', () async {
      ownerRecords.seed(
        OwnerRecord(
          userId: 'user-a',
          pendingDelete: const PendingDelete.logoutOrNoOwnerRecord(),
        ),
      );
      wrapper.seedSavedSession(_savedSessionOf('user-a'));
      wrapper.setCurrentUser(user('user-a'));
      syncedData.shouldThrowOnDelete = true;
      state.emit(const Blocked('user-a'));

      await blockedRetry.retry();

      expect(wrapper.getMethodCallsFor('signOut'), isEmpty);
    });

    test('does not check an active user again when the retry is not an '
        'arrival', () async {
      blockDuringSignIn();
      await blockedRetry.retry();
      ownerRecords.reset();
      state.emit(const Blocked('user-a'));

      await blockedRetry.retry();

      expect(state.value, const FinishedFor('user-a'));
      expect(powerSync.connectCallCount, 1);
    });

    test(
      'leaves a state that a newer event set alone and counts nothing',
      () async {
        blockDuringSignIn();
        powerSync.shouldThrowOnConnect = true;
        ownerRecords.afterRead = () {
          ownerRecords.afterRead = null;
          state.emit(const FinishedFor('user-b'));
        };

        await blockedRetry.retry();

        expect(state.value, const FinishedFor('user-b'));
        expect(
          await attempts.shouldOfferErase(userId: 'user-a', flag: arrival),
          isFalse,
        );
      },
    );

    test(
      'stays blocked when the delete fails and nobody is signed in',
      () async {
        ownerRecords.seed(
          OwnerRecord(
            pendingDelete: const PendingDelete.logoutOrNoOwnerRecord(),
          ),
        );
        syncedData.shouldThrowOnDelete = true;
        state.emit(const Blocked(null));

        await blockedRetry.retry();

        expect(state.value, const Blocked(null));
      },
    );

    test('stays blocked for the new user when the session changed during '
        'the retry', () async {
      blockDuringSignIn();
      ownerRecords.afterRead = () {
        if (syncedData.deleteCallCount == 0) return;
        ownerRecords.afterRead = null;
        wrapper.setCurrentUser(user('user-b'));
      };

      await blockedRetry.retry();

      expect(state.value, const Blocked('user-b'));
    });

    group('when the screen was blocked with no user but a session exists', () {
      void blockWithNoUserWhileSignedIn() {
        ownerRecords.seed(
          OwnerRecord(userId: 'user-old', pendingDelete: arrival),
        );
        wrapper.setCurrentUser(user('user-a'));
        state.emit(const Blocked(null));
      }

      test('a failed retry blocks for the signed-in user', () async {
        blockWithNoUserWhileSignedIn();
        syncedData.shouldThrowOnDelete = true;

        await blockedRetry.retry();

        expect(state.value, const Blocked('user-a'));
      });

      test(
        'a failed retry is counted for the signed-in user, so Erase is offered '
        'after two',
        () async {
          blockWithNoUserWhileSignedIn();
          syncedData.shouldThrowOnDelete = true;

          await blockedRetry.retry();
          await blockedRetry.retry();

          expect(await blockedRetry.shouldOfferErase(), isTrue);
        },
      );

      test('a finished retry finishes for the signed-in user', () async {
        blockWithNoUserWhileSignedIn();

        await blockedRetry.retry();

        expect(state.value, const FinishedFor('user-a'));
      });
    });

    group('shouldOfferErase', () {
      test('is false unless the state is blocked', () async {
        state.emit(const FinishedFor('user-a'));

        expect(await blockedRetry.shouldOfferErase(), isFalse);
      });

      test('is false before any retry failed', () async {
        blockDuringSignIn();

        expect(await blockedRetry.shouldOfferErase(), isFalse);
      });

      test('is true after two failed retries', () async {
        blockDuringSignIn();
        syncedData.shouldThrowOnDelete = true;

        await blockedRetry.retry();
        await blockedRetry.retry();

        expect(await blockedRetry.shouldOfferErase(), isTrue);
      });

      test(
        'counts an owner record that throws on read as having no flag',
        () async {
          blockDuringSignIn();
          ownerRecords.afterRead = () => throw StateError('read failed');

          expect(await blockedRetry.shouldOfferErase(), isFalse);
        },
      );

      test(
        'is true after a run hung, also when the record cannot be read',
        () async {
          blockDuringSignIn();
          powerSync.connectGate = Completer<void>();
          await blockedRetry.retry();
          ownerRecords.shouldReadUnknown = true;

          expect(await blockedRetry.shouldOfferErase(), isTrue);
        },
      );
    });
  });
}
