import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/cost_item_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/cost_items_bloc/cost_items_bloc.dart';
import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status_service.dart';
import 'package:construculator/libraries/network_status/testing/fake_network_status_service.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/storage/interfaces/storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/fake_cost_items_database.dart';
import '../../helpers/cost_item_test_data_map_factory.dart';
import '../../helpers/cost_line_test_items.dart';

void main() {
  group('CostItemsBloc', () {
    late FakeSupabaseWrapper fakeSupabaseWrapper;

    const estimateId = 'estimate-1';

    setUpAll(() {
      final bootstrap = FakeAppBootstrapFactory.create(
        supabaseWrapper: FakeSupabaseWrapper(clock: FakeClockImpl()),
      );
      Modular.init(EstimationModule(bootstrap));
      Modular.replaceInstance<PowerSyncDatabaseWrapper>(
        FakeCostItemsDatabase(),
      );
      Modular.replaceInstance<NetworkStatusService>(FakeNetworkStatusService());
      fakeSupabaseWrapper =
          Modular.get<SupabaseWrapper>() as FakeSupabaseWrapper;
    });

    tearDownAll(() {
      Modular.destroy();
    });

    setUp(() {
      fakeSupabaseWrapper.reset();
    });

    void seedItems(List<Map<String, dynamic>> rows) {
      fakeSupabaseWrapper.addTableData(DatabaseConstants.costItemsTable, rows);
    }

    Map<String, dynamic> material(String id, double total) =>
        CostItemTestDataMapFactory.createMaterialItemData(
          id: id,
          estimateId: estimateId,
          itemTotalCost: total,
        );

    Map<String, dynamic> labor(String id, double total) =>
        CostItemTestDataMapFactory.createLaborItemData(
          id: id,
          estimateId: estimateId,
          itemTotalCost: total,
        );

    Map<String, dynamic> equipment(String id, double total) =>
        CostItemTestDataMapFactory.createEquipmentItemData(
          id: id,
          estimateId: estimateId,
          itemTotalCost: total,
        );

    blocTest<CostItemsBloc, CostItemsState>(
      'emits loading then loaded with a subtotal for each type',
      setUp: () => seedItems([
        material('m1', 100),
        labor('l1', 40.5),
        equipment('e1', 600),
        material('m2', 25.25),
        equipment('e2', 10),
        {...material('other', 999), 'estimate_id': 'other-estimate'},
      ]),
      build: () => Modular.get<CostItemsBloc>(),
      act: (bloc) => bloc.add(const CostItemsRequested(estimateId)),
      expect: () => [
        isA<CostItemsLoading>(),
        isA<CostItemsLoaded>()
            .having((s) => s.items.map((item) => item.id), 'ids', [
              'm1',
              'l1',
              'e1',
              'm2',
              'e2',
            ])
            .having((s) => s.materialsSubtotal, 'materials', 125.25)
            .having((s) => s.laborSubtotal, 'labor', 40.5)
            .having((s) => s.equipmentSubtotal, 'equipment', 610),
      ],
    );

    blocTest<CostItemsBloc, CostItemsState>(
      'adds up subtotals in whole cents',
      setUp: () => seedItems([material('m1', 0.10), material('m2', 0.20)]),
      build: () => Modular.get<CostItemsBloc>(),
      act: (bloc) => bloc.add(const CostItemsRequested(estimateId)),
      verify: (bloc) {
        final state = bloc.state as CostItemsLoaded;
        expect(state.materialsSubtotal, 0.3);
      },
    );

    blocTest<CostItemsBloc, CostItemsState>(
      'keeps a 1.15 line at exactly 1.15',
      setUp: () => seedItems([material('m1', 1.15)]),
      build: () => Modular.get<CostItemsBloc>(),
      act: (bloc) => bloc.add(const CostItemsRequested(estimateId)),
      verify: (bloc) {
        final state = bloc.state as CostItemsLoaded;
        expect(state.materialsSubtotal, 1.15);
      },
    );

    blocTest<CostItemsBloc, CostItemsState>(
      'has a zero subtotal for a type with no lines',
      setUp: () => seedItems([labor('l1', 40)]),
      build: () => Modular.get<CostItemsBloc>(),
      act: (bloc) => bloc.add(const CostItemsRequested(estimateId)),
      verify: (bloc) {
        final state = bloc.state as CostItemsLoaded;
        expect(state.materialsSubtotal, 0);
        expect(state.equipmentSubtotal, 0);
      },
    );

    blocTest<CostItemsBloc, CostItemsState>(
      'loads an estimate with no lines as empty with zero subtotals',
      build: () => Modular.get<CostItemsBloc>(),
      act: (bloc) => bloc.add(const CostItemsRequested(estimateId)),
      expect: () => [
        isA<CostItemsLoading>(),
        isA<CostItemsLoaded>()
            .having((s) => s.items, 'items', isEmpty)
            .having((s) => s.materialsSubtotal, 'materials', 0)
            .having((s) => s.laborSubtotal, 'labor', 0)
            .having((s) => s.equipmentSubtotal, 'equipment', 0),
      ],
    );

    blocTest<CostItemsBloc, CostItemsState>(
      'a refresh after a new line loads it without showing loading again',
      setUp: () => seedItems([material('m1', 100)]),
      build: () => Modular.get<CostItemsBloc>(),
      act: (bloc) async {
        bloc.add(const CostItemsRequested(estimateId));
        await bloc.stream.firstWhere((s) => s is CostItemsLoaded);
        seedItems([material('m1', 100), equipment('e1', 600)]);
        bloc.add(const CostItemsRefreshed());
      },
      expect: () => [
        isA<CostItemsLoading>(),
        isA<CostItemsLoaded>()
            .having((s) => s.items.length, 'items', 1)
            .having((s) => s.equipmentSubtotal, 'equipment', 0),
        isA<CostItemsLoaded>()
            .having((s) => s.items.length, 'items', 2)
            .having((s) => s.equipmentSubtotal, 'equipment', 600),
      ],
    );

    final heldRead = Completer<void>();

    blocTest<CostItemsBloc, CostItemsState>(
      'a newer request replaces one that is still loading',
      setUp: () {
        seedItems([
          material('m1', 100),
          {...material('m2', 7), 'estimate_id': 'estimate-2'},
        ]);
        fakeSupabaseWrapper.shouldDelayOperations = true;
        fakeSupabaseWrapper.completer = heldRead;
      },
      build: () => Modular.get<CostItemsBloc>(),
      act: (bloc) async {
        bloc.add(const CostItemsRequested(estimateId));
        bloc.add(const CostItemsRequested('estimate-2'));
        await bloc.stream.firstWhere((s) => s is CostItemsLoading);
        heldRead.complete();
        await bloc.stream.firstWhere((s) => s is CostItemsLoaded);
      },
      expect: () => [
        isA<CostItemsLoading>(),
        isA<CostItemsLoaded>().having(
          (s) => s.items.map((item) => item.id),
          'ids',
          ['m2'],
        ),
      ],
    );

    blocTest<CostItemsBloc, CostItemsState>(
      'ignores a refresh before any estimate was requested',
      build: () => Modular.get<CostItemsBloc>(),
      act: (bloc) => bloc.add(const CostItemsRefreshed()),
      expect: () => <CostItemsState>[],
    );

    blocTest<CostItemsBloc, CostItemsState>(
      'emits failure when the lines cannot be read',
      setUp: () {
        fakeSupabaseWrapper.shouldThrowOnSelectMatch = true;
        fakeSupabaseWrapper.selectMatchExceptionType =
            SupabaseExceptionType.socket;
      },
      build: () => Modular.get<CostItemsBloc>(),
      act: (bloc) => bloc.add(const CostItemsRequested(estimateId)),
      expect: () => [
        isA<CostItemsLoading>(),
        isA<CostItemsFailure>().having(
          (s) => s.failure,
          'failure',
          isA<EstimationFailure>().having(
            (f) => f.errorType,
            'errorType',
            EstimationErrorType.connectionError,
          ),
        ),
      ],
    );

    blocTest<CostItemsBloc, CostItemsState>(
      'a refresh that fails emits failure',
      setUp: () => seedItems([material('m1', 100)]),
      build: () => Modular.get<CostItemsBloc>(),
      act: (bloc) async {
        bloc.add(const CostItemsRequested(estimateId));
        await bloc.stream.firstWhere((s) => s is CostItemsLoaded);
        fakeSupabaseWrapper.shouldThrowOnSelectMatch = true;
        fakeSupabaseWrapper.selectMatchExceptionType =
            SupabaseExceptionType.socket;
        bloc.add(const CostItemsRefreshed());
      },
      expect: () => [
        isA<CostItemsLoading>(),
        isA<CostItemsLoaded>(),
        isA<CostItemsFailure>(),
      ],
    );
    blocTest<CostItemsBloc, CostItemsState>(
      'counts the loads that fail in a row and starts again after one works',
      setUp: () {
        fakeSupabaseWrapper.shouldThrowOnSelectMatch = true;
        fakeSupabaseWrapper.selectMatchExceptionType =
            SupabaseExceptionType.socket;
      },
      build: () => Modular.get<CostItemsBloc>(),
      act: (bloc) async {
        bloc.add(const CostItemsRequested(estimateId));
        await bloc.stream.firstWhere((s) => s is CostItemsFailure);
        bloc.add(const CostItemsRefreshed());
        await bloc.stream.firstWhere(
          (s) => s is CostItemsFailure && s.failedLoads == 2,
        );
        fakeSupabaseWrapper.shouldThrowOnSelectMatch = false;
        bloc.add(const CostItemsRefreshed());
        await bloc.stream.firstWhere((s) => s is CostItemsLoaded);
        fakeSupabaseWrapper.shouldThrowOnSelectMatch = true;
        bloc.add(const CostItemsRefreshed());
      },
      expect: () => [
        isA<CostItemsLoading>(),
        isA<CostItemsFailure>().having((s) => s.failedLoads, 'failedLoads', 1),
        isA<CostItemsFailure>().having((s) => s.failedLoads, 'failedLoads', 2),
        isA<CostItemsLoaded>(),
        isA<CostItemsFailure>().having((s) => s.failedLoads, 'failedLoads', 1),
      ],
    );
  });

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

    test('counts the 24 hours only from when an unknown status becomes '
        'online', () {
      fakeAsync((async) {
        unawaited(addOnPhone('m1'));
        network.setStatus(NetworkStatus.unknown);
        clock.set(createdAt.add(const Duration(hours: 30)));
        final bloc = Modular.get<CostItemsBloc>()
          ..add(const CostItemsRequested(estimateId));
        async.flushMicrotasks();
        final unknown = bloc.state as CostItemsLoaded;

        network.setStatus(NetworkStatus.online);
        async.flushMicrotasks();
        clock.advance(const Duration(hours: 23, minutes: 59));
        async.elapse(const Duration(hours: 23, minutes: 59));
        final minuteBefore = bloc.state as CostItemsLoaded;
        clock.advance(const Duration(minutes: 1));
        async.elapse(const Duration(minutes: 1));

        expect(unknown.notSyncedIds, {'m1'});
        expect(unknown.isSyncOverdue, isFalse);
        expect(minuteBefore.isSyncOverdue, isFalse);
        expect((bloc.state as CostItemsLoaded).isSyncOverdue, isTrue);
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

  group('CostItems events and states', () {
    const estimateId = 'estimate-1';

    CostItemsLoaded loadedWith(
      List<CostItem> items, [
      UnfinishedCostLine? unfinishedLine,
    ]) => CostItemsLoaded(
      items: items,
      materialsSubtotal: 0,
      laborSubtotal: 0,
      equipmentSubtotal: 0,
      unfinishedLine: unfinishedLine,
    );

    test('loaded state splits its lines by section, oldest first', () {
      final state = CostItemsLoaded(
        items: [
          equipmentLine(id: 'q1'),
          materialLine(id: 'm1'),
          materialLine(id: 'm2'),
        ],
        materialsSubtotal: 0,
        laborSubtotal: 0,
        equipmentSubtotal: 0,
      );

      expect(state.materialLines.map((line) => line.id), ['m1', 'm2']);
      expect(state.laborLines, isEmpty);
      expect(state.equipmentLines.map((line) => line.id), ['q1']);
    });

    test('loaded state holds no cost only with no line and no unfinished '
        'line', () {
      final unfinished = unfinishedLine(estimateId: estimateId);

      expect(loadedWith(const []).holdsNoCost, isTrue);
      expect(loadedWith(const [], unfinished).holdsNoCost, isFalse);
      expect(loadedWith([materialLine(id: 'm1')]).holdsNoCost, isFalse);
      expect(
        loadedWith([materialLine(id: 'm1')], unfinished).holdsNoCost,
        isFalse,
      );
    });

    test('loaded state puts the unfinished line only in the section of its '
        'form', () {
      final state = loadedWith(
        const [],
        unfinishedLine(estimateId: estimateId),
      );

      expect(
        state.unfinishedLineIn(CostItemType.material),
        unfinishedLine(estimateId: estimateId),
      );
      expect(state.unfinishedLineIn(CostItemType.labor), isNull);
      expect(state.unfinishedLineIn(CostItemType.equipment), isNull);
    });

    test('a section that holds only the unfinished line holds a line', () {
      final state = loadedWith([
        laborLine(),
      ], unfinishedLine(estimateId: estimateId));

      expect(state.holdsNoLineIn(CostItemType.material), isFalse);
      expect(state.holdsNoLineIn(CostItemType.labor), isFalse);
      expect(state.holdsNoLineIn(CostItemType.equipment), isTrue);
    });

    test('loaded states with different unfinished lines are not equal', () {
      expect(
        loadedWith(const [], unfinishedLine(estimateId: estimateId)),
        isNot(loadedWith(const [])),
      );
      expect(
        loadedWith(
          const [],
        ).withUnfinishedLine(unfinishedLine(estimateId: estimateId)),
        loadedWith(const [], unfinishedLine(estimateId: estimateId)),
      );
    });

    test('requests for the same estimate are equal', () {
      expect(
        const CostItemsRequested('estimate-1'),
        const CostItemsRequested('estimate-1'),
      );
    });

    test('requests for different estimates are not equal', () {
      expect(
        const CostItemsRequested('estimate-1'),
        isNot(const CostItemsRequested('estimate-2')),
      );
    });

    test('unfinished line refreshes are equal', () {
      expect(
        const CostItemsUnfinishedLineRefreshed(),
        const CostItemsUnfinishedLineRefreshed(),
      );
    });

    test('refreshes are equal', () {
      final first = CostItemsRefreshed();
      final second = CostItemsRefreshed();

      expect(first, second);
    });

    test('initial and loading states are each equal to themselves', () {
      final initial = CostItemsInitial();
      final loading = CostItemsLoading();

      expect(initial, CostItemsInitial());
      expect(loading, CostItemsLoading());
      expect(initial, isNot(loading));
    });

    test('loaded states with the same subtotals are equal', () {
      const loaded = CostItemsLoaded(
        items: [],
        materialsSubtotal: 1,
        laborSubtotal: 2,
        equipmentSubtotal: 3,
      );

      expect(
        loaded,
        const CostItemsLoaded(
          items: [],
          materialsSubtotal: 1,
          laborSubtotal: 2,
          equipmentSubtotal: 3,
        ),
      );
      expect(
        loaded,
        isNot(
          const CostItemsLoaded(
            items: [],
            materialsSubtotal: 1,
            laborSubtotal: 2,
            equipmentSubtotal: 4,
          ),
        ),
      );
    });

    test('failure states are equal when they hold the same failure', () {
      const failure = EstimationFailure(
        errorType: EstimationErrorType.timeoutError,
      );

      expect(const CostItemsFailure(failure), const CostItemsFailure(failure));
      expect(
        const CostItemsFailure(failure),
        isNot(const CostItemsFailure(failure, failedLoads: 2)),
      );
      expect(
        const CostItemsFailure(failure),
        isNot(
          const CostItemsFailure(
            EstimationFailure(errorType: EstimationErrorType.connectionError),
          ),
        ),
      );
    });
  });

  group('CostItemsBloc unfinished line', () {
    late FakeClockImpl clock;
    late FakeStorageService storage;
    late FakeSupabaseWrapper supabase;
    late UnfinishedCostLineRepository repository;
    late CostItemsBloc bloc;

    const estimateId = 'e1';

    setUp(() {
      clock = FakeClockImpl(DateTime(2026, 11, 9));
      final auth = FakeAuthRepository(clock: clock)
        ..setCurrentCredentials(
          UserCredential(
            id: 'account-1',
            email: 'account-1@example.com',
            metadata: const {},
            createdAt: DateTime(2026),
          ),
        );
      supabase = FakeSupabaseWrapper(clock: clock);
      Modular.init(
        EstimationModule(
          FakeAppBootstrapFactory.create(supabaseWrapper: supabase),
        ),
      );
      addTearDown(Modular.destroy);
      storage = FakeStorageService();
      Modular.replaceInstance<StorageService>(storage);
      Modular.replaceInstance<AuthRepository>(auth);
      Modular.replaceInstance<Clock>(clock);
      Modular.replaceInstance<PowerSyncDatabaseWrapper>(
        FakeCostItemsDatabase(),
      );
      final network = FakeNetworkStatusService();
      addTearDown(network.dispose);
      Modular.replaceInstance<NetworkStatusService>(network);
      repository = Modular.get<UnfinishedCostLineRepository>();
      bloc = Modular.get<CostItemsBloc>();
      addTearDown(bloc.close);
    });

    Future<CostItemsLoaded> load() async {
      bloc.add(const CostItemsRequested(estimateId));
      return await bloc.stream.firstWhere((s) => s is CostItemsLoaded)
          as CostItemsLoaded;
    }

    Future<CostItemsLoaded> next(CostItemsEvent event) async {
      final loaded = bloc.stream.firstWhere((s) => s is CostItemsLoaded);
      bloc.add(event);
      return await loaded as CostItemsLoaded;
    }

    test('shows the line kept for this estimate', () async {
      await repository.save(unfinishedLine(estimateId: estimateId));

      final state = await load();

      expect(state.unfinishedLine, unfinishedLine(estimateId: estimateId));
    });

    test('shows no line when the kept line is for another estimate', () async {
      await repository.save(unfinishedLine(estimateId: 'e2'));

      final state = await load();

      expect(state.unfinishedLine, isNull);
    });

    test('shows no line when none is kept', () async {
      final state = await load();

      expect(state.unfinishedLine, isNull);
    });

    test('shows no line while the kept line cannot be read, and shows it on '
        'the next load once it can', () async {
      await repository.save(unfinishedLine(estimateId: estimateId));
      storage.shouldThrowOnRead = true;

      expect((await load()).unfinishedLine, isNull);

      storage.shouldThrowOnRead = false;
      final state = await next(const CostItemsUnfinishedLineRefreshed());
      expect(state.unfinishedLine, unfinishedLine(estimateId: estimateId));
    });

    test('drops the line on the next refresh once it is removed', () async {
      await repository.save(unfinishedLine(estimateId: estimateId));
      await load();

      await repository.remove();
      final state = await next(const CostItemsUnfinishedLineRefreshed());

      expect(state.unfinishedLine, isNull);
    });

    test('reads the line again on a refresh of the lines', () async {
      await load();

      await repository.save(unfinishedLine(estimateId: estimateId));
      final state = await next(const CostItemsRefreshed());

      expect(state.unfinishedLine, unfinishedLine(estimateId: estimateId));
    });

    test('shows no line 7 days after its last change', () async {
      await repository.save(unfinishedLine(estimateId: estimateId));
      clock.set(DateTime(2026, 11, 16));

      final state = await load();

      expect(state.unfinishedLine, isNull);
    });

    test('a refresh of the unfinished line keeps the loaded lines without '
        'reading them again', () async {
      supabase.addTableData(DatabaseConstants.costItemsTable, [
        CostItemTestDataMapFactory.createMaterialItemData(
          id: 'm1',
          estimateId: estimateId,
          itemTotalCost: 100,
        ),
      ]);
      final loaded = await load();
      supabase.shouldThrowOnSelectMatch = true;
      await repository.save(unfinishedLine(estimateId: estimateId));

      final state = await next(const CostItemsUnfinishedLineRefreshed());

      expect(state.items, loaded.items);
      expect(state.materialsSubtotal, 100);
      expect(state.unfinishedLine, unfinishedLine(estimateId: estimateId));
    });

    test('a refresh of the unfinished line during the first load keeps the '
        'load, which shows the line', () async {
      await repository.save(unfinishedLine(estimateId: estimateId));
      bloc.add(const CostItemsRequested(estimateId));
      final state = await next(const CostItemsUnfinishedLineRefreshed());

      expect(state.unfinishedLine, unfinishedLine(estimateId: estimateId));
    });

    test('a refresh of the unfinished line right after a refresh of the '
        'lines still loads the new lines', () async {
      Map<String, dynamic> row(String id) =>
          CostItemTestDataMapFactory.createMaterialItemData(
            id: id,
            estimateId: estimateId,
            itemTotalCost: 100,
          );
      supabase.addTableData(DatabaseConstants.costItemsTable, [row('m1')]);
      await load();
      supabase.addTableData(DatabaseConstants.costItemsTable, [
        row('m1'),
        row('m2'),
      ]);

      final refreshed = bloc.stream.firstWhere(
        (s) => s is CostItemsLoaded && s.items.length == 2,
      );
      bloc
        ..add(const CostItemsRefreshed())
        ..add(const CostItemsUnfinishedLineRefreshed());

      await expectLater(refreshed, completes);
    });

    test('a refresh of the unfinished line after a failed load keeps the '
        'failure', () async {
      supabase.shouldThrowOnSelectMatch = true;
      bloc.add(const CostItemsRequested(estimateId));
      await bloc.stream.firstWhere((s) => s is CostItemsFailure);
      await repository.save(unfinishedLine(estimateId: estimateId));

      bloc.add(const CostItemsUnfinishedLineRefreshed());
      await bloc.close();

      expect(bloc.state, isA<CostItemsFailure>());
    });

    test('a refresh of the unfinished line before any request does '
        'nothing', () async {
      bloc.add(const CostItemsUnfinishedLineRefreshed());
      await bloc.close();

      expect(bloc.state, const CostItemsInitial());
    });

    test('does not fail when closed before the line is read', () async {
      await repository.save(unfinishedLine(estimateId: estimateId));

      bloc.add(const CostItemsRequested(estimateId));
      await expectLater(bloc.close(), completes);
    });
  });
}
