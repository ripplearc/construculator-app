import 'dart:async';
import 'dart:convert';

import 'package:construculator/libraries/analytics/domain/entities/analytics_user_properties.dart';
import 'package:construculator/libraries/analytics/testing/fake_analytics_repository.dart';
import 'package:construculator/libraries/auth/check/auth_event_service.dart';
import 'package:construculator/libraries/auth/check/check_finished_state_impl.dart';
import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/identity_switcher.dart';
import 'package:construculator/libraries/auth/check/kept_data_limit_service.dart';
import 'package:construculator/libraries/auth/check/sign_in_check.dart';
import 'package:construculator/libraries/auth/check/sign_out_handler.dart';
import 'package:construculator/libraries/auth/check/sign_out_intent.dart';
import 'package:construculator/libraries/auth/check/start_up_recovery.dart';
import 'package:construculator/libraries/auth/check/testing/fake_sign_in_screen_navigator.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_manager.dart';
import 'package:construculator/libraries/powersync/testing/fake_synced_data_service.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/session/testing/fake_session_service.dart';
import 'package:construculator/libraries/storage/local_data_delete_service.dart';
import 'package:construculator/libraries/storage/models/owner_record.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/data/saved_session_read.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;
import '../../../../utils/sign_out_counts_test_helpers.dart';

String _savedSessionOf(String userId) => json.encode({
  'access_token': 'fake-access-token-$userId',
  'token_type': 'bearer',
  'refresh_token': 'r-$userId',
  'user': {'id': userId},
});

DateTime? _signOutDateOf(FakeOwnerRecordStorageService ownerRecords) =>
    ownerRecords.record?.signOutDate;

