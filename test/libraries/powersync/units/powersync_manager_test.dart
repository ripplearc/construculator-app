import 'dart:async';

import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_manager.dart';
import 'package:construculator/libraries/powersync/powersync_module.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/sentry_text_expectations.dart';

void main() {
  final fakeSupabase = FakeSupabaseWrapper(clock: FakeClockImpl());
  final fakeDatabase = FakePowerSyncDatabase();
  final bootstrap = FakeAppBootstrapFactory.create(
    supabaseWrapper: fakeSupabase,
    powerSyncDatabase: fakeDatabase,
  );

  setUpAll(() => Modular.init(_PowerSyncTestModule(bootstrap)));

  tearDownAll(() {
    Modular.destroy();
    fakeSupabase.dispose();
  });

  setUp(() {
    // A new manager for every test, so no connection state carries over.
    Modular.dispose<PowerSyncManager>();
    fakeSupabase.reset();
    fakeDatabase.reset();
  });

  PowerSyncManager startManager() => Modular.get<PowerSyncManager>();

  PowerSyncBackendConnector moduleConnector() =>
      Modular.get<PowerSyncBackendConnector>();

  group('PowerSyncManager', () {
    test('exposes the database opened during bootstrap', () {
      final manager = startManager();

      expect(manager.database, same(fakeDatabase));
    });

    test(
      'does not connect or clear on its own, whatever the auth events',
      () async {
        final manager = startManager();
        fakeSupabase.setCurrentUser(
          FakeUser(
            id: 'user-1',
            email: 'user@example.com',
            createdAt: '2000-01-01T00:00:00.000Z',
          ),
        );
        fakeSupabase.setCurrentUser(null);

        await manager.disconnectKeepingData();

        expect(fakeDatabase.connectCallCount, 0);
        expect(fakeDatabase.disconnectAndClearCallCount, 0);
      },
    );

    test('connects with the module connector when asked', () async {
      final manager = startManager();

      await manager.connect();

      expect(fakeDatabase.connectCallCount, 1);
      expect(fakeDatabase.lastConnector, same(moduleConnector()));
    });

    test('does not establish duplicate connections', () async {
      final manager = startManager();

      await manager.connect();
      await manager.connect();

      expect(fakeDatabase.connectCallCount, 1);
    });

    test('a clear keeps local-only tables', () async {
      final manager = startManager();
      await manager.connect();

      await manager.disconnectAndClearOrThrow();

      expect(fakeDatabase.disconnectAndClearCallCount, 1);
      expect(fakeDatabase.lastClearLocal, isFalse);
    });

    test('reconnects after a clear', () async {
      final manager = startManager();
      await manager.connect();

      await manager.disconnectAndClearOrThrow();
      await manager.connect();

      expect(fakeDatabase.connectCallCount, 2);
      expect(fakeDatabase.disconnectAndClearCallCount, 1);
      expect(manager.database, same(fakeDatabase));
    });

    test('disconnectAndClose closes the database', () async {
      final manager = startManager();
      await manager.connect();

      await manager.disconnectAndClose();

      expect(fakeDatabase.closeCallCount, 1);
    });

    test('disconnectAndClose throws when the database cannot close', () async {
      final manager = startManager();
      fakeDatabase.closeError = Exception('close failed');

      await expectLater(manager.disconnectAndClose(), throwsException);
    });

    test(
      'a connect that keeps the data throws after disconnectAndClose',
      () async {
        final manager = startManager();
        await manager.connect();
        await manager.disconnectAndClose();

        await expectLater(manager.connectKeepingData(), throwsStateError);
        expect(fakeDatabase.connectCallCount, 1);
      },
    );

    test('disconnectKeepingData throws after disconnectAndClose', () async {
      final manager = startManager();
      await manager.connect();
      await manager.disconnectAndClose();

      await expectLater(manager.disconnectKeepingData(), throwsStateError);
      expect(fakeDatabase.disconnectCallCount, 0);
    });

    test('disconnectAndClearOrThrow throws after disconnectAndClose', () async {
      final manager = startManager();
      await manager.connect();
      await manager.disconnectAndClose();

      await expectLater(manager.disconnectAndClearOrThrow(), throwsStateError);
      expect(fakeDatabase.disconnectAndClearCallCount, 0);
    });

    test('a connect after disconnectAndClose throws', () async {
      final manager = startManager();
      await manager.connect();
      await manager.disconnectAndClose();

      await expectLater(manager.connect(), throwsStateError);
      expect(fakeDatabase.connectCallCount, 1);
    });

    group('disconnect', () {
      test('drops the connection and keeps the synced data', () async {
        final manager = startManager();
        await manager.connect();

        await manager.disconnectKeepingData();

        expect(fakeDatabase.disconnectCallCount, 1);
        expect(fakeDatabase.disconnectAndClearCallCount, 0);
      });

      test('does nothing when not connected', () async {
        final manager = startManager();

        await manager.disconnectKeepingData();

        expect(fakeDatabase.disconnectCallCount, 0);
      });

      group('marking the rows for a clear', () {
        test('drops the connection, and even connecting with the kept data '
            'clears the rows first', () async {
          final manager = startManager();
          await manager.connect();

          await manager.disconnectMarkingRowsForClear();
          await manager.connectKeepingData();

          expect(fakeDatabase.disconnectCallCount, 1);
          expect(fakeDatabase.disconnectAndClearCallCount, 1);
          expect(fakeDatabase.connectCallCount, 2);
        });

        test('also marks rows that were kept before', () async {
          final manager = startManager();
          await manager.connect();
          await manager.disconnectKeepingData();

          await manager.disconnectMarkingRowsForClear();
          await manager.connectKeepingData();

          expect(fakeDatabase.disconnectAndClearCallCount, 1);
        });

        test('does nothing when no rows are left', () async {
          final manager = startManager();

          await manager.disconnectMarkingRowsForClear();
          await manager.connectKeepingData();

          expect(fakeDatabase.disconnectCallCount, 0);
          expect(fakeDatabase.disconnectAndClearCallCount, 0);
        });
      });

      test('clears the kept rows before the next connect', () async {
        final manager = startManager();
        await manager.connect();
        await manager.disconnectKeepingData();

        await manager.connect();

        expect(fakeDatabase.disconnectAndClearCallCount, 1);
        expect(fakeDatabase.lastClearLocal, isFalse);
        expect(fakeDatabase.connectCallCount, 2);
      });

      test('connecting again with the kept data keeps the rows and the unsent '
          'edits', () async {
        final manager = startManager();
        await manager.connect();
        await manager.disconnectKeepingData();

        await manager.connectKeepingData();

        expect(fakeDatabase.disconnectAndClearCallCount, 0);
        expect(fakeDatabase.connectCallCount, 2);
      });

      test('connecting with the kept data still clears first after a clear '
          'that failed', () async {
        final manager = startManager();
        await manager.connect();
        fakeDatabase.disconnectAndClearError = Exception('disk error');
        await expectLater(manager.disconnectAndClearOrThrow(), throwsException);
        fakeDatabase.disconnectAndClearError = null;

        await manager.connectKeepingData();

        expect(fakeDatabase.disconnectAndClearCallCount, 2);
        expect(fakeDatabase.connectCallCount, 2);
      });

      test('connecting with the kept data does nothing more when already '
          'connected', () async {
        final manager = startManager();
        await manager.connect();

        await manager.connectKeepingData();

        expect(fakeDatabase.connectCallCount, 1);
      });
    });

    test('a connect that fails throws and allows a later retry', () async {
      final manager = startManager();
      fakeDatabase.connectError = Exception('network down');

      await expectLater(manager.connect(), throwsException);
      expect(fakeDatabase.connectCallCount, 1);

      fakeDatabase.connectError = null;
      await manager.connect();
      expect(fakeDatabase.connectCallCount, 2);
    });

    group('disconnectAndClearOrThrow', () {
      test('clears even when the manager is not connected', () async {
        final manager = startManager();

        await manager.disconnectAndClearOrThrow();

        expect(fakeDatabase.disconnectAndClearCallCount, 1);
        expect(fakeDatabase.lastClearLocal, isFalse);
      });

      test('throws when the clear fails and leaves the report to the '
          'caller', () async {
        final sentry = captureSentryForThisTest();
        final manager = startManager();
        fakeDatabase.disconnectAndClearError = Exception('disk error');

        await expectLater(manager.disconnectAndClearOrThrow(), throwsException);

        expectNothingReported(sentry);
      });

      test('connects again after a successful clear', () async {
        final manager = startManager();
        await manager.connect();

        await manager.disconnectAndClearOrThrow();
        await manager.connect();

        expect(fakeDatabase.connectCallCount, 2);
      });

      test('a failed clear is retried before the next connect', () async {
        final manager = startManager();
        await manager.connect();
        fakeDatabase.disconnectAndClearError = Exception('disk error');
        await expectLater(manager.disconnectAndClearOrThrow(), throwsException);

        fakeDatabase.disconnectAndClearError = null;
        await manager.connect();

        expect(fakeDatabase.disconnectAndClearCallCount, 2);
        expect(fakeDatabase.connectCallCount, 2);
      });
    });

    test('retries a failed clear before connecting the next user', () async {
      final manager = startManager();
      await manager.connect();
      expect(fakeDatabase.connectCallCount, 1);

      fakeDatabase.disconnectAndClearError = Exception('disk error');
      await expectLater(manager.disconnectAndClearOrThrow(), throwsException);
      expect(fakeDatabase.disconnectAndClearCallCount, 1);

      fakeDatabase.disconnectAndClearError = null;
      await manager.connect();

      expect(fakeDatabase.disconnectAndClearCallCount, 2);
      expect(
        fakeDatabase.connectCallCount,
        2,
        reason: 'user B must establish its own sync connection',
      );
    });

    test(
      'refuses to connect while the previous session is still uncleared',
      () async {
        final manager = startManager();
        await manager.connect();

        fakeDatabase.disconnectAndClearError = Exception('disk error');
        await expectLater(manager.disconnectAndClearOrThrow(), throwsException);
        final sentry = captureSentryForThisTest();

        await expectLater(manager.connect(), throwsStateError);

        expect(sentry.exceptions, isEmpty);
        expect(
          sentry.breadcrumbs
              .where((crumb) => crumb.level == SentryEventLevel.warning)
              .map((crumb) => crumb.message),
          [contains('Failed to disconnect and clear PowerSync')],
        );

        expect(fakeDatabase.disconnectAndClearCallCount, 2);
        expect(
          fakeDatabase.connectCallCount,
          1,
          reason: 'must not sync a new user on top of the previous rows',
        );
      },
    );

    test(
      'serializes a clear that arrives during an in-flight connect',
      () async {
        final manager = startManager();
        final gate = Completer<void>();
        fakeDatabase.connectGate = gate.future;

        final connecting = manager.connect();
        final clearing = manager.disconnectAndClearOrThrow();

        gate.complete();
        fakeDatabase.connectGate = null;
        await Future.wait([connecting, clearing]);

        expect(fakeDatabase.completedOperations, [
          'connect',
          'disconnectAndClear',
        ]);

        await manager.connect();

        expect(fakeDatabase.connectCallCount, 2);
      },
    );
  });
}

// Minimal host module that mirrors how the real `AppModule` composes
// [PowerSyncModule], so the production module's wiring — including the eager
// [PowerSyncManager] singleton — is exercised directly. [PowerSyncModule]
// exposes its binds via `exportedBinds`, which are only resolvable through an
// importing module, hence this wrapper.
class _PowerSyncTestModule extends Module {
  final AppBootstrap appBootstrap;
  _PowerSyncTestModule(this.appBootstrap);

  @override
  List<Module> get imports => [PowerSyncModule(appBootstrap)];
}
