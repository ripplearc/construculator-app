import 'package:construculator/features/calculator/data/data_source/powersync_local_trade_stores_data_source.dart';
import 'package:construculator/features/calculator/data/repositories/trade_stores_repository_impl.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';

import 'fake_trade_stores_database.dart';

/// Builds the real trade-stores chain a calculator use case test reads
/// through: the PowerSync data source and the repository over a
/// [FakeTradeStoresDatabase]. Only the database, the JWT and the clock are
/// faked, so the use case under test runs the code the app runs.
class TradeStoresRepositoryFactory {
  /// The repository over [database], signed in as [userId], with the clock
  /// fixed at [now]. The caller disposes it in its tear-down.
  static TradeStoresRepositoryImpl create(
    FakeTradeStoresDatabase database, {
    required DateTime now,
    String userId = 'user-1',
  }) {
    final clock = FakeClockImpl(now);
    // ignore: no_direct_instantiation, reason: some callers already run a module, and a second one cannot start
    return TradeStoresRepositoryImpl(
      // ignore: no_direct_instantiation, reason: some callers already run a module, and a second one cannot start
      dataSource: PowerSyncLocalTradeStoresDataSource(database: database),
      supabaseWrapper: FakeSupabaseWrapper(clock: clock)
        ..setInternalUserId(userId),
      clock: clock,
    );
  }
}
