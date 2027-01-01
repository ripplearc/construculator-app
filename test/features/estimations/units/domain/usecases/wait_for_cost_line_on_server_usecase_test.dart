import 'dart:async';

import 'package:construculator/features/estimation/domain/repositories/cost_item_repository.dart';
import 'package:construculator/features/estimation/domain/usecases/wait_for_cost_line_on_server_usecase.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status_service.dart';
import 'package:construculator/libraries/network_status/testing/fake_network_status_service.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../../utils/fake_cost_items_database.dart';
import '../../../helpers/cost_line_test_items.dart';

void main() {
  group('WaitForCostLineOnServerUseCase', () {
    late FakeCostItemsDatabase database;
    late FakeNetworkStatusService network;
    late WaitForCostLineOnServerUseCase waitForServer;
    late CostItemRepository repository;

    const estimateId = 'e1';
    const wait = WaitForCostLineOnServerUseCase.defaultServerWait;

    setUp(() {
      database = FakeCostItemsDatabase();
      network = FakeNetworkStatusService();
      Modular.init(
        EstimationModule(
          FakeAppBootstrapFactory.create(
            supabaseWrapper: FakeSupabaseWrapper(clock: FakeClockImpl()),
          ),
        ),
      );
      Modular.replaceInstance<PowerSyncDatabaseWrapper>(database);
      Modular.replaceInstance<NetworkStatusService>(network);
      repository = Modular.get<CostItemRepository>();
      waitForServer = Modular.get<WaitForCostLineOnServerUseCase>();
    });

    tearDown(() {
      network.dispose();
      Modular.destroy();
    });

    bool? answerAfter(
      FakeAsync async,
      Duration elapsed, {
      void Function() meanwhile = _doNothing,
    }) {
      bool? answer;
      unawaited(
        waitForServer(
          estimateId: estimateId,
          lineId: 'm1',
        ).then((value) => answer = value),
      );
      async.flushMicrotasks();
      meanwhile();
      async.elapse(elapsed);
      return answer;
    }

    bool? answerNow(FakeAsync async) {
      bool? answer;
      unawaited(
        waitForServer(
          estimateId: estimateId,
          lineId: 'm1',
        ).then((value) => answer = value),
      );
      async.flushMicrotasks();
      return answer;
    }

    test('waits 2 seconds by default', () {
      expect(wait, const Duration(seconds: 2));
    });

    test('answers true at once for a line that is not waiting to upload', () {
      fakeAsync((async) {
        expect(answerNow(async), isTrue);
      });
    });

    test('answers false at once for a waiting line with no signal', () {
      fakeAsync((async) {
        unawaited(repository.addCostItemOnPhone(materialLine()));
        async.flushMicrotasks();
        network.setStatus(NetworkStatus.offline);

        expect(answerNow(async), isFalse);
      });
    });

    test('answers false only after the whole wait while the network status is '
        'unknown', () {
      fakeAsync((async) {
        unawaited(repository.addCostItemOnPhone(materialLine()));
        async.flushMicrotasks();
        network.setStatus(NetworkStatus.unknown);

        expect(
          answerAfter(async, wait - const Duration(milliseconds: 1)),
          isNull,
        );
        async.elapse(const Duration(milliseconds: 1));
        expect(answerAfter(async, wait), isFalse);
      });
    });

    test('answers true when the upload finishes while the network status is '
        'unknown', () {
      fakeAsync((async) {
        unawaited(repository.addCostItemOnPhone(materialLine()));
        async.flushMicrotasks();
        network.setStatus(NetworkStatus.unknown);

        final answer = answerAfter(
          async,
          const Duration(seconds: 1),
          meanwhile: () => database.finishUpload('m1'),
        );

        expect(answer, isTrue);
      });
    });

    test('answers true once the upload finishes within the wait', () {
      fakeAsync((async) {
        unawaited(repository.addCostItemOnPhone(materialLine()));
        async.flushMicrotasks();

        final answer = answerAfter(
          async,
          const Duration(milliseconds: 1999),
          meanwhile: () {
            async.elapse(const Duration(milliseconds: 1500));
            database.finishUpload('m1');
          },
        );

        expect(answer, isTrue);
      });
    });

    test('has no answer a moment before the wait ends', () {
      fakeAsync((async) {
        unawaited(repository.addCostItemOnPhone(materialLine()));
        async.flushMicrotasks();

        expect(
          answerAfter(async, wait - const Duration(milliseconds: 1)),
          isNull,
        );
        async.elapse(const Duration(milliseconds: 1));
      });
    });

    test('answers false when the line is still waiting after the wait', () {
      fakeAsync((async) {
        unawaited(repository.addCostItemOnPhone(materialLine()));
        async.flushMicrotasks();

        expect(answerAfter(async, wait), isFalse);
      });
    });

    test(
      'keeps waiting through a failed read and answers from the next one',
      () {
        fakeAsync((async) {
          unawaited(repository.addCostItemOnPhone(materialLine()));
          async.flushMicrotasks();

          final answer = answerAfter(
            async,
            const Duration(milliseconds: 1000),
            meanwhile: () {
              database.failWatches(StateError('database locked'));
              database.finishUpload('m1');
            },
          );

          expect(answer, isTrue);
        });
      },
    );

    test('gives no answer from a failed read alone', () {
      fakeAsync((async) {
        unawaited(repository.addCostItemOnPhone(materialLine()));
        async.flushMicrotasks();

        final answer = answerAfter(
          async,
          const Duration(milliseconds: 1000),
          meanwhile: () => database.failWatches(StateError('database locked')),
        );

        expect(answer, isNull);
        async.elapse(wait);
      });
    });

    test('stops reading the waiting lines once it answers', () {
      fakeAsync((async) {
        unawaited(repository.addCostItemOnPhone(materialLine()));
        async.flushMicrotasks();
        network.setStatus(NetworkStatus.offline);

        expect(answerNow(async), isFalse);
        expect(database.hasOpenWatches, isFalse);
      });
    });

    test('ignores another line that finishes its upload', () {
      fakeAsync((async) {
        unawaited(repository.addCostItemOnPhone(materialLine()));
        unawaited(repository.addCostItemOnPhone(materialLine(id: 'm2')));
        async.flushMicrotasks();

        final answer = answerAfter(
          async,
          wait,
          meanwhile: () => database.finishUpload('m2'),
        );

        expect(answer, isFalse);
      });
    });
  });
}

void _doNothing() {}
