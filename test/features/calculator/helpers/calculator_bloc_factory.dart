import 'package:construculator/features/calculator/domain/usecases/add_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/bank_calculation_session_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/delete_calculation_session_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/delete_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_history_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_material_counts_usecase.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

/// A bloc as the page's factory builds one, over [stores] — a fake
/// trade-stores repository showing Appendix B's defaults unless the test
/// hands in its own — so the page and replay tests see the sheet counts
/// the module's chain would read, with no database behind them. A banked
/// tape goes to [history], the calculation library's fake, which a test
/// hands in to read what was banked and which the history stage reads
/// back, dated by [clock] (the fake's write stamp by default, so a banked
/// tape's card reads "Today").
CalculatorBloc calculatorBlocForTests({
  FakeTradeStoresRepository? stores,
  FakeCalculationSessionRepository? history,
  FakeClockImpl? clock,
}) {
  final repository = stores ?? FakeTradeStoresRepository();
  final sessions = history ?? _ownHistory();
  final now = clock ?? FakeClockImpl(sessions.now);
  // ignore: no_direct_instantiation
  return CalculatorBloc(
    // ignore: no_direct_instantiation
    materialCounts: WatchMaterialCountsUseCase(repository: repository),
    // ignore: no_direct_instantiation
    deleteMaterialSize: DeleteMaterialSizeUseCase(repository: repository),
    // ignore: no_direct_instantiation
    addMaterialSize: AddMaterialSizeUseCase(repository: repository),
    // ignore: no_direct_instantiation
    bankSession: BankCalculationSessionUseCase(repository: sessions),
    // ignore: no_direct_instantiation
    deleteSession: DeleteCalculationSessionUseCase(repository: sessions),
    // ignore: no_direct_instantiation
    watchHistory: WatchHistoryUseCase(repository: sessions, clock: now),
  );
}

FakeCalculationSessionRepository _ownHistory() {
  // a bloc with no history handed in banks into a fake of its own, closed
  // when the test ends so no watch on it is left open
  final history = FakeCalculationSessionRepository();
  addTearDown(history.dispose);
  return history;
}
