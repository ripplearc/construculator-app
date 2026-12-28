import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/cost_items_bloc/cost_items_bloc.dart';
import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status_service.dart';
import 'package:construculator/libraries/network_status/testing/fake_network_status_service.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/storage/interfaces/storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/fake_cost_items_database.dart';
import '../../helpers/cost_item_test_data_map_factory.dart';
import '../../helpers/cost_line_test_items.dart';

void main() {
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
