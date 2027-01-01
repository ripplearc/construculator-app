import 'dart:async';
import 'dart:convert';

import 'package:construculator/libraries/auth/check/kept_data_limit_service.dart';
import 'package:construculator/libraries/auth/check/sign_in_check.dart';
import 'package:construculator/libraries/auth/check/sign_out_handler.dart';
import 'package:construculator/libraries/auth/check/sign_out_intent.dart';
import 'package:construculator/libraries/auth/check/start_up_recovery.dart';
import 'package:construculator/libraries/auth/check/testing/fake_sign_in_screen_navigator.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/errors/exceptions.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_manager.dart';
import 'package:construculator/libraries/powersync/testing/fake_synced_data_service.dart';
import 'package:construculator/libraries/session/testing/fake_session_service.dart';
import 'package:construculator/libraries/storage/local_data_delete_service.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:construculator/libraries/storage/models/owner_record.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/data/saved_session_read.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/sentry_text_expectations.dart';
import '../../../../utils/sign_out_counts_test_helpers.dart';

String _savedSessionOf(String userId, {String? accessToken}) => json.encode({
  'access_token': accessToken ?? 'fake-access-token-$userId',
  'token_type': 'bearer',
  'refresh_token': 'r-$userId',
  'user': {'id': userId},
});

PendingDelete? _pendingDeleteOf(FakeOwnerRecordStorageService ownerRecords) =>
    ownerRecords.record?.pendingDelete;

DateTime? _signOutDateOf(FakeOwnerRecordStorageService ownerRecords) =>
    ownerRecords.record?.signOutDate;

void _complete(Completer<void>? gate) => gate?.complete();