void main() {
  late FakeOwnerRecordStorageService ownerRecords;
  late FakeSyncedDataService syncedData;
  late FakeSessionService sessionService;
  late FakePowerSyncManager powerSync;
  late FakeSupabaseWrapper wrapper;
  late CheckFinishedStateImpl state;
  late AuthEventQueue queue;
  late AuthEventService service;
  late SignInCheck check;
  late FakeSignInScreenNavigator signInScreen;
  late FakeClockImpl handlerClock;
  late PendingSignOutIntent signOutIntent;
  late AuthEventService Function() buildService;
  late int identityResets;
  late FakeSentryWrapper sentry;
  late FakeAnalyticsRepository analytics;
  late int unstoppedRuns;

  FakeUser user(String id) => FakeUser(id: id, createdAt: '2026-01-01');

  void signIn(String id, {supabase.AuthChangeEvent? event}) {
    wrapper.signInEvent = event ?? supabase.AuthChangeEvent.signedIn;
    wrapper.setCurrentUser(user(id));
  }

  setUp(() {
    ownerRecords = FakeOwnerRecordStorageService();
    syncedData = FakeSyncedDataService();
    sessionService = FakeSessionService();
    powerSync = FakePowerSyncManager();
    wrapper = FakeSupabaseWrapper(clock: FakeClockImpl());
    identityResets = 0;
    sentry = FakeSentryWrapper();
    analytics = FakeAnalyticsRepository();
    unstoppedRuns = 0;
    // ignore: no_direct_instantiation, reason: the fake records what the handler shows
    signInScreen = FakeSignInScreenNavigator();
    // ignore: no_direct_instantiation, reason: the clock gives the sign-out date the handler saves
    handlerClock = FakeClockImpl();
    // ignore: no_direct_instantiation, reason: the service under test is built from its collaborators
    state = CheckFinishedStateImpl();
    // ignore: no_direct_instantiation, reason: the service under test is built from its collaborators
    queue = AuthEventQueue(
      actionTimeout: const Duration(milliseconds: 100),
      onUnstoppedRun: () => unstoppedRuns++,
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
    // ignore: no_direct_instantiation, reason: the service under test is built from its collaborators
    check = SignInCheck(
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      sessionService: sessionService,
      powerSync: powerSync,
      wrapper: wrapper,
      resetIdentity: () async => identityResets++,
    );
    // ignore: no_direct_instantiation, reason: the handler under test is built from its fakes
    final signOutHandler = SignOutHandler(
      signInCheck: check,
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      // ignore: no_direct_instantiation, reason: the real switcher clears the fake services
      clearIdentity: IdentitySwitcher(
        sentryWrapper: sentry,
        analyticsRepository: analytics,
        wrapper: wrapper,
      ).clearIdentity,
      signInScreen: signInScreen,
      clock: handlerClock,
      routerTimeout: const Duration(seconds: 1),
    );
    // ignore: no_direct_instantiation, reason: the intent of the sign-out the app starts is shared state
    signOutIntent = PendingSignOutIntent();
    // ignore: no_direct_instantiation, reason: recovery runs on fakes with the real delete routine
    final recovery = StartUpRecovery(
      ownerRecords: ownerRecords,
      deleteService: deleteService,
      wrapper: wrapper,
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
    // ignore: no_direct_instantiation, reason: the service under test is built from its collaborators
    buildService = () => AuthEventService(
      wrapper: wrapper,
      queue: queue,
      state: state,
      signInCheck: check,
      signOutHandler: signOutHandler,
      signOutIntent: signOutIntent,
      recovery: recovery,
    );
    service = buildService();
  });

  tearDown(() {
    service.dispose();
    state.dispose();
  });

  group('AuthEventService', () {
    for (final reason in supabase.SignOutReason.values) {
      test('a sign-out by ${reason.name} leaves no user on Sentry and '
          'analytics', () async {
        final signedIn = expectLater(
          state.changes,
          emitsThrough(const FinishedFor('user-a')),
        );
        signIn('user-a');
        await signedIn;
        await sentry.setUser('user-a');
        await sentry.addBreadcrumb(
          message: 'tapped a button',
          level: SentryEventLevel.info,
        );
        await analytics.identify(
          userId: 'user-a',
          properties: const AnalyticsUserProperties(),
        );
        analytics.callSequence.clear();
        final signedOut = expectLater(
          state.changes,
          emitsThrough(const FinishedNobodySignedIn()),
        );

        wrapper.endSessionBecause(reason);
        await signedOut;

        expect(sentry.userId, isNull);
        expect(analytics.callSequence, ['reset']);
        expect(
          sentry.breadcrumbs.where((b) => b.message == 'tapped a button'),
          isEmpty,
        );
      });
    }

    test('a fresh sign-in finishes for that user with the module added and '
        'PowerSync connected', () async {
      final finished = expectLater(
        state.changes,
        emitsInOrder([const Checking(), const FinishedFor('user-a')]),
      );

      signIn('user-a');
      await finished;

      expect(sessionService.isActive, isTrue);
      expect(powerSync.connectCallCount, 1);
      expect(ownerRecords.record, OwnerRecord(userId: 'user-a'));
    });

    test('a first event with nobody signed in finishes with nobody', () async {
      final finished = expectLater(
        state.changes,
        emitsInOrder([const Checking(), const FinishedNobodySignedIn()]),
      );

      wrapper.setCurrentUser(null);
      await finished;

      expect(sessionService.isActive, isFalse);
    });

    test('a restored session with no owner record is signed out and ends with '
        'nobody signed in', () async {
      final finished = expectLater(
        state.changes,
        emitsThrough(const FinishedNobodySignedIn()),
      );

      signIn('user-a', event: supabase.AuthChangeEvent.initialSession);
      await finished;

      expect(wrapper.currentSession, isNull);
      expect(powerSync.connectCallCount, 0);
      expect(syncedData.deleteCallCount, 1);
      expect(ownerRecords.record, isNull);
    });

    test('two accounts on one phone: the second sign-in goes back to checking '
        'at once, deletes the first account\'s data and finishes for the '
        'second', () async {
      final firstFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );
      signIn('user-a');
      await firstFinished;

      final secondFinished = expectLater(
        state.changes,
        emitsInOrder([
          const FinishedFor('user-a'),
          const Checking(),
          const FinishedFor('user-b'),
        ]),
      );
      signIn('user-b');
      await secondFinished;

      expect(syncedData.deleteCallCount, 2);
      expect(ownerRecords.record, OwnerRecord(userId: 'user-b'));
      expect(identityResets, 1);
      expect(sessionService.endCount, 1);
    });

    test('an event for a different user disconnects PowerSync before the event '
        'is handled', () async {
      final firstFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );
      signIn('user-a');
      await firstFinished;
      final connectGate = Completer<void>();
      powerSync.connectGate = connectGate;

      signIn('user-b');

      expect(powerSync.disconnectKeepingDataCallCount, 1);
      expect(powerSync.connectCallCount, 1);
      connectGate.complete();
    });

    test('the first sign-in and a token renewal for the same user disconnect '
        'nothing', () async {
      final firstFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );
      signIn('user-a');
      await firstFinished;

      signIn('user-a', event: supabase.AuthChangeEvent.tokenRefreshed);
      await queue.enqueue(
        eventNumber: queue.numberNextEvent(),
        item: (run) async {},
        settle: (outcome) async {},
      );

      expect(powerSync.disconnectKeepingDataCallCount, 0);
    });

    test('a different user who signs in while the connect runs stops that '
        'connection', () async {
      powerSync.connectGate = Completer<void>();
      signIn('user-a');
      await powerSync.connectStarted.future;
      signIn('user-b');
      ownerRecords.shouldReadUnknown = true;
      final blocked = expectLater(
        state.changes,
        emitsThrough(const Blocked('user-b')),
      );

      powerSync.connectGate!.complete();
      await blocked;

      expect(powerSync.disconnectMarkingRowsForClearCallCount, 1);
      expect(powerSync.disconnectKeepingDataCallCount, 0);
      expect(check.activeModuleUserId, isNull);
    });

    test('a failed disconnect does not stop the check', () async {
      final firstFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );
      signIn('user-a');
      await firstFinished;
      powerSync.shouldThrowOnDisconnect = true;
      final secondFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-b')),
      );

      signIn('user-b');
      await secondFinished;

      expect(ownerRecords.record, OwnerRecord(userId: 'user-b'));
    });

    test('a token renewal for the same user changes nothing', () async {
      final firstFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );
      signIn('user-a');
      await firstFinished;
      final seen = <CheckState>[];
      final subscription = state.changes.listen(seen.add);

      signIn('user-a', event: supabase.AuthChangeEvent.tokenRefreshed);
      await service.idle;
      await subscription.cancel();

      expect(seen, [const FinishedFor('user-a')]);
      expect(powerSync.connectCallCount, 1);
      expect(syncedData.deleteCallCount, 1);
    });

    test('two token renewals with different tokens are both handled', () async {
      final firstFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );
      signIn('user-a');
      await firstFinished;

      wrapper.renewAccessToken('token-1');
      wrapper.renewAccessToken('token-2');
      await service.idle;

      expect(queue.newestEventNumber, 3);
    });

    test('a replayed event is handled once', () async {
      ownerRecords.seed(OwnerRecord(userId: 'user-a'));
      final finished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );

      signIn('user-a');
      wrapper.replayLastAuthEvent();
      await finished;

      expect(queue.newestEventNumber, 1);
      expect(powerSync.connectCallCount, 1);
    });

    test('an event that arrives while a check runs waits, and the state '
        'finishes only after the newest event is handled', () async {
      ownerRecords.seed(OwnerRecord(userId: 'user-a'));
      powerSync.connectGate = Completer<void>();
      final seen = <CheckState>[];
      final subscription = state.changes.listen(seen.add);
      final finished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );

      signIn('user-a', event: supabase.AuthChangeEvent.initialSession);
      await powerSync.connectStarted.future;
      signIn('user-a', event: supabase.AuthChangeEvent.tokenRefreshed);
      powerSync.connectGate!.complete();
      await finished;
      await subscription.cancel();

      expect(seen, [const Checking(), const FinishedFor('user-a')]);
      expect(powerSync.connectCallCount, 1);
    });

    test(
      'a run that times out blocks the state and removes the module',
      () async {
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));
        powerSync.connectGate = Completer<void>();
        final blocked = expectLater(
          state.changes,
          emitsThrough(const Blocked('user-a')),
        );

        signIn('user-a', event: supabase.AuthChangeEvent.initialSession);
        await blocked;

        expect(sessionService.isActive, isFalse);
      },
    );

    test('while blocked an event for the same user starts no check', () async {
      ownerRecords.seed(OwnerRecord(userId: 'user-a'));
      powerSync.shouldThrowOnConnect = true;
      final blocked = expectLater(
        state.changes,
        emitsThrough(const Blocked('user-a')),
      );
      signIn('user-a', event: supabase.AuthChangeEvent.initialSession);
      await blocked;
      final connectsWhenBlocked = powerSync.connectCallCount;

      signIn('user-a', event: supabase.AuthChangeEvent.tokenRefreshed);
      await service.idle;

      expect(powerSync.connectCallCount, connectsWhenBlocked);
      expect(state.value, const Blocked('user-a'));
    });

    test(
      'a password recovery with no owner record keeps the user signed in',
      () async {
        final finished = expectLater(
          state.changes,
          emitsThrough(const FinishedFor('user-a')),
        );

        signIn('user-a', event: supabase.AuthChangeEvent.passwordRecovery);
        await finished;

        expect(wrapper.currentSession, isNotNull);
        expect(ownerRecords.record, OwnerRecord(userId: 'user-a'));
      },
    );

    test('once a restart is required later events start no check', () async {
      state.requireRestart();

      signIn('user-a');
      await service.idle;

      expect(powerSync.connectCallCount, 0);
      expect(state.value, const RestartRequired());
    });

    test(
      'a logout deletes the local data and ends with nobody signed in',
      () async {
        final firstFinished = expectLater(
          state.changes,
          emitsThrough(const FinishedFor('user-a')),
        );
        signIn('user-a');
        await firstFinished;
        final deletesBeforeLogout = syncedData.deleteCallCount;
        final signedOut = expectLater(
          state.changes,
          emitsThrough(const FinishedNobodySignedIn()),
        );

        wrapper.setCurrentUser(null);
        await signedOut;

        expect(syncedData.deleteCallCount, deletesBeforeLogout + 1);
      },
    );

    test('a session that ended without a logout and was already replaced by '
        'a newer sign-in is left to that sign-in', () async {
      final firstFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );
      signIn('user-a');
      await firstFinished;
      final deletesBefore = syncedData.deleteCallCount;
      final secondFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-b')),
      );

      wrapper.endSessionBecause(supabase.SignOutReason.sessionExpired);
      signIn('user-b');
      await secondFinished;

      expect(syncedData.deleteCallCount, deletesBefore + 1);
      expect(ownerRecords.record, OwnerRecord(userId: 'user-b'));
    });

    test('a logout still deletes the local data when the same user signed in '
        'again before the sign-out ran', () async {
      powerSync.connectGate = Completer<void>();
      signIn('user-a');
      await powerSync.connectStarted.future;
      final deletesBeforeLogout = syncedData.deleteCallCount;
      final secondFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );

      wrapper.setCurrentUser(null);
      signIn('user-a');
      powerSync.connectGate!.complete();
      await secondFinished;

      expect(syncedData.deleteCallCount, greaterThan(deletesBeforeLogout));
    });

    test('a sign-out the app tagged handled does nothing, and a tag works '
        'once', () async {
      final firstFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );
      signIn('user-a');
      await firstFinished;
      final deletesBefore = syncedData.deleteCallCount;
      signOutIntent.set(SignOutIntent.handled);
      final nobody = expectLater(
        state.changes,
        emitsThrough(const FinishedNobodySignedIn()),
      );

      wrapper.setCurrentUser(null);
      await nobody;

      expect(syncedData.deleteCallCount, deletesBefore);
      expect(signOutIntent.take(), isNull);
    });

    test('a sign-in event leaves the tag of a sign-out that is still to '
        'come', () async {
      signOutIntent.set(SignOutIntent.handled);
      final finished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );

      signIn('user-a');
      await finished;

      expect(signOutIntent.take(), SignOutIntent.handled);
    });

    test('a sign-out the app tagged keep keeps the data even though the '
        'reason is a logout', () async {
      final firstFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );
      signIn('user-a');
      await firstFinished;
      final deletesBefore = syncedData.deleteCallCount;
      signOutIntent.set(SignOutIntent.keep);
      final nobody = expectLater(
        state.changes,
        emitsThrough(const FinishedNobodySignedIn()),
      );

      wrapper.setCurrentUser(null);
      await nobody;

      expect(syncedData.deleteCallCount, deletesBefore);
      expect(ownerRecords.record!.signOutDate, handlerClock.now().toUtc());
    });

    test('the same user signing in again after an expired session connects '
        'PowerSync again', () async {
      final firstFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );
      signIn('user-a');
      await firstFinished;
      final signedOut = expectLater(
        state.changes,
        emitsThrough(const FinishedNobodySignedIn()),
      );
      wrapper.endSessionBecause(supabase.SignOutReason.sessionExpired);
      await signedOut;
      final signedInAgain = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );

      signIn('user-a', event: supabase.AuthChangeEvent.tokenRefreshed);
      await signedInAgain;

      expect(powerSync.connectCallCount, 2);
      expect(check.activeModuleUserId, 'user-a');
    });

    test(
      'a failed check for the user already connected blocks the state',
      () async {
        final firstFinished = expectLater(
          state.changes,
          emitsThrough(const FinishedFor('user-a')),
        );
        signIn('user-a');
        await firstFinished;
        ownerRecords.shouldReadUnknown = true;
        final blocked = expectLater(
          state.changes,
          emitsThrough(const Blocked('user-a')),
        );

        signIn('user-a', event: supabase.AuthChangeEvent.passwordRecovery);
        await blocked;
      },
    );

    test('an event for a user that arrives while another user is being '
        'checked leaves the settling to the newest event', () async {
      ownerRecords.seed(OwnerRecord(userId: 'user-a'));
      final connectGate = Completer<void>();
      powerSync.connectGate = connectGate;
      final seen = <CheckState>[];
      final subscription = state.changes.listen(seen.add);
      final finished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-b')),
      );

      signIn('user-a', event: supabase.AuthChangeEvent.initialSession);
      signIn('user-b');
      connectGate.complete();
      await finished;
      await subscription.cancel();

      expect(seen, [const Checking(), const FinishedFor('user-b')]);
    });

    test('an event for the same user whose module was removed goes back to '
        'checking and adds the module again', () async {
      final firstFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );
      signIn('user-a');
      await firstFinished;
      sessionService.endSession();
      final again = expectLater(
        state.changes,
        emitsInOrder([
          const FinishedFor('user-a'),
          const Checking(),
          const FinishedFor('user-a'),
        ]),
      );

      signIn('user-a', event: supabase.AuthChangeEvent.tokenRefreshed);
      await again;

      expect(sessionService.isActive, isTrue);
    });

    test('a sign-out stops syncing once, for the handler, and not for a '
        'different user', () async {
      final firstFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );
      signIn('user-a');
      await firstFinished;
      final signedOut = expectLater(
        state.changes,
        emitsThrough(const FinishedNobodySignedIn()),
      );

      wrapper.setCurrentUser(null);
      await signedOut;

      expect(powerSync.disconnectKeepingDataCallCount, 1);
    });

    test('an unreadable owner record does not block a token renewal for the '
        'connected user', () async {
      final firstFinished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );
      signIn('user-a');
      await firstFinished;
      ownerRecords.shouldReadUnknown = true;

      signIn('user-a', event: supabase.AuthChangeEvent.tokenRefreshed);
      await queue.enqueue(
        eventNumber: queue.numberNextEvent(),
        item: (run) async {},
        settle: (outcome) async {},
      );

      expect(state.value, const FinishedFor('user-a'));
    });

    test(
      'an event for another user that is dropped because the session flipped '
      'back leaves the first user connected again',
      () async {
        final firstFinished = expectLater(
          state.changes,
          emitsThrough(const FinishedFor('user-a')),
        );
        signIn('user-a');
        await firstFinished;
        ownerRecords.afterRead = () {
          ownerRecords.afterRead = null;
          wrapper.setCurrentUser(user('user-a'));
        };
        final settledAgain = expectLater(
          state.changes,
          emitsInOrder([
            const FinishedFor('user-a'),
            const Checking(),
            const FinishedFor('user-a'),
          ]),
        );

        signIn('user-b');
        await settledAgain;

        expect(powerSync.disconnectKeepingDataCallCount, 1);
        expect(powerSync.connectCallCount, 2);
      },
    );

    test(
      'an event with the same user and token but another kind is handled',
      () async {
        final firstFinished = expectLater(
          state.changes,
          emitsThrough(const FinishedFor('user-a')),
        );
        signIn('user-a');
        await firstFinished;

        signIn('user-a', event: supabase.AuthChangeEvent.userUpdated);
        await queue.enqueue(
          eventNumber: queue.numberNextEvent(),
          item: (run) async {},
          settle: (outcome) async {},
        );

        expect(queue.newestEventNumber, 3);
      },
    );

    test('once disposed it handles no more events', () async {
      service.dispose();
      final delivered = wrapper.onAuthStateChange.first;

      signIn('user-a');
      await delivered;

      expect(queue.newestEventNumber, 0);
      expect(state.value, const Checking());
    });

    test('a failed check blocks the state for the signed-in user', () async {
      ownerRecords.shouldReadUnknown = true;
      final blocked = expectLater(
        state.changes,
        emitsThrough(const Blocked('user-a')),
      );

      signIn('user-a');
      await blocked;

      expect(syncedData.deleteCallCount, 0);
      expect(sessionService.isActive, isFalse);
    });

    test('a stream error is logged and does not stop later events', () async {
      wrapper.emitAuthStateError('network down');
      final finished = expectLater(
        state.changes,
        emitsThrough(const FinishedFor('user-a')),
      );

      signIn('user-a');
      await finished;

      expect(unstoppedRuns, 0);
    });

    group('start-up recovery', () {
      const logoutFlag = PendingDelete.logoutOrNoOwnerRecord();

      Future<void> restartWith(void Function() arrange) async {
        service.dispose();
        arrange();
        service = buildService();
        await queue.enqueueWithoutEvent(
          item: (run) async {},
          settle: (outcome) async {},
        );
      }

      test(
        'finishes a delete a crash stopped before the first event',
        () async {
          await restartWith(
            () => ownerRecords.seed(
              OwnerRecord(userId: 'user-a', pendingDelete: logoutFlag),
            ),
          );

          expect(syncedData.deleteCallCount, 1);
          expect(ownerRecords.record, isNull);
        },
      );

      test('signs out a saved session that has a logout flag and deletes '
          'once, and the sign-out event it causes does nothing more', () async {
        await restartWith(() {
          ownerRecords.seed(
            OwnerRecord(userId: 'user-a', pendingDelete: logoutFlag),
          );
          wrapper.setCurrentUser(user('user-a'));
          wrapper.seedSavedSession(_savedSessionOf('user-a'));
        });
        await service.idle;

        expect(syncedData.deleteCallCount, 1);
        expect(ownerRecords.record, isNull);
      });

      test('sets no finished value when it succeeds', () async {
        await restartWith(() => ownerRecords.seed(OwnerRecord(userId: 'a')));

        expect(state.value, const Checking());
      });

      test('blocks the state for the signed-in user when it fails with a '
          'session present', () async {
        await restartWith(() {
          ownerRecords.seed(
            OwnerRecord(userId: 'user-a', pendingDelete: logoutFlag),
          );
          wrapper.setCurrentUser(user('user-a'));
          wrapper.seedSavedSession(_savedSessionOf('user-a'));
          wrapper.shouldThrowOnSignOut = true;
        });

        expect(state.value, const Blocked('user-a'));
      });

      test('finishes with nobody signed in when it fails and no session is '
          'present', () async {
        await restartWith(() {
          ownerRecords.seed(
            OwnerRecord(userId: 'user-a', pendingDelete: logoutFlag),
          );
          wrapper.shouldFailReadSavedSession = true;
        });

        expect(state.value, const FinishedNobodySignedIn());
        expect(syncedData.deleteCallCount, 0);
      });

      test('a failed recovery leaves the state at checking when an auth event '
          'is already waiting, and that event settles it', () async {
        service.dispose();
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));
        ownerRecords.shouldReadUnknown = true;
        ownerRecords.afterRead = () {
          ownerRecords.afterRead = null;
          ownerRecords.shouldReadUnknown = false;
        };
        final seen = <CheckState>[];
        final subscription = state.changes.listen(seen.add);
        service = buildService();
        final finished = expectLater(
          state.changes,
          emitsThrough(const FinishedFor('user-a')),
        );

        signIn('user-a');
        await finished;
        await subscription.cancel();

        expect(seen, [const Checking(), const FinishedFor('user-a')]);
      });

      test('blocks the state when the owner record cannot be read, even with '
          'no session', () async {
        await restartWith(() => ownerRecords.shouldReadUnknown = true);

        expect(state.value, const Blocked(null));
      });

      test(
        'finishes with nobody signed in when the owner record cannot be read '
        'and the first event is already waiting',
        () async {
          service.dispose();
          ownerRecords.seed(OwnerRecord(userId: 'user-a'));
          ownerRecords.shouldReadUnknown = true;
          final finished = expectLater(
            state.changes,
            emitsThrough(const FinishedNobodySignedIn()),
          );
          service = buildService();

          wrapper.setCurrentUser(null);
          await finished;

          expect(state.value, const FinishedNobodySignedIn());
        },
      );

      test('blocks the state when a sign-in finds the owner record still '
          'unreadable after the login screen showed', () async {
        service.dispose();
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));
        ownerRecords.shouldReadUnknown = true;
        final nobody = expectLater(
          state.changes,
          emitsThrough(const FinishedNobodySignedIn()),
        );
        service = buildService();
        wrapper.setCurrentUser(null);
        await nobody;
        final blocked = expectLater(
          state.changes,
          emitsThrough(const Blocked('user-b')),
        );

        signIn('user-b');
        await blocked;

        expect(state.value, const Blocked('user-b'));
      });

      test(
        'runs again at the start of the next item after it failed',
        () async {
          await restartWith(() {
            ownerRecords.seed(
              OwnerRecord(userId: 'user-a', pendingDelete: logoutFlag),
            );
            wrapper.shouldFailReadSavedSession = true;
          });
          wrapper.shouldFailReadSavedSession = false;
          final finished = expectLater(
            state.changes,
            emitsThrough(const FinishedFor('user-b')),
          );

          signIn('user-b');
          await finished;

          expect(wrapper.getMethodCallsFor('readSavedSession'), hasLength(2));
          expect(ownerRecords.record, OwnerRecord(userId: 'user-b'));
        },
      );

      test(
        'a retry never signs out the user who signed in since the failure',
        () async {
          await restartWith(() {
            ownerRecords.seed(
              OwnerRecord(userId: 'user-a', pendingDelete: logoutFlag),
            );
            wrapper.shouldFailReadSavedSession = true;
          });
          wrapper.shouldFailReadSavedSession = false;
          wrapper.seedSavedSession(_savedSessionOf('user-b'));
          final finished = expectLater(
            state.changes,
            emitsThrough(const FinishedFor('user-b')),
          );

          signIn('user-b');
          await finished;

          expect(wrapper.getMethodCallsFor('signOut'), isEmpty);
          expect(wrapper.currentUser, isNotNull);
          expect(wrapper.currentUser!.id, 'user-b');
          expect(ownerRecords.record, OwnerRecord(userId: 'user-b'));
        },
      );

      test('does not run again once it succeeded', () async {
        await restartWith(() {});
        final finished = expectLater(
          state.changes,
          emitsThrough(const FinishedFor('user-b')),
        );

        signIn('user-b');
        await finished;

        expect(wrapper.getMethodCallsFor('readSavedSession'), hasLength(0));
      });
    });

    group('Supabase\'s first event with no session but a saved value', () {
      test(
        'a value that cannot be read as a session is removed, the date '
        'is saved, nothing is cleared and the state finishes with nobody',
        () async {
          ownerRecords.seed(OwnerRecord(userId: 'user-a'));
          wrapper.seedSavedSession('{broken');
          final finished = expectLater(
            state.changes,
            emitsThrough(const FinishedNobodySignedIn()),
          );

          wrapper.emitInitialSessionWithoutSession();
          await finished;

          expect(await wrapper.readSavedSession(), isA<SavedSessionAbsent>());
          expect(_signOutDateOf(ownerRecords), isNotNull);
          expect(powerSync.clearCallCount, 0);
          expect(syncedData.deleteCallCount, 0);
        },
      );

      test(
        'a value that reads fine blocks the state and signs nobody out',
        () async {
          ownerRecords.seed(OwnerRecord(userId: 'user-a'));
          wrapper.seedSavedSession(_savedSessionOf('user-a'));
          final blocked = expectLater(
            state.changes,
            emitsThrough(const Blocked(null)),
          );

          wrapper.emitInitialSessionWithoutSession();
          await blocked;

          expect(await wrapper.readSavedSession(), isA<SavedSessionFound>());
          expect(wrapper.getMethodCallsFor('signOut'), isEmpty);
          expect(ownerRecords.writes, isEmpty);
        },
      );

      test('a failed read in the recovery retry on a later event without a '
          'session finishes with nobody', () async {
        service.dispose();
        ownerRecords.seed(OwnerRecord(userId: 'user-a'));
        wrapper.shouldFailReadSavedSession = true;
        service = buildService();
        final finished = expectLater(
          state.changes,
          emitsThrough(const FinishedNobodySignedIn()),
        );

        wrapper.setCurrentUser(null);
        await finished;
      });

      test('a failed read blocks the state', () async {
        wrapper.seedSavedSession('{broken');
        wrapper.shouldFailReadSavedSession = true;
        final blocked = expectLater(
          state.changes,
          emitsThrough(const Blocked(null)),
        );

        wrapper.emitInitialSessionWithoutSession();
        await blocked;

        expect(wrapper.getMethodCallsFor('removeSavedSession'), isEmpty);
      });

      test('a logout flag and a value that is not a session: the delete runs '
          'at start-up and the first event only removes the value', () async {
        service.dispose();
        ownerRecords.seed(
          OwnerRecord(
            userId: 'user-a',
            pendingDelete: const PendingDelete.logoutOrNoOwnerRecord(),
          ),
        );
        wrapper.seedSavedSession('{broken');
        service = buildService();
        final finished = expectLater(
          state.changes,
          emitsThrough(const FinishedNobodySignedIn()),
        );

        wrapper.emitInitialSessionWithoutSession();
        await finished;

        expect(syncedData.deleteCallCount, 1);
        expect(ownerRecords.record, isNull);
        expect(await wrapper.readSavedSession(), isA<SavedSessionAbsent>());
      });

      test(
        'a failed read blocks the state even when an owner record exists',
        () async {
          service.dispose();
          ownerRecords.seed(OwnerRecord(userId: 'user-a'));
          wrapper.shouldFailReadSavedSession = true;
          service = buildService();
          final blocked = expectLater(
            state.changes,
            emitsThrough(const Blocked(null)),
          );

          wrapper.emitInitialSessionWithoutSession();
          await blocked;

          expect(syncedData.deleteCallCount, 0);
          expect(ownerRecords.writes, isEmpty);
        },
      );

      test(
        'no saved value finishes with nobody and leaves the data to the next sign-in',
        () async {
          final finished = expectLater(
            state.changes,
            emitsThrough(const FinishedNobodySignedIn()),
          );

          wrapper.emitInitialSessionWithoutSession();
          await finished;

          expect(syncedData.deleteCallCount, 0);
        },
      );

      test('a sign-out event with a leftover value is not treated as a first '
          'event', () async {
        wrapper.seedSavedSession('{broken');
        final finished = expectLater(
          state.changes,
          emitsThrough(const FinishedNobodySignedIn()),
        );

        wrapper.setCurrentUser(null);
        await finished;

        expect(wrapper.getMethodCallsFor('removeSavedSession'), isEmpty);
      });
    });
  });
}
