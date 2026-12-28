import 'dart:async';

import 'package:construculator/features/estimation/domain/repositories/cost_item_repository.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/cost_items_bloc/cost_items_bloc.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status_service.dart';
import 'package:construculator/libraries/network_status/testing/fake_network_status_service.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/fake_cost_items_database.dart';
import '../../helpers/cost_line_test_items.dart';

void main() {
  group('CostItemsBloc sync state', () {
    late FakeCostItemsDatabase database;
    late FakeNetworkStatusService network;
    late FakeClockImpl clock;
    late FakeSupabaseWrapper supabase;
    late CostItemRepository repository;

    const estimateId = 'e1';
    final createdAt = DateTime.utc(2026, 11, 9, 8);

    setUp(() {
      database = FakeCostItemsDatabase();
      clock = FakeClockImpl(createdAt);
      network = FakeNetworkStatusService(clock: clock);
      supabase = FakeSupabaseWrapper(clock: clock);
      Modular.init(
        EstimationModule(
          FakeAppBootstrapFactory.create(supabaseWrapper: supabase),
        ),
      );
      Modular.replaceInstance<PowerSyncDatabaseWrapper>(database);
      Modular.replaceInstance<NetworkStatusService>(network);
      Modular.replaceInstance<Clock>(clock);
      repository = Modular.get<CostItemRepository>();
    });

    tearDown(() {
      network.dispose();
      Modular.destroy();
    });

    Future<void> addOnPhone(String id) async {
      await repository.addCostItemOnPhone(
        materialLine(id: id).copyWith(createdAt: createdAt),
      );
    }

    Future<CostItemsLoaded> loaded(CostItemsBloc bloc) async =>
        await bloc.stream.firstWhere((state) => state is CostItemsLoaded)
            as CostItemsLoaded;

    test('marks a line the server has not received as not synced', () async {
      await addOnPhone('m1');
      final bloc = Modular.get<CostItemsBloc>()
        ..add(const CostItemsRequested(estimateId));

      final state = await loaded(bloc);

      expect(state.notSyncedIds, {'m1'});
      expect(state.notSyncedCount, 1);
      await bloc.close();
    });

    test('counts each not synced line once', () async {
      await addOnPhone('m1');
      await addOnPhone('m2');
      final bloc = Modular.get<CostItemsBloc>()
        ..add(const CostItemsRequested(estimateId));

      final state = await loaded(bloc);

      expect(state.notSyncedCount, 2);
      await bloc.close();
    });

    test('drops a line from not synced once its upload finishes, with no '
        'reload', () async {
      await addOnPhone('m1');
      await addOnPhone('m2');
      final bloc = Modular.get<CostItemsBloc>()
        ..add(const CostItemsRequested(estimateId));
      await loaded(bloc);

      final next = loaded(bloc);
      database.finishUpload('m1');

      final state = await next;
      expect(state.notSyncedIds, {'m2'});
      expect(state.items.map((item) => item.id), ['m1', 'm2']);
      await bloc.close();
    });

    test('keeps the last not synced lines when the phone cannot be read', () {
      fakeAsync((async) {
        unawaited(addOnPhone('m1'));
        final bloc = Modular.get<CostItemsBloc>()
          ..add(const CostItemsRequested(estimateId));
        async.flushMicrotasks();

        database.failWatches(StateError('database locked'));
        async.flushMicrotasks();

        expect((bloc.state as CostItemsLoaded).notSyncedIds, {'m1'});
        unawaited(bloc.close());
        async.flushMicrotasks();
      });
    });

    test('stops listening once the screen closes', () async {
      await addOnPhone('m1');
      final bloc = Modular.get<CostItemsBloc>()
        ..add(const CostItemsRequested(estimateId));
      await loaded(bloc);

      await bloc.close();
      database.finishUpload('m1');
      network.setStatus(NetworkStatus.offline);

      expect(bloc.isClosed, isTrue);
      expect((bloc.state as CostItemsLoaded).notSyncedIds, {'m1'});
    });

    test('is not overdue a minute before the 24 hour mark', () async {
      await addOnPhone('m1');
      clock.set(createdAt.add(const Duration(hours: 23, minutes: 59)));
      final bloc = Modular.get<CostItemsBloc>()
        ..add(const CostItemsRequested(estimateId));

      final state = await loaded(bloc);

      expect(state.isSyncOverdue, isFalse);
      await bloc.close();
    });

    test('is overdue once a line has waited 24 hours while online', () async {
      await addOnPhone('m1');
      clock.set(createdAt.add(const Duration(hours: 24)));
      final bloc = Modular.get<CostItemsBloc>()
        ..add(const CostItemsRequested(estimateId));

      final state = await loaded(bloc);

      expect(state.isSyncOverdue, isTrue);
      await bloc.close();
    });

    test('is overdue when the oldest of several not synced lines has waited '
        '24 hours', () async {
      await addOnPhone('m1');
      await repository.addCostItemOnPhone(
        materialLine(
          id: 'm2',
        ).copyWith(createdAt: createdAt.add(const Duration(hours: 24))),
      );
      clock.set(createdAt.add(const Duration(hours: 25)));
      final bloc = Modular.get<CostItemsBloc>()
        ..add(const CostItemsRequested(estimateId));

      final state = await loaded(bloc);

      expect(state.isSyncOverdue, isTrue);
      await bloc.close();
    });

    test('is not overdue right after the signal returns, even after 30 hours '
        'offline', () {
      fakeAsync((async) {
        unawaited(addOnPhone('m1'));
        network.setStatus(NetworkStatus.offline);
        clock.set(createdAt.add(const Duration(hours: 30)));
        final bloc = Modular.get<CostItemsBloc>()
          ..add(const CostItemsRequested(estimateId));
        async.flushMicrotasks();
        final offline = bloc.state as CostItemsLoaded;

        network.setStatus(NetworkStatus.online);
        async.flushMicrotasks();

        final online = bloc.state as CostItemsLoaded;
        expect(offline.isSyncOverdue, isFalse);
        expect(online.notSyncedIds, {'m1'});
        expect(online.isSyncOverdue, isFalse);
        unawaited(bloc.close());
        async.flushMicrotasks();
      });
    });

    test('becomes overdue 24 hours after the signal returns', () {
      fakeAsync((async) {
        unawaited(addOnPhone('m1'));
        network.setStatus(NetworkStatus.offline);
        clock.set(createdAt.add(const Duration(hours: 30)));
        final bloc = Modular.get<CostItemsBloc>()
          ..add(const CostItemsRequested(estimateId));
        async.flushMicrotasks();
        network.setStatus(NetworkStatus.online);
        async.flushMicrotasks();

        clock.advance(const Duration(hours: 23, minutes: 59));
        async.elapse(const Duration(hours: 23, minutes: 59));
        final minuteBefore = bloc.state as CostItemsLoaded;
        clock.advance(const Duration(minutes: 1));
        async.elapse(const Duration(minutes: 1));

        expect(minuteBefore.isSyncOverdue, isFalse);
        expect((bloc.state as CostItemsLoaded).isSyncOverdue, isTrue);
        unawaited(bloc.close());
        async.flushMicrotasks();
      });
    });

    test('counts from when the signal returned, even when that was before '
        'the screen opened', () {
      fakeAsync((async) {
        unawaited(addOnPhone('m1'));
        network.setStatus(NetworkStatus.offline);
        clock.set(createdAt.add(const Duration(hours: 30)));
        network.setStatus(NetworkStatus.online);
        clock.advance(const Duration(hours: 1));
        final bloc = Modular.get<CostItemsBloc>()
          ..add(const CostItemsRequested(estimateId));
        async.flushMicrotasks();
        final opened = bloc.state as CostItemsLoaded;

        clock.advance(const Duration(hours: 23));
        async.elapse(const Duration(hours: 23));

        expect(opened.isSyncOverdue, isFalse);
        expect((bloc.state as CostItemsLoaded).isSyncOverdue, isTrue);
        unawaited(bloc.close());
        async.flushMicrotasks();
      });
    });

    test('starts the 24 hours again each time the signal returns', () {
      fakeAsync((async) {
        unawaited(addOnPhone('m1'));
        final bloc = Modular.get<CostItemsBloc>()
          ..add(const CostItemsRequested(estimateId));
        async.flushMicrotasks();

        for (final hours in [20, 1, 19, 1]) {
          clock.advance(Duration(hours: hours));
          async.elapse(Duration(hours: hours));
          network.setStatus(
            network.current == NetworkStatus.online
                ? NetworkStatus.offline
                : NetworkStatus.online,
          );
          async.flushMicrotasks();
        }
        clock.advance(const Duration(hours: 23, minutes: 59));
        async.elapse(const Duration(hours: 23, minutes: 59));
        final minuteBefore = bloc.state as CostItemsLoaded;
        clock.advance(const Duration(minutes: 1));
        async.elapse(const Duration(minutes: 1));

        expect(minuteBefore.isSyncOverdue, isFalse);
        expect((bloc.state as CostItemsLoaded).isSyncOverdue, isTrue);
        unawaited(bloc.close());
        async.flushMicrotasks();
      });
    });

    test('is not overdue while offline, even past the 24 hour mark', () {
      fakeAsync((async) {
        unawaited(addOnPhone('m1'));
        clock.set(createdAt.add(const Duration(hours: 23)));
        final bloc = Modular.get<CostItemsBloc>()
          ..add(const CostItemsRequested(estimateId));
        async.flushMicrotasks();
        network.setStatus(NetworkStatus.offline);
        async.flushMicrotasks();

        clock.advance(const Duration(hours: 2));
        async.elapse(const Duration(hours: 2));

        expect((bloc.state as CostItemsLoaded).isSyncOverdue, isFalse);
        unawaited(bloc.close());
        async.flushMicrotasks();
      });
    });

    test('is not overdue right after the app starts with signal, however old '
        'the line is', () async {
      await addOnPhone('m1');
      clock.set(createdAt.add(const Duration(hours: 30)));
      Modular.replaceInstance<NetworkStatusService>(
        FakeNetworkStatusService(clock: clock),
      );
      final bloc = Modular.get<CostItemsBloc>()
        ..add(const CostItemsRequested(estimateId));

      final state = await loaded(bloc);

      expect(state.isSyncOverdue, isFalse);
      await bloc.close();
    });

    test('with two lines, counts from the younger line once the older one '
        'syncs', () {
      fakeAsync((async) {
        unawaited(addOnPhone('m1'));
        unawaited(
          repository.addCostItemOnPhone(
            materialLine(
              id: 'm2',
            ).copyWith(createdAt: createdAt.add(const Duration(hours: 10))),
          ),
        );
        network.setStatus(NetworkStatus.offline);
        clock.set(createdAt.add(const Duration(hours: 5)));
        network.setStatus(NetworkStatus.online);
        final bloc = Modular.get<CostItemsBloc>()
          ..add(const CostItemsRequested(estimateId));
        async.flushMicrotasks();

        clock.advance(const Duration(hours: 23));
        async.elapse(const Duration(hours: 23));
        final beforeOlderSynced = bloc.state as CostItemsLoaded;
        database.finishUpload('m1');
        async.flushMicrotasks();
        final afterOlderSynced = bloc.state as CostItemsLoaded;
        clock.advance(const Duration(hours: 5, minutes: 59));
        async.elapse(const Duration(hours: 5, minutes: 59));
        final minuteBefore = bloc.state as CostItemsLoaded;
        clock.advance(const Duration(minutes: 1));
        async.elapse(const Duration(minutes: 1));

        expect(beforeOlderSynced.isSyncOverdue, isFalse);
        expect(afterOlderSynced.notSyncedIds, {'m2'});
        expect(afterOlderSynced.isSyncOverdue, isFalse);
        expect(minuteBefore.isSyncOverdue, isFalse);
        expect((bloc.state as CostItemsLoaded).isSyncOverdue, isTrue);
        unawaited(bloc.close());
        async.flushMicrotasks();
      });
    });

    test('never becomes overdue once the line syncs in the 24 hours', () {
      fakeAsync((async) {
        unawaited(addOnPhone('m1'));
        clock.set(createdAt.add(const Duration(hours: 23)));
        final bloc = Modular.get<CostItemsBloc>()
          ..add(const CostItemsRequested(estimateId));
        async.flushMicrotasks();
        database.finishUpload('m1');
        async.flushMicrotasks();

        clock.advance(const Duration(hours: 2));
        async.elapse(const Duration(hours: 2));

        final state = bloc.state as CostItemsLoaded;
        expect(state.notSyncedIds, isEmpty);
        expect(state.isSyncOverdue, isFalse);
        unawaited(bloc.close());
        async.flushMicrotasks();
      });
    });

    test('is not overdue once the late line has synced', () async {
      await addOnPhone('m1');
      clock.set(createdAt.add(const Duration(hours: 25)));
      final bloc = Modular.get<CostItemsBloc>()
        ..add(const CostItemsRequested(estimateId));
      await loaded(bloc);

      final next = loaded(bloc);
      database.finishUpload('m1');

      final state = await next;
      expect(state.notSyncedIds, isEmpty);
      expect(state.isSyncOverdue, isFalse);
      await bloc.close();
    });

    test('stops listening to the first estimate once a second is requested, '
        'and to both once the screen closes', () async {
      await addOnPhone('m1');
      final bloc = Modular.get<CostItemsBloc>()
        ..add(const CostItemsRequested(estimateId));
      await loaded(bloc);
      final secondEstimate = loaded(bloc);
      bloc.add(const CostItemsRequested('e2'));
      final second = await secondEstimate;

      await bloc.close();
      database.finishUpload('m1');
      network.setStatus(NetworkStatus.offline);

      expect(second.items, isEmpty);
      expect(bloc.isClosed, isTrue);
    });

    test('stops the 24 hour check once the screen closes', () {
      fakeAsync((async) {
        unawaited(addOnPhone('m1'));
        unawaited(addOnPhone('m2'));
        clock.set(createdAt.add(const Duration(hours: 23)));
        final bloc = Modular.get<CostItemsBloc>()
          ..add(const CostItemsRequested(estimateId));
        async.flushMicrotasks();
        database.finishUpload('m2');
        async.flushMicrotasks();

        unawaited(bloc.close());
        async.flushMicrotasks();
        clock.advance(const Duration(hours: 2));
        async.elapse(const Duration(hours: 2));

        final state = bloc.state as CostItemsLoaded;
        expect(state.notSyncedIds, {'m1'});
        expect(state.isSyncOverdue, isFalse);
      });
    });

    test('starts the 24 hour check when the lines load after the not synced '
        'ids arrive', () {
      fakeAsync((async) {
        final loadGate = Completer<void>();
        supabase
          ..shouldDelayOperations = true
          ..completer = loadGate;
        unawaited(addOnPhone('m1'));
        clock.set(createdAt.add(const Duration(hours: 23)));
        final bloc = Modular.get<CostItemsBloc>()
          ..add(const CostItemsRequested(estimateId));
        async.flushMicrotasks();
        final whileLoading = bloc.state;
        loadGate.complete();
        async.flushMicrotasks();
        final before = bloc.state as CostItemsLoaded;

        clock.advance(const Duration(hours: 1));
        async.elapse(const Duration(hours: 1));

        expect(whileLoading, isA<CostItemsLoading>());
        expect(before.isSyncOverdue, isFalse);
        expect((bloc.state as CostItemsLoaded).isSyncOverdue, isTrue);
        unawaited(bloc.close());
        async.flushMicrotasks();
      });
    });

    test('becomes overdue at the 24 hour mark with no reload', () {
      fakeAsync((async) {
        unawaited(addOnPhone('m1'));
        clock.set(createdAt.add(const Duration(hours: 23)));
        final bloc = Modular.get<CostItemsBloc>()
          ..add(const CostItemsRequested(estimateId));
        async.flushMicrotasks();
        final before = bloc.state as CostItemsLoaded;

        clock.advance(const Duration(hours: 1));
        async.elapse(const Duration(hours: 1));

        expect(before.isSyncOverdue, isFalse);
        expect((bloc.state as CostItemsLoaded).isSyncOverdue, isTrue);
        unawaited(bloc.close());
        async.flushMicrotasks();
      });
    });
  });
}
