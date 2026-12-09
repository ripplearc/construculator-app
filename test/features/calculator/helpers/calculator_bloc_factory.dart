import 'package:construculator/features/calculator/data/data_source/powersync_local_group_order_data_source.dart';
import 'package:construculator/features/calculator/data/repositories/group_order_repository_impl.dart';
import 'package:construculator/features/calculator/domain/usecases/add_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/delete_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_material_counts_usecase.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';

import 'fake_trade_stores_database.dart';

/// A bloc as the page's factory builds one, over [stores] — a fake
/// trade-stores repository showing Appendix B's defaults unless the test
/// hands in its own — and over the real group order repository on an empty
/// fake database, so the page and replay tests see the sheet counts the
/// module's chain would read and the keyboard opens in Appendix B's group
/// order, with no database behind them.
CalculatorBloc calculatorBlocForTests({FakeTradeStoresRepository? stores}) {
  final repository = stores ?? FakeTradeStoresRepository();
  // ignore: no_direct_instantiation
  return CalculatorBloc(
    // ignore: no_direct_instantiation
    materialCounts: WatchMaterialCountsUseCase(repository: repository),
    // ignore: no_direct_instantiation
    deleteMaterialSize: DeleteMaterialSizeUseCase(repository: repository),
    // ignore: no_direct_instantiation
    addMaterialSize: AddMaterialSizeUseCase(repository: repository),
    // ignore: no_direct_instantiation
    groupOrder: GroupOrderRepositoryImpl(
      // ignore: no_direct_instantiation
      dataSource: PowerSyncLocalGroupOrderDataSource(
        database: FakeTradeStoresDatabase(),
      ),
      clock: FakeClockImpl(DateTime.utc(2026, 12, 7, 9)),
      defaultOrder: CalculatorGroupId.defaultOrder,
    ),
  );
}
