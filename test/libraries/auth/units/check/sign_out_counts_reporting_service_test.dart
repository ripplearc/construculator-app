import 'dart:async';

import 'package:construculator/libraries/analytics/testing/fake_analytics_repository.dart';
import 'package:construculator/libraries/auth/check/auth_check_module.dart';
import 'package:construculator/libraries/auth/check/check_finished_state_impl.dart';
import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/sign_out_counts_reporting_service.dart';
import 'package:construculator/libraries/consent/domain/entities/consent_status_entity.dart';
import 'package:construculator/libraries/consent/domain/entities/consent_version_entity.dart';
import 'package:construculator/libraries/consent/domain/types/consent_types.dart';
import 'package:construculator/libraries/consent/domain/usecases/watch_consent_status_usecase.dart';
import 'package:construculator/libraries/consent/testing/fake_consent_repository.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_owner_record_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/sign_out_counts_test_helpers.dart';

class _TestModule extends Module {
  final AuthCheckModule _authCheckModule;

  _TestModule(this._authCheckModule);

  @override
  List<Module> get imports => [_authCheckModule];
}

void main() {
  group('SignOutCountsReportingService', () {
    late FakeDeviceSpaceStorageService deviceSpace;
    late FakeConsentRepository consent;
    late FakeAnalyticsRepository analytics;
    late CheckFinishedStateImpl state;
    late List<StreamController<ConsentStatus>> consentStreams;
    late SignOutCountsReportingService service;

    final termsOutdated = ConsentOutdated(
      acceptedVersion: 1,
      requiredVersion: ConsentVersion(
        id: 'v2',
        consentType: ConsentType.termsAndPrivacy,
        version: 2,
        documentUrl: 'https://example.com/v2',
        publishedAt: DateTime.utc(2026, 1, 1),
      ),
    );

    StreamController<ConsentStatus> nextConsentStream() {
      final controller = StreamController<ConsentStatus>();
      consentStreams.add(controller);
      return controller;
    }

    void finishFor(String userId) =>
        state.settle(result: FinishedFor(userId), isNewestEvent: true);

    Future<void> setCount(DeviceSetting setting, int count) =>
        deviceSpace.saveSetting<int>(setting, count);

    setUp(() {
      deviceSpace = FakeDeviceSpaceStorageService();
      consent = FakeConsentRepository();
      analytics = FakeAnalyticsRepository();
      consentStreams = [];
      consent.statusStreamFactory = () => nextConsentStream().stream;
    });

    void start() {
      // ignore: no_direct_instantiation, reason: the real state runs inside fakeAsync so its stream runs on the fake clock
      state = CheckFinishedStateImpl();
      // ignore: no_direct_instantiation, reason: the service under test is built from its collaborators, inside fakeAsync so its streams run on the fake clock
      service = SignOutCountsReportingService(
        counts: buildSignOutCountsService(deviceSpace),
        // ignore: no_direct_instantiation, reason: the real use case runs over the fake consent repository
        watchConsentStatus: WatchConsentStatusUseCase(consent),
        analytics: analytics,
        state: state,
      );
    }

    tearDown(() async {
      await service.dispose();
      for (final controller in consentStreams) {
        await controller.close();
      }
    });

    test('sends the three counts as ranges once consent is satisfied', () {
      fakeAsync((async) {
        start();
        unawaited(setCount(DeviceSetting.ownerChangeCount, 1));
        unawaited(setCount(DeviceSetting.noOwnerRecordSignOutCount, 3));
        unawaited(setCount(DeviceSetting.unsentEditsDeletedCount, 25));
        async.flushMicrotasks();

        finishFor('user-1');
        async.flushMicrotasks();
        consentStreams.single.add(const ConsentSatisfied(1));
        async.flushMicrotasks();

        expect(analytics.trackedEvents.single.name, 'sign_out_counts_reported');
        expect(analytics.trackedEvents.single.properties, {
          'owner_changes': '1',
          'no_owner_record_sign_outs': '2-5',
          'unsent_edits_deleted': '21+',
        });
        expect(consentStreams.single.hasListener, isFalse);
      });
    });

    test('asks only about the terms and privacy acceptance', () {
      fakeAsync((async) {
        start();
        finishFor('user-1');
        async.flushMicrotasks();

        expect(consent.watchRequests, [ConsentType.termsAndPrivacy]);
      });
    });

    test('sends nothing before a check has finished', () {
      fakeAsync((async) {
        start();
        async.flushMicrotasks();

        expect(consent.watchRequests, isEmpty);
        expect(analytics.trackedEvents, isEmpty);
      });
    });

    test('sends nothing when nobody is signed in', () {
      fakeAsync((async) {
        start();
        state.settle(
          result: const FinishedNobodySignedIn(),
          isNewestEvent: true,
        );
        async.flushMicrotasks();

        expect(consent.watchRequests, isEmpty);
      });
    });

    test('waits while the acceptance is not known yet', () {
      fakeAsync((async) {
        start();
        finishFor('user-1');
        async.flushMicrotasks();
        consentStreams.single.add(ConsentIndeterminate(ConsentType.termsAndPrivacy));
        async.flushMicrotasks();
        expect(analytics.trackedEvents, isEmpty);

        consentStreams.single.add(const ConsentSatisfied(1));
        async.flushMicrotasks();

        expect(analytics.trackedEvents, hasLength(1));
      });
    });

    test('sends nothing for consent that is outdated', () {
      fakeAsync((async) {
        start();
        finishFor('user-1');
        async.flushMicrotasks();
        consentStreams.single.add(termsOutdated);
        async.flushMicrotasks();

        expect(analytics.trackedEvents, isEmpty);
      });
    });

    test('sends nothing for consent that was never given', () {
      fakeAsync((async) {
        start();
        finishFor('user-1');
        async.flushMicrotasks();
        consentStreams.single.add(
          ConsentNeverGiven(
            ConsentVersion(
              id: 'v1',
              consentType: ConsentType.termsAndPrivacy,
              version: 1,
              documentUrl: 'https://example.com/v1',
              publishedAt: DateTime.utc(2026, 1, 1),
            ),
          ),
        );
        async.flushMicrotasks();

        expect(analytics.trackedEvents, isEmpty);
      });
    });

    test('sends when consent is given after the check finished', () {
      fakeAsync((async) {
        start();
        finishFor('user-1');
        async.flushMicrotasks();
        consentStreams.single.add(termsOutdated);
        async.flushMicrotasks();
        consentStreams.single.add(const ConsentSatisfied(2));
        async.flushMicrotasks();

        expect(analytics.trackedEvents, hasLength(1));
      });
    });

    test('stops watching the first user when another check starts', () {
      fakeAsync((async) {
        start();
        finishFor('user-1');
        async.flushMicrotasks();
        state.sessionEventArrived(userId: 'user-2', sessionModuleAdded: false);
        async.flushMicrotasks();
        consentStreams.first.add(const ConsentSatisfied(1));
        async.flushMicrotasks();

        expect(analytics.trackedEvents, isEmpty);
        expect(consentStreams.first.hasListener, isFalse);
      });
    });

    test('sends once per app start, whoever signs in next', () {
      fakeAsync((async) {
        start();
        finishFor('user-1');
        async.flushMicrotasks();
        consentStreams.last.add(const ConsentSatisfied(1));
        async.flushMicrotasks();

        state.sessionEventArrived(userId: 'user-2', sessionModuleAdded: false);
        async.flushMicrotasks();
        finishFor('user-2');
        async.flushMicrotasks();
        consentStreams.last.add(const ConsentSatisfied(1));
        async.flushMicrotasks();

        expect(analytics.trackedEvents, hasLength(1));
      });
    });

    test('sends again after a send that failed', () {
      fakeAsync((async) {
        start();
        analytics.trackFailure = NetworkFailure();
        finishFor('user-1');
        async.flushMicrotasks();
        consentStreams.last.add(const ConsentSatisfied(1));
        async.flushMicrotasks();
        analytics.trackFailure = null;

        state.sessionEventArrived(userId: 'user-2', sessionModuleAdded: false);
        async.flushMicrotasks();
        finishFor('user-2');
        async.flushMicrotasks();
        consentStreams.last.add(const ConsentSatisfied(1));
        async.flushMicrotasks();

        expect(analytics.trackedEvents, hasLength(2));
      });
    });

    test('sends nothing when the counts cannot be read', () {
      fakeAsync((async) {
        start();
        deviceSpace.shouldThrowOnRead = true;
        finishFor('user-1');
        async.flushMicrotasks();
        consentStreams.last.add(const ConsentSatisfied(1));
        async.flushMicrotasks();

        expect(analytics.trackedEvents, isEmpty);
      });
    });

    test('sends again after a read that failed', () {
      fakeAsync((async) {
        start();
        deviceSpace.shouldThrowOnRead = true;
        finishFor('user-1');
        async.flushMicrotasks();
        consentStreams.last.add(const ConsentSatisfied(1));
        async.flushMicrotasks();
        deviceSpace.shouldThrowOnRead = false;

        state.sessionEventArrived(userId: 'user-2', sessionModuleAdded: false);
        async.flushMicrotasks();
        finishFor('user-2');
        async.flushMicrotasks();
        consentStreams.last.add(const ConsentSatisfied(1));
        async.flushMicrotasks();

        expect(analytics.trackedEvents, hasLength(1));
      });
    });

    test('opens no new watch once the counts were reported', () {
      fakeAsync((async) {
        start();
        finishFor('user-1');
        async.flushMicrotasks();
        consentStreams.last.add(const ConsentSatisfied(1));
        async.flushMicrotasks();
        state.sessionEventArrived(userId: 'user-2', sessionModuleAdded: false);
        async.flushMicrotasks();
        finishFor('user-2');
        async.flushMicrotasks();

        expect(consent.watchRequests, hasLength(1));
      });
    });

    test('keeps one watch when the same user finishes twice', () {
      fakeAsync((async) {
        start();
        finishFor('user-1');
        async.flushMicrotasks();
        finishFor('user-1');
        async.flushMicrotasks();

        expect(consent.watchRequests, hasLength(1));
      });
    });

    test('stops watching the consent of a user on dispose', () {
      fakeAsync((async) {
        start();
        finishFor('user-1');
        async.flushMicrotasks();
        unawaited(service.dispose());
        async.flushMicrotasks();
        consentStreams.single.add(const ConsentSatisfied(1));
        async.flushMicrotasks();

        expect(consentStreams.single.hasListener, isFalse);
        expect(analytics.trackedEvents, isEmpty);
      });
    });

    test('sends nothing after dispose', () {
      fakeAsync((async) {
        start();
        unawaited(service.dispose());
        finishFor('user-1');
        async.flushMicrotasks();

        expect(consent.watchRequests, isEmpty);
      });
    });

    test('keeps going after a consent stream error', () {
      fakeAsync((async) {
        start();
        finishFor('user-1');
        async.flushMicrotasks();
        consentStreams.last.addError(Exception('consent failed'));
        async.flushMicrotasks();

        state.sessionEventArrived(userId: 'user-2', sessionModuleAdded: false);
        async.flushMicrotasks();
        finishFor('user-2');
        async.flushMicrotasks();
        consentStreams.last.add(const ConsentSatisfied(1));
        async.flushMicrotasks();

        expect(analytics.trackedEvents, hasLength(1));
      });
    });
  });

  // Modular builds a module's exported singletons eagerly only on the first
  // Modular.init of a test process, so this stays the one Modular test here.
  group('AuthCheckModule registration of SignOutCountsReportingService', () {
    late FakeSupabaseWrapper fakeSupabase;

    setUp(() {
      fakeSupabase = FakeSupabaseWrapper(clock: FakeClockImpl());
      final bootstrap = FakeAppBootstrapFactory.create(
        supabaseWrapper: fakeSupabase,
        powerSyncDatabase: FakePowerSyncDatabase(),
        ownerRecordStorage: FakeOwnerRecordStorageService(),
      );
      // ignore: no_direct_instantiation, reason: the module under test is built from the fake bootstrap
      Modular.init(_TestModule(AuthCheckModule(bootstrap)));
    });

    tearDown(() {
      Modular.destroy();
      fakeSupabase.dispose();
    });

    test('starts the service with the app, before anything asks for it', () {
      fakeAsync((async) {
        final state = Modular.get<CheckFinishedState>();
        async.flushMicrotasks();
        expect(fakeSupabase.getMethodCallsFor('getInternalUserId'), isEmpty);

        state.settle(result: const FinishedFor('user-1'), isNewestEvent: true);
        async.flushMicrotasks();
        async.flushTimers();

        expect(fakeSupabase.getMethodCallsFor('getInternalUserId'), isNotEmpty);
      });
    });
  });
}
