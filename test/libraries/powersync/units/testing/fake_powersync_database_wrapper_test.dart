import 'dart:async';

import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FakePowerSyncDatabaseWrapper', () {
    late FakePowerSyncDatabaseWrapper fakeWrapper;

    setUp(() {
      fakeWrapper = FakePowerSyncDatabaseWrapper();
    });

    tearDown(() {
      fakeWrapper.dispose();
    });

    group('getAll', () {
      test('returns an empty list when nothing is stubbed', () async {
        final rows = await fakeWrapper.getAll('SELECT * FROM projects');

        expect(rows, isEmpty);
      });

      test('returns the stubbed rows for the matching sql', () async {
        const sql = 'SELECT * FROM projects WHERE id = ?';
        fakeWrapper.stubGetAll(sql, [
          {'id': 'p1', 'project_name': 'Foundation'},
        ]);

        final rows = await fakeWrapper.getAll(sql, ['p1']);

        expect(rows, hasLength(1));
        expect(rows.single['id'], 'p1');
      });

      test(
        'returns each scripted result in turn, then repeats the last',
        () async {
          const sql = 'SELECT * FROM projects WHERE id = ?';
          fakeWrapper.stubGetAllSequence(sql, [
            [
              {'id': 'p1', 'project_name': 'Before'},
            ],
            const [],
          ]);

          final first = await fakeWrapper.getAll(sql, ['p1']);
          final second = await fakeWrapper.getAll(sql, ['p1']);
          final third = await fakeWrapper.getAll(sql, ['p1']);

          expect(first.single['project_name'], 'Before');
          expect(second, isEmpty);
          expect(third, isEmpty);
        },
      );

      test(
        'a scripted sequence wins over a stubbed result and reset clears it',
        () async {
          const sql = 'SELECT 1';
          fakeWrapper.stubGetAll(sql, [
            {'id': 'stubbed'},
          ]);
          fakeWrapper.stubGetAllSequence(sql, [
            [
              {'id': 'sequence'},
            ],
          ]);

          expect((await fakeWrapper.getAll(sql)).single['id'], 'sequence');

          fakeWrapper.reset();

          expect(await fakeWrapper.getAll(sql), isEmpty);
        },
      );

      test('records the sql and parameters of each call', () async {
        await fakeWrapper.getAll('SELECT 1', ['a', 2]);

        expect(fakeWrapper.getAllCalls, hasLength(1));
        expect(fakeWrapper.getAllCalls.single.sql, 'SELECT 1');
        expect(fakeWrapper.getAllCalls.single.parameters, ['a', 2]);
      });

      test('throws the configured error and still records the call', () async {
        final error = Exception('read failed');
        fakeWrapper.getAllError = error;

        await expectLater(fakeWrapper.getAll('SELECT 1'), throwsA(same(error)));
        expect(fakeWrapper.getAllCalls, hasLength(1));
      });
    });

    group('execute', () {
      test('records the sql and parameters of each call', () async {
        await fakeWrapper.execute('DELETE FROM projects WHERE id = ?', ['p1']);

        expect(fakeWrapper.executeCalls, hasLength(1));
        expect(
          fakeWrapper.executeCalls.single.sql,
          'DELETE FROM projects WHERE id = ?',
        );
        expect(fakeWrapper.executeCalls.single.parameters, ['p1']);
      });

      test('throws the configured error and still records the call', () async {
        final error = Exception('write failed');
        fakeWrapper.executeError = error;

        await expectLater(
          fakeWrapper.execute('DELETE FROM projects'),
          throwsA(same(error)),
        );
        expect(fakeWrapper.executeCalls, hasLength(1));
      });
    });

    group('watch', () {
      const sql = 'SELECT * FROM projects';

      test('records the sql and parameters of each call', () {
        fakeWrapper.watch(sql, parameters: ['p1']);

        expect(fakeWrapper.watchCalls, hasLength(1));
        expect(fakeWrapper.watchCalls.single.sql, sql);
        expect(fakeWrapper.watchCalls.single.parameters, ['p1']);
      });

      test('emits rows passed to emitWatch to active listeners', () async {
        final emission = expectLater(
          fakeWrapper.watch(sql),
          emits([
            {'id': 'p1'},
          ]),
        );

        fakeWrapper.emitWatch(sql, [
          {'id': 'p1'},
        ]);

        await emission;
      });

      test('replays the latest emitted value to a later listener', () {
        fakeWrapper.emitWatch(sql, [
          {'id': 'p1'},
        ]);

        return expectLater(
          fakeWrapper.watch(sql),
          emits([
            {'id': 'p1'},
          ]),
        );
      });

      test('forwards errors passed to emitWatchError', () async {
        final error = Exception('stream failed');

        final emission = expectLater(
          fakeWrapper.watch(sql),
          emitsError(same(error)),
        );

        fakeWrapper.emitWatchError(sql, error);

        await emission;
      });

      test('completes watchInvokedSignal when watch is called', () {
        fakeWrapper.watchInvokedSignal = Completer<void>();

        fakeWrapper.watch(sql);

        expect(fakeWrapper.watchInvokedSignal!.isCompleted, isTrue);
      });
    });

    group('syncStream', () {
      test('records each activation by stream name', () async {
        await fakeWrapper.syncStream('user_cost_estimates');

        expect(fakeWrapper.syncStreamCalls, ['user_cost_estimates']);
      });

      test('can delay activation until the gate completes', () async {
        fakeWrapper.syncStreamActivationGate = Completer<void>();

        // syncStreamCalls is recorded synchronously at the top of syncStream(),
        // before the internal gate await — no async wait needed to observe it.
        final future = fakeWrapper.syncStream('user_cost_estimates');

        expect(fakeWrapper.syncStreamCalls, ['user_cost_estimates']);
        expect(fakeWrapper.syncStreamUnsubscribes, isEmpty);

        fakeWrapper.syncStreamActivationGate!.complete();
        final handle = await future;

        handle.unsubscribe();

        expect(fakeWrapper.syncStreamUnsubscribes, ['user_cost_estimates']);
      });

      test('returned handle records its release on unsubscribe', () async {
        final handle = await fakeWrapper.syncStream('user_cost_estimates');

        expect(fakeWrapper.syncStreamUnsubscribes, isEmpty);

        handle.unsubscribe();

        expect(fakeWrapper.syncStreamUnsubscribes, ['user_cost_estimates']);
      });

      test('completes syncStreamInvokedSignal when syncStream is called', () async {
        fakeWrapper.syncStreamInvokedSignal = Completer<void>();

        final future = fakeWrapper.syncStream('user_cost_estimates');

        expect(fakeWrapper.syncStreamInvokedSignal!.isCompleted, isTrue);
        await future;
      });

      test('completes syncStreamUnsubscribeSignal on unsubscribe', () async {
        fakeWrapper.syncStreamUnsubscribeSignal = Completer<void>();
        final handle = await fakeWrapper.syncStream('user_cost_estimates');

        handle.unsubscribe();

        expect(fakeWrapper.syncStreamUnsubscribeSignal!.isCompleted, isTrue);
      });

      test('waits for the activation gate before returning a handle', () {
        fakeAsync((async) {
          fakeWrapper.syncStreamActivationGate = Completer<void>();
          var resolved = false;
          fakeWrapper
              .syncStream('user_cost_estimates')
              .then((_) => resolved = true);
          async.flushMicrotasks();
          expect(resolved, isFalse);

          fakeWrapper.syncStreamActivationGate!.complete();
          async.flushMicrotasks();

          expect(resolved, isTrue);
        });
      });

      test('keeps the invoked signal completed across repeated calls', () async {
        fakeWrapper.syncStreamInvokedSignal = Completer<void>();

        await fakeWrapper.syncStream('user_cost_estimates');
        await fakeWrapper.syncStream('user_cost_estimates');

        expect(fakeWrapper.syncStreamCalls, [
          'user_cost_estimates',
          'user_cost_estimates',
        ]);
      });

      test('keeps the unsubscribe signal completed across repeated unsubscribes',
          () async {
        fakeWrapper.syncStreamUnsubscribeSignal = Completer<void>();
        final first = await fakeWrapper.syncStream('user_cost_estimates');
        final second = await fakeWrapper.syncStream('user_cost_estimates');

        first.unsubscribe();
        second.unsubscribe();

        expect(fakeWrapper.syncStreamUnsubscribes, [
          'user_cost_estimates',
          'user_cost_estimates',
        ]);
      });

      test('throws the configured error and still records the call', () async {
        final error = Exception('activation failed');
        fakeWrapper.syncStreamError = error;

        await expectLater(
          fakeWrapper.syncStream('user_cost_estimates'),
          throwsA(same(error)),
        );
        expect(fakeWrapper.syncStreamCalls, ['user_cost_estimates']);
      });
    });

    group('writeTransaction', () {
      test('returns the value produced by the action', () async {
        final result = await fakeWrapper.writeTransaction((_) async => 42);

        expect(result, 42);
      });

      test(
        'increments writeTransactionCallCount for each invocation',
        () async {
          await fakeWrapper.writeTransaction((_) async {});
          await fakeWrapper.writeTransaction((_) async {});

          expect(fakeWrapper.writeTransactionCallCount, 2);
        },
      );

      test('writes inside the action appear in executeCalls', () async {
        await fakeWrapper.writeTransaction((tx) async {
          await tx.execute('INSERT INTO projects (id) VALUES (?)', ['p1']);
          await tx.execute('INSERT INTO line_items (project_id) VALUES (?)', [
            'p1',
          ]);
        });

        expect(fakeWrapper.executeCalls, hasLength(2));
        expect(
          fakeWrapper.executeCalls.first.sql,
          'INSERT INTO projects (id) VALUES (?)',
        );
        expect(
          fakeWrapper.executeCalls.last.sql,
          'INSERT INTO line_items (project_id) VALUES (?)',
        );
      });

      test(
        'executeError causes writes inside the transaction to throw',
        () async {
          final error = Exception('write failed');
          fakeWrapper.executeError = error;

          await expectLater(
            fakeWrapper.writeTransaction(
              (tx) =>
                  tx.execute('INSERT INTO projects (id) VALUES (?)', ['p1']),
            ),
            throwsA(same(error)),
          );
        },
      );

      test('propagates an error thrown by the action', () async {
        final error = Exception('action failed');

        await expectLater(
          fakeWrapper.writeTransaction<void>((_) async => throw error),
          throwsA(same(error)),
        );
      });

      test(
        'throws writeTransactionError without invoking the action',
        () async {
          final error = Exception('transaction failed');
          fakeWrapper.writeTransactionError = error;
          var actionRan = false;

          await expectLater(
            fakeWrapper.writeTransaction<void>((_) async => actionRan = true),
            throwsA(same(error)),
          );
          expect(actionRan, isFalse);
          expect(fakeWrapper.writeTransactionCallCount, 1);
        },
      );

      test('writeTransactionError does not affect bare execute', () async {
        fakeWrapper.writeTransactionError = Exception('transaction failed');

        await fakeWrapper.execute('DELETE FROM projects');

        expect(fakeWrapper.executeCalls, hasLength(1));
      });

      test('executeError does not fire before the action runs', () async {
        fakeWrapper.executeError = Exception('write failed');
        var actionRan = false;

        await expectLater(
          fakeWrapper.writeTransaction<void>((_) async => actionRan = true),
          completes,
        );
        expect(actionRan, isTrue);
      });

      test(
        'writeTransactionError throws on every call until cleared',
        () async {
          fakeWrapper.writeTransactionError = Exception('transaction failed');

          await expectLater(
            fakeWrapper.writeTransaction<void>((_) async {}),
            throwsA(isA<Exception>()),
          );
          await expectLater(
            fakeWrapper.writeTransaction<void>((_) async {}),
            throwsA(isA<Exception>()),
          );

          fakeWrapper.writeTransactionError = null;

          await expectLater(
            fakeWrapper.writeTransaction<void>((_) async {}),
            completes,
          );
        },
      );
    });

    group('countUnsentEdits', () {
      test('returns zero when the test queued nothing', () async {
        expect(await fakeWrapper.countUnsentEdits(), 0);
      });

      test('returns the count the test set', () async {
        fakeWrapper.unsentEditsCount = 4;

        expect(await fakeWrapper.countUnsentEdits(), 4);
      });

      test('throws the configured error on every call', () async {
        final error = Exception('local database unreadable');
        fakeWrapper.countUnsentEditsError = error;

        await expectLater(fakeWrapper.countUnsentEdits(), throwsA(error));
        await expectLater(fakeWrapper.countUnsentEdits(), throwsA(error));
      });

      test('makes hasUnsentEdits true while the count is above zero', () async {
        fakeWrapper.unsentEditsCount = 1;

        expect(await fakeWrapper.hasUnsentEdits(), isTrue);
      });

      test('reset puts the count back to zero and clears the error', () async {
        fakeWrapper.unsentEditsCount = 4;
        fakeWrapper.countUnsentEditsError = Exception('x');

        fakeWrapper.reset();

        expect(fakeWrapper.countUnsentEditsError, isNull);
        expect(await fakeWrapper.countUnsentEdits(), 0);
      });

      test('counts one edit when edits are only marked as queued', () async {
        fakeWrapper.unsentEditsQueued = true;

        expect(await fakeWrapper.countUnsentEdits(), 1);
      });

      test('throws the error set for hasUnsentEdits', () async {
        fakeWrapper.hasUnsentEditsError = StateError('unreadable');

        await expectLater(fakeWrapper.countUnsentEdits(), throwsStateError);
      });
    });

    group('hasUnsentEdits', () {
      test('returns false when no write is waiting to upload', () async {
        expect(await fakeWrapper.hasUnsentEdits(), isFalse);
      });

      test('returns true when the test queued a write', () async {
        fakeWrapper.unsentEditsQueued = true;

        expect(await fakeWrapper.hasUnsentEdits(), isTrue);
      });

      test('throws the configured error on every call', () async {
        final error = Exception('local database unreadable');
        fakeWrapper.hasUnsentEditsError = error;

        await expectLater(fakeWrapper.hasUnsentEdits(), throwsA(error));
        await expectLater(fakeWrapper.hasUnsentEdits(), throwsA(error));
      });

      test('reset puts the answer back to false and clears the error', () async {
        fakeWrapper.unsentEditsQueued = true;
        fakeWrapper.hasUnsentEditsError = Exception('x');

        fakeWrapper.reset();

        expect(fakeWrapper.hasUnsentEditsError, isNull);
        expect(await fakeWrapper.hasUnsentEdits(), isFalse);
      });
    });

    group('reset', () {
      test('clears recorded calls, stubs, errors, and watch seeds', () async {
        const sql = 'SELECT * FROM projects';
        fakeWrapper.stubGetAll(sql, [
          {'id': 'p1'},
        ]);
        fakeWrapper.emitWatch(sql, [
          {'id': 'p1'},
        ]);
        await fakeWrapper.getAll(sql);
        await fakeWrapper.execute('DELETE FROM projects');
        await fakeWrapper.writeTransaction((_) async {});
        final handle = await fakeWrapper.syncStream('user_cost_estimates');
        handle.unsubscribe();
        fakeWrapper.getAllError = Exception('x');
        fakeWrapper.executeError = Exception('y');
        fakeWrapper.writeTransactionError = Exception('w');
        fakeWrapper.syncStreamError = Exception('z');
        fakeWrapper.syncStreamActivationGate = Completer<void>();
        fakeWrapper.syncStreamInvokedSignal = Completer<void>();
        fakeWrapper.watchInvokedSignal = Completer<void>();
        fakeWrapper.syncStreamUnsubscribeSignal = Completer<void>();

        fakeWrapper.reset();

        expect(fakeWrapper.getAllCalls, isEmpty);
        expect(fakeWrapper.executeCalls, isEmpty);
        expect(fakeWrapper.watchCalls, isEmpty);
        expect(fakeWrapper.writeTransactionCallCount, 0);
        expect(fakeWrapper.syncStreamCalls, isEmpty);
        expect(fakeWrapper.syncStreamUnsubscribes, isEmpty);
        expect(fakeWrapper.getAllError, isNull);
        expect(fakeWrapper.executeError, isNull);
        expect(fakeWrapper.writeTransactionError, isNull);
        expect(fakeWrapper.syncStreamError, isNull);
        expect(fakeWrapper.syncStreamActivationGate, isNull);
        expect(fakeWrapper.syncStreamInvokedSignal, isNull);
        expect(fakeWrapper.watchInvokedSignal, isNull);
        expect(fakeWrapper.syncStreamUnsubscribeSignal, isNull);
        expect(await fakeWrapper.getAll(sql), isEmpty);

        final emission = expectLater(
          fakeWrapper.watch(sql),
          emits([
            {'id': 'p2'},
          ]),
        );
        fakeWrapper.emitWatch(sql, [
          {'id': 'p2'},
        ]);
        await emission;
      });

      test('closes watch streams opened before reset', () async {
        const sql = 'SELECT * FROM projects';
        final done = expectLater(fakeWrapper.watch(sql), emitsDone);

        fakeWrapper.reset();

        await done;
      });
    });
  });
}
