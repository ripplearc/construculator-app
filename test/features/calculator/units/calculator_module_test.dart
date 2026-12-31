import 'package:construculator/features/calculator/calculator_module.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/repositories/calculator_preferences_repository.dart';
import 'package:construculator/features/calculator/domain/repositories/calculator_rates_repository.dart';
import 'package:construculator/features/calculator/domain/repositories/group_order_repository.dart';
import 'package:construculator/features/calculator/domain/repositories/recents_repository.dart';
import 'package:construculator/features/calculator/domain/repositories/trade_stores_repository.dart';
import 'package:construculator/features/calculator/domain/usecases/bank_calculation_session_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/delete_calculation_session_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/update_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_history_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_trade_stores_usecase.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_manager.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_notifier.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/start_test_session.dart';
import '../helpers/fake_trade_stores_database.dart';

void main() {
  group('CalculatorModule', () {
    test('registers a single root route', () {
      // ignore: no_direct_instantiation
      final routeManager = RouteManager();
      CalculatorModule(FakeAppBootstrapFactory.create()).routes(routeManager);

      expect(routeManager.allRoutes, hasLength(1));
      expect(routeManager.allRoutes.single, isA<ChildRoute>());
      expect(routeManager.allRoutes.single.name, equals('/'));
    });

    group('bindings', () {
      late FakeTradeStoresDatabase database;

      setUp(() {
        final clock = FakeClockImpl();
        final authNotifier = FakeAuthNotifier();
        final authManager = FakeAuthManager(
          authNotifier: authNotifier,
          authRepository: FakeAuthRepository(clock: clock),
          wrapper: FakeSupabaseWrapper(clock: clock),
          clock: clock,
        );
        database = FakeTradeStoresDatabase();
        final supabaseWrapper = FakeSupabaseWrapper(clock: clock)
          ..setInternalUserId('user-1');
        Modular.init(
          CalculatorModule(
            FakeAppBootstrapFactory.create(
              supabaseWrapper: supabaseWrapper,
              powerSyncDatabase: database,
            ),
          ),
        );
        Modular.replaceInstance<AuthNotifier>(authNotifier);
        Modular.replaceInstance<AuthManager>(authManager);
        // Modular keeps the first test's database across destroy; without
        // this every later test would run on a closed one.
        Modular.replaceInstance<PowerSyncDatabase>(database);
        startTestSession();
      });

      tearDown(() async {
        Modular.destroy();
        await database.closeChanges();
      });

      test('binds one preferences repository over the auth library', () {
        final repository = Modular.get<CalculatorPreferencesRepository>();
        expect(
          repository,
          same(Modular.get<CalculatorPreferencesRepository>()),
        );
      });

      test('binds one recents repository over PowerSync', () {
        final repository = Modular.get<RecentsRepository>();
        expect(repository, same(Modular.get<RecentsRepository>()));
      });

      test('binds one group order repository over PowerSync, showing the '
          'keyboard\'s default order until one is set (L3, CA-1307)', () async {
        final repository = Modular.get<GroupOrderRepository>();
        expect(repository, same(Modular.get<GroupOrderRepository>()));
        expect(
          await repository.watchGroupOrder().first,
          CalculatorGroupId.defaultOrder,
        );
      });

      test('binds one trade stores repository over PowerSync', () {
        final repository = Modular.get<TradeStoresRepository>();
        expect(repository, same(Modular.get<TradeStoresRepository>()));
      });

      test('imports the calculation library\'s history and builds a bloc of '
          'its own for each page over the use cases that bank a tape and '
          'take it out again', () async {
        expect(
          Modular.get<CalculationSessionRepository>(),
          same(Modular.get<CalculationSessionRepository>()),
        );
        expect(
          Modular.get<BankCalculationSessionUseCase>(),
          isA<BankCalculationSessionUseCase>(),
        );
        expect(
          Modular.get<DeleteCalculationSessionUseCase>(),
          isA<DeleteCalculationSessionUseCase>(),
        );

        expect(Modular.get<WatchHistoryUseCase>(), isA<WatchHistoryUseCase>());

        final bloc = Modular.get<CalculatorBloc>();
        final another = Modular.get<CalculatorBloc>();
        expect(bloc, isNot(same(another)));
        await bloc.close();
        await another.close();
      });

      test('binds the use case that reads the trade stores as the ladder '
          'reads them, over the one trade stores repository', () async {
        final stores = await Modular.get<WatchTradeStoresUseCase>()(
          system: MeasurementSystem.imperial,
        ).first;

        expect(stores.sheetSizes, hasLength(3));
        expect(stores.masonrySizes, hasLength(2));
      });

      test('the ladder reads the rates store of the signed-in user, empty '
          'for a new account, and a rate the user saved is there when the '
          'calculator opens again (CA-1633; decision tree rows 234, 593 and '
          '627)', () async {
        Future<List<CostRate>> ratesOfTheLadder() async =>
            (await Modular.get<WatchTradeStoresUseCase>()(
              system: MeasurementSystem.imperial,
            ).first).rates;
        expect(await ratesOfTheLadder(), isEmpty);

        await Modular.get<CalculatorRatesRepository>().updateRate(
          const StoredRate(unit: RateUnit.squareFoot, dollars: 15),
        );
        Modular.unbindModule<CalculatorModule>();
        Modular.bindModule(
          CalculatorModule(
            FakeAppBootstrapFactory.create(powerSyncDatabase: database),
          ),
        );

        expect(await ratesOfTheLadder(), const [
          CostRate(unit: RateUnit.squareFoot, dollars: 15),
        ]);
      });

      test('binds the use case that rewrites a stored size', () {
        expect(
          Modular.get<UpdateMaterialSizeUseCase>(),
          isA<UpdateMaterialSizeUseCase>(),
        );
      });

      test('disposes the trade stores with the module', () async {
        final spacings = Modular.get<TradeStoresRepository>().watchSpacings();
        final ended = expectLater(
          spacings,
          emitsInOrder([hasLength(2), emitsDone]),
        );
        await expectLater(spacings, emits(hasLength(2)));

        Modular.destroy();

        await ended;
      });

      test('disposes the group order with the module (L3, CA-1307)', () async {
        final order = Modular.get<GroupOrderRepository>().watchGroupOrder();
        final ended = expectLater(
          order,
          emitsInOrder([CalculatorGroupId.defaultOrder, emitsDone]),
        );
        await expectLater(order, emits(CalculatorGroupId.defaultOrder));

        Modular.destroy();

        await ended;
      });

      test('disposes the repository with the module', () async {
        final ended = expectLater(
          Modular.get<CalculatorPreferencesRepository>().watchPreferences(),
          emitsInOrder([anything, emitsDone]),
        );

        Modular.destroy();

        await ended;
      });
    });
  });
}
