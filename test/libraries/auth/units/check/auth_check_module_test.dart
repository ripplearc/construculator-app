import 'dart:async';

import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/auth/check/auth_check_module.dart';
import 'package:construculator/libraries/auth/check/auth_event_service.dart';
import 'package:construculator/libraries/auth/check/blocked_recovery_impl.dart';
import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/interfaces/blocked_recovery.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/retry_attempts.dart';
import 'package:construculator/libraries/auth/check/sign_in_check.dart';
import 'package:construculator/libraries/auth/check/sign_out_counts_reporting_service.dart';
import 'package:construculator/libraries/auth/check/start_up_recovery.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database.dart';
import 'package:construculator/libraries/storage/testing/fake_owner_record_storage_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';

class _TestModule extends Module {
  final AppBootstrap bootstrap;
  _TestModule(this.bootstrap);

  @override
  List<Module> get imports => [
    AuthCheckModule(bootstrap, actionTimeout: const Duration(milliseconds: 50)),
  ];
}

void main() {
  group('AuthCheckModule', () {
    setUp(() {
      final bootstrap = FakeAppBootstrapFactory.create(
        supabaseWrapper: FakeSupabaseWrapper(clock: FakeClockImpl()),
        powerSyncDatabase: FakePowerSyncDatabase(),
        ownerRecordStorage: FakeOwnerRecordStorageService(),
      );
      Modular.init(_TestModule(bootstrap));
      addTearDown(Modular.destroy);
    });

    test('resolves the blocked recovery', () {
      expect(Modular.get<BlockedRecovery>(), isA<BlockedRecoveryImpl>());
    });

    test('shares one check and one recovery', () {
      expect(Modular.get<SignInCheck>(), same(Modular.get<SignInCheck>()));
      expect(
        Modular.get<StartUpRecovery>(),
        same(Modular.get<StartUpRecovery>()),
      );
    });

    test('a retry waits behind an item on the shared queue', () async {
      Modular.get<CheckFinishedState>().settle(
        result: const Blocked('user-a'),
        isNewestEvent: true,
      );
      final gate = Completer<void>();
      unawaited(
        Modular.get<AuthEventQueue>().enqueueWithoutEvent(
          item: (_) => gate.future,
          settle: (_) async {},
        ),
      );
      var retryDone = false;
      final retry = Modular.get<BlockedRecovery>().retry()
        ..then((_) => retryDone = true);
      await Future<void>.value();
      expect(retryDone, isFalse);

      gate.complete();
      await retry;

      expect(retryDone, isTrue);
    });

    test('a run the queue finds still hung asks for a restart through the '
        'handler the module wires', () async {
      final queue = Modular.get<AuthEventQueue>();
      final hungAction = Completer<void>();
      addTearDown(hungAction.complete);
      await queue.enqueueWithoutEvent(
        item: (run) => run.step(() => hungAction.future),
        settle: (_) async {},
      );

      await Future.wait([
        for (var i = 0; i < 3; i++)
          queue.enqueueWithoutEvent(item: (_) async {}, settle: (_) async {}),
      ]);

      expect(Modular.get<CheckFinishedState>().value, const RestartRequired());
      final attempts = Modular.get<RetryAttempts>();
      await Future.doWhile(() async => !await attempts.hasHungRuns());
      expect(await attempts.hasHungRuns(), isTrue);
    });

    test('provides the reporting service as one shared instance', () {
      final service = Modular.get<SignOutCountsReportingService>();

      expect(Modular.get<SignOutCountsReportingService>(), same(service));
    });

    test('resolves the auth event service', () {
      expect(Modular.get<AuthEventService>(), isA<AuthEventService>());
    });
  });
}
