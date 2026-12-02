import 'dart:async';

import 'package:construculator/libraries/auth/check/sign_in_check.dart';
import 'package:construculator/libraries/auth/check/sign_out_handler.dart';
import 'package:construculator/libraries/auth/check/sign_out_intent.dart';
import 'package:construculator/libraries/auth/check/testing/fake_sign_in_screen_navigator.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_manager.dart';
import 'package:construculator/libraries/powersync/testing/fake_synced_data_service.dart';
import 'package:construculator/libraries/session/testing/fake_session_service.dart';
import 'package:construculator/libraries/storage/local_data_delete_service.dart';
import 'package:construculator/libraries/storage/models/owner_record.dart';
import 'package:construculator/libraries/storage/testing/fake_owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

void main() {
  late FakeOwnerRecordStorageService ownerRecords;
  late FakeSyncedDataService syncedData;
  late FakePowerSyncManager powerSync;
  late FakeClockImpl clock;
  late FakeSessionService sessionService;
  late FakeSignInScreenNavigator signInScreen;
  late AuthEventQueue queue;
  late SignOutHandler handler;
  late int clearIdentityCallCount;
  late int deletesBeforeClearIdentity;

  Future<void> handle(
    supabase.SignOutReason? reason, {
    SignOutIntent? intent,
  }) async {
    Object? error;
    await queue.enqueue(
      eventNumber: queue.numberNextEvent(),
      item: (run) async {
        try {
          await handler.run(run, reason, intent: intent);
        } catch (e) {
          error = e;
          rethrow;
        }
      },
      settle: (outcome) async {},
    );
    if (error != null) throw error!;
  }

  setUp(() {
    clearIdentityCallCount = 0;
    deletesBeforeClearIdentity = -1;
    ownerRecords = FakeOwnerRecordStorageService();
    syncedData = FakeSyncedDataService();
    powerSync = FakePowerSyncManager();
    sessionService = FakeSessionService();
    signInScreen = FakeSignInScreenNavigator();
    clock = FakeClockImpl(DateTime.utc(2026, 11, 30));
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
      registrations: const [],
    );
    // ignore: no_direct_instantiation, reason: the handler uses the real check to stop syncing
    final check = SignInCheck(
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      sessionService: sessionService,
      powerSync: powerSync,
      wrapper: FakeSupabaseWrapper(clock: clock),
      resetIdentity: () async {},
    );
    // ignore: no_direct_instantiation, reason: the class under test is built from its fakes
    handler = SignOutHandler(
      signInCheck: check,
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      clearIdentity: () async {
        clearIdentityCallCount++;
        deletesBeforeClearIdentity = syncedData.deleteCallCount;
      },
      signInScreen: signInScreen,
      clock: clock,
      routerTimeout: const Duration(milliseconds: 20),
    );
  });

  group('SignOutHandler', () {
    group('the Sentry and analytics identity', () {
      for (final reason in supabase.SignOutReason.values) {
        test('is cleared once after a sign-out by ${reason.name}', () async {
          ownerRecords.seed(OwnerRecord(userId: 'user-a'));

          await handle(reason);

          expect(clearIdentityCallCount, 1);
        });
      }

      test('is cleared before the local data is deleted', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));

        await handle(supabase.SignOutReason.userInitiated);

        expect(deletesBeforeClearIdentity, 0);
        expect(syncedData.deleteCallCount, 1);
      });

      test('is cleared when no owner record is saved', () async {
        await handle(supabase.SignOutReason.sessionExpired);

        expect(clearIdentityCallCount, 1);
      });

      test(
        'is cleared for a sign-out the app started to keep the data',
        () async {
          ownerRecords.seed(OwnerRecord(userId: 'user-a'));

          await handle(null, intent: SignOutIntent.keep);

          expect(clearIdentityCallCount, 1);
        },
      );

      test(
        'is left alone when the item that started the sign-out did the work',
        () async {
          ownerRecords.seed(OwnerRecord(userId: 'user-a'));

          await handle(
            supabase.SignOutReason.userInitiated,
            intent: SignOutIntent.handled,
          );

          expect(clearIdentityCallCount, 0);
        },
      );

      test(
        'is left alone by an event with no reason and no owner record',
        () async {
          await handle(null);

          expect(clearIdentityCallCount, 0);
        },
      );
    });

    group('a logout', () {
      test('deletes the local data and the owner record', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));

        await handle(supabase.SignOutReason.userInitiated);

        expect(syncedData.deleteCallCount, 1);
        expect(ownerRecords.record, isNull);
        expect(powerSync.disconnectKeepingDataCallCount, 1);
      });

      test('deletes even when a sign-out date is saved', () async {
        ownerRecords.seed(
          OwnerRecord(userId: 'user-a', signOutDate: DateTime.utc(2026, 11, 1)),
        );

        await handle(supabase.SignOutReason.userInitiated);

        expect(syncedData.deleteCallCount, 1);
      });
    });

    for (final reason in [
      supabase.SignOutReason.sessionExpired,
      supabase.SignOutReason.sessionMissing,
    ]) {
      group('a session that ended as ${reason.name}', () {
        test('keeps the edits and saves the sign-out date', () async {
          ownerRecords.seed(OwnerRecord(userId: 'user-a'));

          await handle(reason);

          expect(syncedData.deleteCallCount, 0);
          expect(powerSync.clearCallCount, 0);
          expect(powerSync.disconnectKeepingDataCallCount, 1);
          expect(
            ownerRecords.record,
            OwnerRecord(userId: 'user-a', signOutDate: clock.now()),
          );
        });

        test('keeps an earlier sign-out date', () async {
          final earlier = DateTime.utc(2026, 11, 1);
          ownerRecords.seed(
            OwnerRecord(userId: 'user-a', signOutDate: earlier),
          );
          ownerRecords.writes.clear();

          await handle(reason);

          expect(ownerRecords.writes, isEmpty);
          expect(ownerRecords.record!.signOutDate, earlier);
        });

        test('deletes when a delete flag is set', () async {
          ownerRecords.seed(
            OwnerRecord(
              userId: 'user-a',
              pendingDelete: const PendingDelete.logoutOrNoOwnerRecord(),
            ),
          );

          await handle(reason);

          expect(syncedData.deleteCallCount, 1);
        });

        test('deletes when nobody owns the data', () async {
          await handle(reason);

          expect(syncedData.deleteCallCount, 1);
        });
      });
    }

    group('a sign-out with no reason', () {
      test('keeps the data when no delete flag is set', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));

        await handle(null);

        expect(syncedData.deleteCallCount, 0);
        expect(ownerRecords.record!.signOutDate, clock.now());
      });

      test('deletes when a delete flag is set', () async {
        ownerRecords.seed(
          OwnerRecord(
            userId: 'user-a',
            pendingDelete: const PendingDelete.logoutOrNoOwnerRecord(),
          ),
        );

        await handle(null);

        expect(syncedData.deleteCallCount, 1);
      });
    });

    group('the session', () {
      setUp(() {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));
        sessionService.startSession();
      });

      test('ends after the sign-in screen shows, not before', () async {
        var wasActiveWhileShowing = false;
        signInScreen.onShow = () =>
            wasActiveWhileShowing = sessionService.isActive;

        await handle(supabase.SignOutReason.sessionExpired);

        expect(signInScreen.showCount, 1);
        expect(wasActiveWhileShowing, isTrue);
        expect(sessionService.isActive, isFalse);
        expect(sessionService.endCount, 1);
      });

      test('ends on a logout as well', () async {
        await handle(supabase.SignOutReason.userInitiated);

        expect(signInScreen.showCount, 1);
        expect(sessionService.isActive, isFalse);
      });

      test('still ends when the router is too slow', () async {
        signInScreen.gate = Completer<void>();

        await handle(supabase.SignOutReason.sessionExpired);

        expect(sessionService.isActive, isFalse);
        expect(ownerRecords.record!.signOutDate, clock.now());
      });

      test('still ends and deletes when the router fails', () async {
        signInScreen.error = StateError('router gone');

        await handle(supabase.SignOutReason.userInitiated);

        expect(sessionService.isActive, isFalse);
        expect(syncedData.deleteCallCount, 1);
      });

      test('stays when the owner record cannot be read', () async {
        ownerRecords.shouldReadUnknown = true;

        await expectLater(
          handle(supabase.SignOutReason.sessionExpired),
          throwsA(isA<OwnerRecordUnreadableException>()),
        );

        expect(signInScreen.showCount, 0);
        expect(sessionService.isActive, isTrue);
      });
    });

    test('with no session active nothing is shown and nothing ends', () async {
      ownerRecords.seed(OwnerRecord(userId: 'user-a'));

      await handle(supabase.SignOutReason.sessionExpired);

      expect(signInScreen.showCount, 0);
      expect(sessionService.endCount, 0);
    });

    group('a sign-out the app started with an intent', () {
      test('handled changes nothing, because the item that started it did '
          'the work', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));
        ownerRecords.writes.clear();

        await handle(
          supabase.SignOutReason.userInitiated,
          intent: SignOutIntent.handled,
        );

        expect(syncedData.deleteCallCount, 0);
        expect(powerSync.disconnectKeepingDataCallCount, 0);
        expect(ownerRecords.writes, isEmpty);
      });

      test('delete wins over an expired session', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));

        await handle(
          supabase.SignOutReason.sessionExpired,
          intent: SignOutIntent.delete,
        );

        expect(syncedData.deleteCallCount, 1);
      });

      test('keep wins over a logout', () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));

        await handle(
          supabase.SignOutReason.userInitiated,
          intent: SignOutIntent.keep,
        );

        expect(syncedData.deleteCallCount, 0);
        expect(ownerRecords.record!.signOutDate, clock.now());
      });

      test('keep still deletes when a delete flag is set', () async {
        ownerRecords.seed(
          OwnerRecord(
            userId: 'user-a',
            pendingDelete: const PendingDelete.logoutOrNoOwnerRecord(),
          ),
        );

        await handle(null, intent: SignOutIntent.keep);

        expect(syncedData.deleteCallCount, 1);
      });

      test('keep deletes when nobody owns the data', () async {
        await handle(null, intent: SignOutIntent.keep);

        expect(syncedData.deleteCallCount, 1);
      });
    });

    test(
      'a sign-out with no reason and no owner record changes nothing',
      () async {
        await handle(null);

        expect(syncedData.deleteCallCount, 0);
        expect(ownerRecords.writes, isEmpty);
      },
    );

    test('an unreadable owner record with no reason is not taken for an empty '
        'start, it throws', () async {
      ownerRecords.shouldReadUnknown = true;

      await expectLater(
        handle(null),
        throwsA(isA<OwnerRecordUnreadableException>()),
      );

      expect(syncedData.deleteCallCount, 0);
      expect(ownerRecords.writes, isEmpty);
    });

    test(
      'an unreadable owner record only stops syncing, it deletes nothing and '
      'saves nothing',
      () async {
        ownerRecords.shouldReadUnknown = true;

        await expectLater(
          handle(supabase.SignOutReason.userInitiated),
          throwsA(isA<OwnerRecordUnreadableException>()),
        );

        expect(powerSync.disconnectKeepingDataCallCount, 1);
        expect(syncedData.deleteCallCount, 0);
        expect(ownerRecords.writes, isEmpty);
      },
    );
  });
}