void main() {
  late FakeOwnerRecordStorageService ownerRecords;
  late FakeDeviceSpaceStorageService deviceSpace;
  late FakeSyncedDataService syncedData;
  late FakeSupabaseWrapper wrapper;
  late FakeClockImpl clock;
  late AuthEventQueue queue;
  late StartUpRecovery recovery;
  late PendingSignOutIntent signOutIntent;
  late FakePowerSyncManager powerSync;
  late FakeSignInScreenNavigator signInScreen;
  late SignOutHandler signOutHandler;

  Future<void> runRecovery({bool isFirstAttempt = true}) async {
    Object? error;
    await queue.enqueue(
      eventNumber: queue.numberNextEvent(),
      item: (run) async {
        try {
          await recovery.run(run, isFirstAttempt: isFirstAttempt);
        } catch (e) {
          error = e;
          rethrow;
        }
      },
      settle: (outcome) async {},
    );
    if (error != null) throw error!;
  }

  Future<bool> runRemoval() async {
    Object? error;
    var removed = false;
    await queue.enqueue(
      eventNumber: queue.numberNextEvent(),
      item: (run) async {
        try {
          removed = await recovery.removeUnreadableSavedSession(run);
        } catch (e) {
          error = e;
          rethrow;
        }
      },
      settle: (outcome) async {},
    );
    if (error != null) throw error!;
    return removed;
  }

  setUp(() {
    ownerRecords = FakeOwnerRecordStorageService();
    deviceSpace = FakeDeviceSpaceStorageService();
    syncedData = FakeSyncedDataService();
    powerSync = FakePowerSyncManager();
    signInScreen = FakeSignInScreenNavigator();
    clock = FakeClockImpl(DateTime.utc(2026, 11, 25, 9));
    wrapper = FakeSupabaseWrapper(clock: clock);
    wrapper.setCurrentUser(FakeUser(id: 'user-a', createdAt: '2026-01-01'));
    // ignore: no_direct_instantiation, reason: unit test builds the queue from its settings
    queue = AuthEventQueue(
      actionTimeout: const Duration(milliseconds: 50),
      onUnstoppedRun: () {},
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
    // ignore: no_direct_instantiation, reason: the handler runs on fakes with the real delete routine
    signOutHandler = SignOutHandler(
      // ignore: no_direct_instantiation, reason: the real check stops syncing for the handler
      signInCheck: SignInCheck(
        ownerRecords: ownerRecords,
        deleteService: deleteService,
        sessionService: FakeSessionService(),
        powerSync: powerSync,
        wrapper: wrapper,
        resetIdentity: () async {},
      ),
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      clearIdentity: () async {},
      signInScreen: signInScreen,
      clock: clock,
      routerTimeout: const Duration(seconds: 1),
    );
    // ignore: no_direct_instantiation, reason: the intent of the sign-out the app starts is shared state
    signOutIntent = PendingSignOutIntent();
    // ignore: no_direct_instantiation, reason: the class under test is built from its fakes
    recovery = StartUpRecovery(
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      signOutHandler: signOutHandler,
      signOutIntent: signOutIntent,
      wrapper: wrapper,
      clock: clock,
      // ignore: no_direct_instantiation, reason: the kept-data limit runs on the fake device space
      keptDataLimit: KeptDataLimitService(
        deviceSpace: deviceSpace,
        clock: clock,
        days: 30,
      ),
      removalPollInterval: Duration.zero,
    );
  });

  group('StartUpRecovery', () {
    group('with no pending delete', () {
      test('does nothing when there is no owner record', () async {
        await runRecovery();

        expect(syncedData.deleteCallCount, 0);
        expect(ownerRecords.writes, isEmpty);
      });

      test('does nothing when a session is saved', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));
        wrapper.seedSavedSession(_savedSessionOf('user-a'));

        await runRecovery();

        expect(syncedData.deleteCallCount, 0);
        expect(ownerRecords.record, OwnerRecord(userId: 'user-a'));
      });

      test('saves today as the sign-out date when no session is saved and '
          'none was saved before', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));

        await runRecovery();

        expect(
          ownerRecords.record,
          OwnerRecord(
            userId: 'user-a',
            signOutDate: DateTime.utc(2026, 11, 25, 9),
          ),
        );
        expect(syncedData.deleteCallCount, 0);
      });

      test('keeps the earlier sign-out date', () async {
        final earlier = DateTime.utc(2026, 11, 1);
        ownerRecords.seed(OwnerRecord(userId: 'user-a', signOutDate: earlier));

        await runRecovery();

        expect(ownerRecords.writes, isEmpty);
        expect(
          ownerRecords.record,
          OwnerRecord(userId: 'user-a', signOutDate: earlier),
        );
      });

      test('saves no date and deletes nothing when the saved session cannot '
          'be read', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));
        wrapper.shouldFailReadSavedSession = true;

        await expectLater(
          runRecovery(),
          throwsA(isA<SavedSessionUnreadableException>()),
        );

        expect(ownerRecords.writes, isEmpty);
        expect(syncedData.deleteCallCount, 0);
      });

      test('saves today as the sign-out date when a saved value is not a '
          'session', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));
        wrapper.seedSavedSession('{broken');

        await runRecovery();

        expect(
          ownerRecords.record,
          OwnerRecord(
            userId: 'user-a',
            signOutDate: DateTime.utc(2026, 11, 25, 9),
          ),
        );
      });

      test('fails on an unreadable owner record without deleting', () async {
        ownerRecords.shouldReadUnknown = true;

        await expectLater(
          runRecovery(),
          throwsA(isA<OwnerRecordUnreadableException>()),
        );

        expect(syncedData.deleteCallCount, 0);
      });
    });

    group('with a logout flag', () {
      setUp(() {
        ownerRecords.seed(
          OwnerRecord(
            userId: 'user-a',
            pendingDelete: const PendingDelete.logoutOrNoOwnerRecord(),
          ),
        );
      });

      test('with no saved session it deletes and removes the record', () async {
        await runRecovery();

        expect(syncedData.deleteCallCount, 1);
        expect(ownerRecords.record, isNull);
      });

      test(
        'with a saved value that is not a session it deletes and removes the record',
        () async {
          wrapper.seedSavedSession('{broken');

          await runRecovery();

          expect(syncedData.deleteCallCount, 1);
          expect(ownerRecords.record, isNull);
        },
      );

      test('with the current session saved it signs out, then deletes and '
          'removes the record', () async {
        wrapper.seedSavedSession(_savedSessionOf('user-a'));

        await runRecovery();

        expect(wrapper.getMethodCallsFor('signOut'), hasLength(1));
        expect(wrapper.currentSession, isNull);
        expect(syncedData.deleteCallCount, 1);
        expect(ownerRecords.record, isNull);
      });

      test('with a token refreshed at start-up that is saved a moment later it '
          'signs out, then deletes and removes the record', () async {
        wrapper.seedSavedSession(
          _savedSessionOf('user-a', accessToken: 'token-before-refresh'),
        );
        wrapper.afterReadSavedSession = () {
          wrapper.afterReadSavedSession = null;
          wrapper.seedSavedSession(_savedSessionOf('user-a'));
        };

        await runRecovery();

        expect(wrapper.getMethodCallsFor('signOut'), hasLength(1));
        expect(syncedData.deleteCallCount, 1);
        expect(ownerRecords.record, isNull);
      });

      test('waits until Supabase has removed the saved session before it '
          'deletes', () async {
        wrapper.seedSavedSession(_savedSessionOf('user-a'));
        wrapper.savedSessionReadsAfterSignOutBeforeRemoval = 3;
        var readsWhenDeleteStarted = 0;
        ownerRecords.afterWrite = (_) {
          ownerRecords.afterWrite = null;
          readsWhenDeleteStarted = wrapper
              .getMethodCallsFor('readSavedSession')
              .length;
        };

        await runRecovery();

        expect(readsWhenDeleteStarted, 1 + 3 + 1);
        expect(syncedData.deleteCallCount, 1);
      });

      test('with a saved session that is not the current one it signs out '
          'nobody and deletes nothing', () async {
        wrapper.seedSavedSession(_savedSessionOf('user-a'));
        wrapper.setCurrentUser(FakeUser(id: 'user-b', createdAt: '2026-01-01'));

        await runRecovery();

        expect(wrapper.getMethodCallsFor('signOut'), isEmpty);
        expect(syncedData.deleteCallCount, 0);
        expect(ownerRecords.writes, isEmpty);
      });

      test('with a saved session and no current session it signs out nobody '
          'and deletes nothing', () async {
        wrapper.seedSavedSession(_savedSessionOf('user-a'));
        wrapper.setCurrentUser(null);

        await runRecovery();

        expect(wrapper.getMethodCallsFor('signOut'), isEmpty);
        expect(syncedData.deleteCallCount, 0);
      });

      test('with a saved value that is not a session it deletes without a '
          'sign-out, because that value is no session', () async {
        wrapper.seedSavedSession('{broken');

        await runRecovery();

        expect(wrapper.getMethodCallsFor('signOut'), isEmpty);
        expect(syncedData.deleteCallCount, 1);
        expect(ownerRecords.record, isNull);
      });

      test('with a saved value that is not a session and no current session '
          'it deletes without a sign-out', () async {
        wrapper.seedSavedSession('{broken');
        wrapper.setCurrentUser(null);

        await runRecovery();

        expect(wrapper.getMethodCallsFor('signOut'), isEmpty);
        expect(syncedData.deleteCallCount, 1);
      });

      test('a retry signs out nobody and deletes nothing, even when the saved '
          'session is the current one', () async {
        wrapper.seedSavedSession(_savedSessionOf('user-a'));

        await runRecovery(isFirstAttempt: false);

        expect(wrapper.getMethodCallsFor('signOut'), isEmpty);
        expect(syncedData.deleteCallCount, 0);
        expect(
          _pendingDeleteOf(ownerRecords),
          const PendingDelete.logoutOrNoOwnerRecord(),
        );
      });

      test('finishes the delete when the sign-out call fails after the '
          'session ended', () async {
        wrapper.seedSavedSession(_savedSessionOf('user-a'));
        wrapper.shouldThrowAfterSignOutEndedSession = true;

        await runRecovery();

        expect(wrapper.getMethodCallsFor('signOut'), hasLength(1));
        expect(syncedData.deleteCallCount, 1);
        expect(ownerRecords.record, isNull);
      });

      test('a sign-out that runs past the timeout fails the run instead of '
          'being taken for a finished one', () async {
        wrapper.seedSavedSession(_savedSessionOf('user-a'));
        wrapper.signOutGate = Completer<void>();

        await expectLater(runRecovery(), throwsA(isA<QueueTimeoutException>()));

        expect(syncedData.deleteCallCount, 0);
        _complete(wrapper.signOutGate);
      });

      test(
        'a retry finishes the delete that its own sign-out left behind',
        () async {
          wrapper.seedSavedSession(_savedSessionOf('user-a'));
          wrapper.savedSessionReadsAfterSignOutBeforeRemoval = 5;
          wrapper.afterReadSavedSession = () {
            wrapper.afterReadSavedSession = null;
            wrapper.shouldFailReadSavedSession = true;
          };
          await expectLater(
            runRecovery(),
            throwsA(isA<SavedSessionUnreadableException>()),
          );
          wrapper.shouldFailReadSavedSession = false;

          await runRecovery(isFirstAttempt: false);

          expect(wrapper.getMethodCallsFor('signOut'), hasLength(1));
          expect(syncedData.deleteCallCount, 1);
          expect(ownerRecords.record, isNull);
        },
      );

      test('stops waiting for the removal and fails when the saved session '
          'cannot be read', () async {
        wrapper.seedSavedSession(_savedSessionOf('user-a'));
        wrapper.savedSessionReadsAfterSignOutBeforeRemoval = 5;
        wrapper.afterReadSavedSession = () {
          wrapper.afterReadSavedSession = null;
          wrapper.shouldFailReadSavedSession = true;
        };

        await expectLater(
          runRecovery(),
          throwsA(isA<SavedSessionUnreadableException>()),
        );

        expect(syncedData.deleteCallCount, 0);
      });

      test(
        'keeps the flag and deletes nothing when the sign-out fails',
        () async {
          wrapper.seedSavedSession(_savedSessionOf('user-a'));
          wrapper.shouldThrowOnSignOut = true;

          await expectLater(runRecovery(), throwsA(isA<ServerException>()));

          expect(syncedData.deleteCallCount, 0);
          expect(signOutIntent.take(), isNull);
          expect(
            _pendingDeleteOf(ownerRecords),
            const PendingDelete.logoutOrNoOwnerRecord(),
          );
        },
      );

      test('with a failed session read it deletes nothing and fails', () async {
        wrapper.shouldFailReadSavedSession = true;

        await expectLater(
          runRecovery(),
          throwsA(isA<SavedSessionUnreadableException>()),
        );

        expect(syncedData.deleteCallCount, 0);
        expect(ownerRecords.writes, isEmpty);
      });
    });

    group('with an arrival flag', () {
      setUp(() {
        ownerRecords.seed(
          OwnerRecord(
            userId: 'user-a',
            pendingDelete: const PendingDelete.arrivalOf('user-b'),
          ),
        );
      });

      test('with a saved session of the arriving user it deletes and '
          'replaces the record with that user', () async {
        wrapper.seedSavedSession(_savedSessionOf('user-b'));

        await runRecovery();

        expect(syncedData.deleteCallCount, 1);
        expect(ownerRecords.record, OwnerRecord(userId: 'user-b'));
      });

      test('with no saved session it deletes and removes the record', () async {
        await runRecovery();

        expect(syncedData.deleteCallCount, 1);
        expect(ownerRecords.record, isNull);
      });

      test('with a saved session of another user it deletes and removes '
          'the record', () async {
        wrapper.seedSavedSession(_savedSessionOf('user-c'));

        await runRecovery();

        expect(syncedData.deleteCallCount, 1);
        expect(ownerRecords.record, isNull);
      });

      test('with a saved value that is not a session it deletes and removes '
          'the record', () async {
        wrapper.seedSavedSession('{broken');

        await runRecovery();

        expect(syncedData.deleteCallCount, 1);
        expect(ownerRecords.record, isNull);
      });

      test('with a failed session read it deletes nothing and fails', () async {
        wrapper.shouldFailReadSavedSession = true;

        await expectLater(
          runRecovery(),
          throwsA(isA<SavedSessionUnreadableException>()),
        );

        expect(syncedData.deleteCallCount, 0);
      });
    });

    test('keeps the flag when a step of the delete fails', () async {
      ownerRecords.seed(
        OwnerRecord(
          userId: 'user-a',
          pendingDelete: const PendingDelete.logoutOrNoOwnerRecord(),
        ),
      );
      syncedData.shouldThrowOnDelete = true;

      await expectLater(runRecovery(), throwsException);

      final record = ownerRecords.record;
      expect(record, isNotNull);
      expect(
        record!.pendingDelete,
        const PendingDelete.logoutOrNoOwnerRecord(),
      );
    });

    group('removing a saved value Supabase could not load', () {
      const brokenValue = '{broken';

      setUp(() => wrapper.setCurrentUser(null));

      test('does nothing when no value is saved', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));

        final removed = await runRemoval();

        expect(removed, isFalse);
        expect(wrapper.getMethodCallsFor('removeSavedSession'), isEmpty);
        expect(ownerRecords.writes, isEmpty);
      });

      test('removes the value and saves the sign-out date', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));
        wrapper.seedSavedSession(brokenValue);

        final removed = await runRemoval();

        expect(removed, isTrue);
        expect(await wrapper.readSavedSession(), isA<SavedSessionAbsent>());
        expect(
          ownerRecords.record,
          OwnerRecord(
            userId: 'user-a',
            signOutDate: DateTime.utc(2026, 11, 25, 9),
          ),
        );
        expect(wrapper.getMethodCallsFor('signOut'), isEmpty);
        expect(syncedData.deleteCallCount, 0);
      });

      test('stops syncing once and shows no sign-in screen when no session '
          'is current', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));
        wrapper.seedSavedSession(brokenValue);

        await runRemoval();

        expect(powerSync.disconnectKeepingDataCallCount, 1);
        expect(signInScreen.showCount, 0);
      });

      test('removes the value and writes nothing when no owner record '
          'exists', () async {
        wrapper.seedSavedSession(brokenValue);

        final removed = await runRemoval();

        expect(removed, isTrue);
        expect(ownerRecords.writes, isEmpty);
      });

      test('keeps the earlier sign-out date', () async {
        final earlier = DateTime.utc(2026, 11, 1);
        ownerRecords.seed(OwnerRecord(userId: 'user-a', signOutDate: earlier));
        wrapper.seedSavedSession(brokenValue);

        await runRemoval();

        expect(_signOutDateOf(ownerRecords), earlier);
      });

      test('keeps a pending-delete flag and saves no date', () async {
        ownerRecords.seed(
          OwnerRecord(
            userId: 'user-a',
            pendingDelete: const PendingDelete.logoutOrNoOwnerRecord(),
          ),
        );
        wrapper.seedSavedSession(brokenValue);

        final removed = await runRemoval();

        expect(removed, isTrue);
        expect(ownerRecords.writes, isEmpty);
        expect(
          _pendingDeleteOf(ownerRecords),
          const PendingDelete.logoutOrNoOwnerRecord(),
        );
      });

      test(
        'keeps a pending-delete flag that names nobody, without failing',
        () async {
          ownerRecords.seed(
            OwnerRecord(
              pendingDelete: const PendingDelete.logoutOrNoOwnerRecord(),
            ),
          );
          wrapper.seedSavedSession(brokenValue);

          await runRemoval();

          expect(ownerRecords.writes, isEmpty);
        },
      );

      test(
        'removes nothing when a session has been current since the read',
        () async {
          ownerRecords.seed(OwnerRecord(userId: 'user-a'));
          wrapper.seedSavedSession(brokenValue);
          wrapper.setCurrentUser(
            FakeUser(id: 'user-b', createdAt: '2026-01-01'),
          );

          final removed = await runRemoval();

          expect(removed, isFalse);
          expect(wrapper.getMethodCallsFor('removeSavedSession'), isEmpty);
          expect(await wrapper.readSavedSession(), isA<SavedSessionFound>());
        },
      );

      test('keeps a value that reads fine and fails', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));
        wrapper.seedSavedSession(_savedSessionOf('user-a'));

        await expectLater(
          runRemoval(),
          throwsA(isA<SavedSessionNotLoadedException>()),
        );

        expect(wrapper.getMethodCallsFor('removeSavedSession'), isEmpty);
        expect(ownerRecords.writes, isEmpty);
      });

      test('removes and saves nothing when the read fails', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));
        wrapper.seedSavedSession(brokenValue);
        wrapper.shouldFailReadSavedSession = true;

        await expectLater(
          runRemoval(),
          throwsA(isA<SavedSessionUnreadableException>()),
        );

        expect(wrapper.getMethodCallsFor('removeSavedSession'), isEmpty);
        expect(ownerRecords.writes, isEmpty);
      });

      test('saves no date when the removal fails, and reports the failure as '
          'one that is already logged', () async {
        final sentry = captureSentryForThisTest();
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));
        wrapper.seedSavedSession(brokenValue);
        wrapper.shouldThrowOnRemoveSavedSession = true;

        await expectLater(
          runRemoval(),
          throwsA(isA<SavedSessionNotRemovedException>()),
        );

        expect(ownerRecords.writes, isEmpty);
        expect(sentry.exceptions, isEmpty);
      });
    });

    group('with the kept-data limit', () {
      const days = 30;
      final now = DateTime.utc(2026, 11, 25, 9);
      final dayBefore = now.subtract(const Duration(days: 1));

      void seedLastOpened(DateTime value) => deviceSpace.saveSetting<String>(
        DeviceSetting.lastOpenedDate,
        value.toIso8601String(),
      );

      void seedSignedOutAt(DateTime signOutDate) => ownerRecords.seed(
        OwnerRecord(userId: 'user-a', signOutDate: signOutDate),
      );

      DateTime? savedLastOpened() {
        final saved = deviceSpace.valueOf(DeviceSetting.lastOpenedDate);
        return saved is String ? DateTime.parse(saved) : null;
      }

      setUp(() {
        seedLastOpened(dayBefore);
        wrapper.setCurrentUser(null);
      });

      test('deletes kept data one second after the limit', () async {
        seedSignedOutAt(now.subtract(const Duration(days: days, seconds: 1)));

        await runRecovery();

        expect(syncedData.deleteCallCount, 1);
        expect(ownerRecords.record, isNull);
      });

      test('keeps kept data one second before the limit', () async {
        final signedOut = now.subtract(const Duration(days: days, seconds: -1));
        seedSignedOutAt(signedOut);

        await runRecovery();

        expect(syncedData.deleteCallCount, 0);
        expect(
          ownerRecords.record,
          OwnerRecord(userId: 'user-a', signOutDate: signedOut),
        );
      });

      test('keeps kept data exactly at the limit', () async {
        seedSignedOutAt(now.subtract(const Duration(days: days)));

        await runRecovery();

        expect(syncedData.deleteCallCount, 0);
      });

      test('never deletes while a session is saved', () async {
        seedSignedOutAt(now.subtract(const Duration(days: 400)));
        wrapper.seedSavedSession(_savedSessionOf('user-a'));

        await runRecovery();

        expect(syncedData.deleteCallCount, 0);
        expect(ownerRecords.record!.userId, 'user-a');
      });

      test('does not delete while a session is current', () async {
        seedSignedOutAt(now.subtract(const Duration(days: 400)));
        wrapper.setCurrentUser(FakeUser(id: 'user-a', createdAt: '2026-01-01'));

        await runRecovery();

        expect(syncedData.deleteCallCount, 0);
        expect(ownerRecords.record!.userId, 'user-a');
      });

      test('finishes an expiry delete that failed at the next run', () async {
        seedSignedOutAt(now.subtract(const Duration(days: 400)));
        syncedData.shouldThrowOnDelete = true;

        await expectLater(runRecovery(), throwsException);
        syncedData.shouldThrowOnDelete = false;
        await runRecovery(isFirstAttempt: false);

        expect(syncedData.deleteCallCount, 2);
        expect(ownerRecords.record, isNull);
      });

      test('never deletes while a saved value is not a session', () async {
        seedSignedOutAt(now.subtract(const Duration(days: 400)));
        wrapper.seedSavedSession('{broken');

        await runRecovery();

        expect(syncedData.deleteCallCount, 0);
      });

      test('does not delete when no sign-out date is saved', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));

        await runRecovery();

        expect(syncedData.deleteCallCount, 0);
        expect(
          ownerRecords.record,
          OwnerRecord(userId: 'user-a', signOutDate: now),
        );
      });

      test('does not delete when the clock was set backward', () async {
        seedLastOpened(now.add(const Duration(days: 1)));
        seedSignedOutAt(now.subtract(const Duration(days: 400)));

        await runRecovery();

        expect(syncedData.deleteCallCount, 0);
        expect(savedLastOpened(), now);
      });

      test('deletes at the next start after a backward step', () async {
        seedLastOpened(now.add(const Duration(days: 1)));
        seedSignedOutAt(now.subtract(const Duration(days: 400)));
        await runRecovery();
        // ignore: no_direct_instantiation, reason: a second app run builds a new recovery
        final nextRun = StartUpRecovery(
          ownerRecords: ownerRecords,
          // ignore: no_direct_instantiation, reason: the real delete routine runs on fakes
          deleteService: LocalDataDeleteService(
            ownerRecords: ownerRecords,
            database: FakePowerSyncDatabaseWrapper(),
            syncedData: syncedData,
            userSpace: FakeStorageService(),
            counts: buildSignOutCountsService(),
            registrations: const [],
          ),
          signOutHandler: signOutHandler,
          signOutIntent: signOutIntent,
          wrapper: wrapper,
          clock: clock,
          // ignore: no_direct_instantiation, reason: the kept-data limit runs on the fake device space
          keptDataLimit: KeptDataLimitService(
            deviceSpace: deviceSpace,
            clock: clock,
            days: days,
          ),
          removalPollInterval: const Duration(milliseconds: 1),
        );
        clock.advance(const Duration(days: 1));

        await queue.enqueue(
          eventNumber: queue.numberNextEvent(),
          item: (run) => nextRun.run(run, isFirstAttempt: true),
          settle: (outcome) async {},
        );

        expect(syncedData.deleteCallCount, 1);
      });

      test(
        'lowers a sign-out date after now to now and keeps the data',
        () async {
          seedSignedOutAt(now.add(const Duration(days: 3)));

          await runRecovery();

          expect(syncedData.deleteCallCount, 0);
          expect(
            ownerRecords.record,
            OwnerRecord(userId: 'user-a', signOutDate: now),
          );
        },
      );

      test(
        'keeps a sign-out date after now when the clock was set backward',
        () async {
          final signedOut = now.add(const Duration(days: 3));
          seedLastOpened(now.add(const Duration(days: 1)));
          seedSignedOutAt(signedOut);

          await runRecovery();

          expect(ownerRecords.writes, isEmpty);
          expect(ownerRecords.record!.signOutDate, signedOut);
          expect(savedLastOpened(), now);
        },
      );

      test(
        'keeps a sign-out date saved after the start of the run, on a retry',
        () async {
          await runRecovery();
          clock.advance(const Duration(hours: 2));
          final signedOut = now.add(const Duration(hours: 1));
          seedSignedOutAt(signedOut);

          await runRecovery(isFirstAttempt: false);

          expect(ownerRecords.writes, isEmpty);
          expect(ownerRecords.record!.signOutDate, signedOut);
        },
      );

      test('keeps a sign-out date that is not after now', () async {
        final signedOut = now.subtract(const Duration(days: 3));
        seedSignedOutAt(signedOut);

        await runRecovery();

        expect(ownerRecords.writes, isEmpty);
        expect(ownerRecords.record!.signOutDate, signedOut);
      });

      test(
        'does not delete after a jump of more than twice the limit',
        () async {
          seedLastOpened(
            now.subtract(const Duration(days: days * 2, seconds: 1)),
          );
          seedSignedOutAt(now.subtract(const Duration(days: 400)));

          await runRecovery();

          expect(syncedData.deleteCallCount, 0);
          expect(savedLastOpened(), now);
        },
      );

      test('deletes after a jump of exactly twice the limit', () async {
        seedLastOpened(now.subtract(const Duration(days: days * 2)));
        seedSignedOutAt(now.subtract(const Duration(days: 400)));

        await runRecovery();

        expect(syncedData.deleteCallCount, 1);
      });

      test(
        'a retry in the same run does not delete after such a jump',
        () async {
          seedLastOpened(
            now.subtract(const Duration(days: days * 2, seconds: 1)),
          );
          seedSignedOutAt(now.subtract(const Duration(days: 400)));
          await runRecovery();

          await runRecovery(isFirstAttempt: false);

          expect(syncedData.deleteCallCount, 0);
        },
      );

      test('does not delete at the first start and saves its time', () async {
        deviceSpace.reset();
        seedSignedOutAt(now.subtract(const Duration(days: 400)));

        await runRecovery();

        expect(syncedData.deleteCallCount, 0);
        expect(savedLastOpened(), now);
      });

      test('saves the time of the start even with no owner record', () async {
        await runRecovery();

        expect(savedLastOpened(), now);
      });

      test('does not delete and does not fail when the clock cannot be '
          'checked', () async {
        seedSignedOutAt(now.subtract(const Duration(days: 400)));
        deviceSpace.shouldThrowOnRead = true;

        await runRecovery();

        expect(syncedData.deleteCallCount, 0);
      });

      test('finishes without deleting when the device space does not answer '
          'in time', () async {
        seedSignedOutAt(now.subtract(const Duration(days: 400)));
        deviceSpace.holdReadsUntil = Completer<void>().future;
        // ignore: no_direct_instantiation, reason: the class under test is built from its fakes
        final impatient = StartUpRecovery(
          ownerRecords: ownerRecords,
          // ignore: no_direct_instantiation, reason: the real delete routine runs on fakes
          deleteService: LocalDataDeleteService(
            ownerRecords: ownerRecords,
            database: FakePowerSyncDatabaseWrapper(),
            syncedData: syncedData,
            userSpace: FakeStorageService(),
            counts: buildSignOutCountsService(),
            registrations: const [],
          ),
          signOutHandler: signOutHandler,
          signOutIntent: signOutIntent,
          wrapper: wrapper,
          clock: clock,
          // ignore: no_direct_instantiation, reason: a short timeout is built from the same fakes
          keptDataLimit: KeptDataLimitService(
            deviceSpace: deviceSpace,
            clock: clock,
            days: days,
            storageTimeout: const Duration(milliseconds: 10),
          ),
          removalPollInterval: const Duration(milliseconds: 1),
        );

        await queue.enqueue(
          eventNumber: queue.numberNextEvent(),
          item: (run) => impatient.run(run, isFirstAttempt: true),
          settle: (outcome) async {},
        );

        expect(syncedData.deleteCallCount, 0);
        expect(
          ownerRecords.record!.signOutDate,
          now.subtract(const Duration(days: 400)),
        );
      });

      test('still finishes a pending delete after a jump of more than twice '
          'the limit', () async {
        seedLastOpened(
          now.subtract(const Duration(days: days * 2, seconds: 1)),
        );
        ownerRecords.seed(
          OwnerRecord(
            userId: 'user-a',
            pendingDelete: const PendingDelete.logoutOrNoOwnerRecord(),
          ),
        );

        await runRecovery();

        expect(syncedData.deleteCallCount, 1);
      });
    });
  });
}
