import 'package:construculator/features/calculator/data/data_source/powersync_local_trade_stores_data_source.dart';
import 'package:construculator/features/calculator/data/repositories/trade_stores_repository_impl.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/usecases/update_waste_factor_usecase.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_trade_stores_database.dart';

void main() {
  late FakeTradeStoresDatabase database;
  late FakeSupabaseWrapper supabase;
  late TradeStoresRepositoryImpl repository;
  late UpdateWasteFactorUseCase useCase;

  setUp(() {
    database = FakeTradeStoresDatabase();
    final clock = FakeClockImpl(DateTime.utc(2026, 12, 1, 10));
    supabase = FakeSupabaseWrapper(clock: clock)..setInternalUserId('user-1');
    // The real chain; only the database, the JWT and the clock are faked.
    // ignore: no_direct_instantiation
    repository = TradeStoresRepositoryImpl(
      // ignore: no_direct_instantiation
      dataSource: PowerSyncLocalTradeStoresDataSource(database: database),
      supabaseWrapper: supabase,
      clock: clock,
    );
    // ignore: no_direct_instantiation
    useCase = UpdateWasteFactorUseCase(repository: repository);
  });

  tearDown(() async {
    repository.dispose();
    await database.closeChanges();
  });

  Future<double> wasteOf(RateUnit unit) async =>
      (await repository.watchWaste().first)
          .firstWhere((w) => w.unit == unit)
          .percent;

  group('UpdateWasteFactorUseCase', () {
    test('stores the waste factor of the unit and answers it as stored; '
        'the other units keep 0% (Section 9; row 235)', () async {
      final answer = await useCase(unit: RateUnit.cubicYard, percent: 7);

      expect(
        answer.fold((_) => null, (stored) => stored),
        const StoredWaste(unit: RateUnit.cubicYard, percent: 7),
      );
      expect(await wasteOf(RateUnit.cubicYard), 7);
      expect(await wasteOf(RateUnit.squareFoot), 0);
    });

    test('a second Update rewrites the same unit in place, and 0 puts the '
        'waste back', () async {
      await useCase(unit: RateUnit.squareFoot, percent: 10);
      await useCase(unit: RateUnit.squareFoot, percent: 0);

      expect(await wasteOf(RateUnit.squareFoot), 0);
      expect(
        (await repository.watchWaste().first).where(
          (w) => w.unit == RateUnit.squareFoot,
        ),
        hasLength(1),
      );
    });

    test('with nobody signed in the store refuses the write', () async {
      supabase.setInternalUserId(null);

      final answer = await useCase(unit: RateUnit.squareFoot, percent: 10);

      expect(
        answer.fold((f) => f, (_) => null),
        const CalculatorFailure(errorType: CalculatorErrorType.notSignedIn),
      );
    });
  });
}
